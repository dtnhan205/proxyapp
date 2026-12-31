import Foundation
import Darwin
import UIKit

// MARK: - Models

struct InstalledApp: Identifiable, Hashable {
    let bundleID: String
    let name: String
    let containerPath: String
    let version: String
    let icon: UIImage?

    var id: String { bundleID }
    var displayName: String {
        AppDisplayNamePolicy.resolve(bundleID: bundleID, candidates: [name])
    }

    static func == (lhs: InstalledApp, rhs: InstalledApp) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

struct FileEntry: Identifiable, Hashable {
    let name: String
    let path: String
    let isDirectory: Bool
    let size: Int64

    var id: String { path }
    var sizeText: String {
        if isDirectory { return "—" }
        return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }
}

// MARK: - Store

enum ContainerStore {
    static let appDataRoot = "/var/mobile/Containers/Data/Application"
    static let systemDataRoot = "/var/mobile/Containers/Data/System"
    private static var shouldUseBadQuery: Bool {
        ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26
    }
    private static let applicationBundleRoots: [(path: String, nested: Bool)] = [
        ("/var/containers/Bundle/Application", true),
        ("/Applications", false),
        ("/System/Applications", false)
    ]
    static let researchAppIdentifiers = [
        "com.apple.mobilesafari", "com.apple.mobilenotes", "com.apple.Maps",
        "com.apple.facetime", "com.apple.iBooks", "com.apple.podcasts",
        "com.apple.PosterBoard", "com.apple.mobilemail", "com.apple.weather",
        "com.apple.camera", "com.apple.Health", "com.apple.Fitness",
        "com.apple.tips", "com.apple.Passbook", "com.apple.reminders",
        "com.apple.stocks", "com.apple.news", "com.apple.Home", "com.apple.tv",
        "com.apple.shortcuts", "com.apple.freeform", "com.apple.calculator",
        "com.apple.MobileSMS", "com.apple.InCallService", "com.apple.Preferences",
        "com.apple.springboard", "com.apple.Photos", "com.apple.AppStore",
        "com.apple.Music", "com.apple.Bridge", "com.apple.Clock",
        "com.apple.VoiceMemos", "com.apple.Translate", "com.apple.measure",
        "com.apple.compass", "com.apple.Magnifier", "com.apple.DocumentsApp"
    ]

    private static var cachedContainerPaths: [String: String] = [:]

    static func resolveAppContainerPath(bundleID: String) -> String? {
        guard (try? PatchPathValidator.canonicalBundleIdentifier(bundleID)) == bundleID else {
            return nil
        }

        // 0. Cache check tức thì (~0ms)
        if let cached = cachedContainerPaths[bundleID], isApplicationContainerPath(cached) {
            return cached
        }

        // 1. Ưu tiên hàng đầu: LSApplicationProxy via appInfoForBundleID (Tức thì ~0ms, không phụ thuộc network/RSD)
        let info = (appInfoForBundleID(bundleID) as? [String: Any]) ?? [:]
        if let container = info["container"] as? String,
           !container.isEmpty,
           isApplicationContainerPath(container) {
            log("patch: LSApplicationProxy resolved \(bundleID) -> \(container)")
            cachedContainerPaths[bundleID] = container
            return container
        }

        // 2. MobileContainerManager (MHA-C2 / TrollStore / Jailbreak)
        var lookupError: NSString?
        if let path = MCMActivateContainerPath(2, bundleID, false, &lookupError),
           isApplicationContainerPath(path) {
            log("patch: MHA-C2 resolved \(bundleID)")
            cachedContainerPaths[bundleID] = path
            return path
        }
        let detail = lookupError.map(String.init) ?? "unavailable"
        log("patch: MHA-C2 could not resolve \(bundleID), detail=\(detail)")

        // 2.5. MCM path lookup + worse_query grant (tức thì, không phụ thuộc inode limit 2M)
        var pathError: NSString?
        if let directPath = MCMContainerPathForIdentifier(2, bundleID, false, &pathError),
           isApplicationContainerPath(directPath) {
            let handle = grantContainerAccess(directPath)
            if handle >= 0 {
                bad_query_release(handle)
                log("patch: MCM path + worse_query resolved \(bundleID) -> \(directPath)")
                cachedContainerPaths[bundleID] = directPath
                return directPath
            }
            if BlobSwapBridge.isActive && BlobSwapBridge.grantPath(directPath) {
                log("patch: MCM path + hotd0g resolved \(bundleID) -> \(directPath)")
                cachedContainerPaths[bundleID] = directPath
                return directPath
            }
            let errPtr = bad_query_last_error()
            let err = errPtr != nil ? String(cString: errPtr!) : ""
            log("patch: MCM path found \(directPath) but grant failed handle=\(handle) detail=\(err.isEmpty ? "none" : err)")
            if !shouldUseBadQuery || KernelExploit.hasSandboxAccess() {
                cachedContainerPaths[bundleID] = directPath
                return directPath
            }
        } else if let pErr = pathError {
            log("patch: MCM path lookup failed for \(bundleID), detail=\(pErr)")
        }

        // 3. Fallback: scan metadata container (khi có quyền truy cập sandbox)
        if let scanned = resolveAppContainerPathByMetadataScan(bundleID: bundleID) {
            log("patch: filesystem metadata scan resolved \(bundleID)")
            cachedContainerPaths[bundleID] = scanned
            return scanned
        }

        // 4. Last-resort fallback: thử hotd0g (BlobSwap) nếu chưa kích hoạt
        if !KernelExploit.hasSandboxAccess(), !BlobSwapBridge.isActive, BlobSwapBridge.isSupportedOS {
            if KernelExploit.activateHotdogFallback(reason: "container lookup failed for \(bundleID)") {
                if let scanned = resolveAppContainerPathByMetadataScan(bundleID: bundleID) {
                    log("patch: hotd0g fallback resolved \(bundleID)")
                    cachedContainerPaths[bundleID] = scanned
                    return scanned
                }
            }
        }

        return nil
    }

    static func resolveAppContainerPathByMetadataScan(bundleID: String) -> String? {
        // iOS < 26: kernel R/W is enough; iOS 26–27: rely on bad_query / mcm_bridge
        if KernelExploit.requiresSandboxEscape, !KernelExploit.hasSandboxAccess(), !shouldUseBadQuery {
            log("patch: metadata scan skipped — sandbox access not active")
            return nil
        }
        let dirs = enumerateDirectories(path: appDataRoot)
        guard !dirs.isEmpty else {
            log("patch: metadata scan unavailable — no containers enumerated")
            return nil
        }
        let appGroup = KernelExploit.primaryAppGroup ?? "nil"
        let appGroupSrc = KernelExploit.appGroupSource
        let appBundleID = Bundle.main.bundleIdentifier ?? "nil"
        log("patch: scanning \(dirs.count) containers for \(bundleID) (self=\(appBundleID), appGroup=\(appGroup) [\(appGroupSrc)], badQuery=\(shouldUseBadQuery))")

        // Method 0: Try worse_query root grant once on appDataRoot (fastest on iOS 26-27)
        if shouldUseBadQuery {
            let rootHandle = grantContainerAccess(appDataRoot)
            if rootHandle >= 0 {
                defer { bad_query_release(rootHandle) }
                var rootMetaOk = 0
                var rootFirstErr: String?
                for dir in dirs {
                    guard UUID(uuidString: (dir as NSString).lastPathComponent) != nil else { continue }
                    if let metadata = readContainerMetadata(containerPath: dir) {
                        rootMetaOk += 1
                        if metadata.bundleID == bundleID {
                            log("patch: worse_query root scan resolved \(bundleID) -> \(dir)")
                            return dir
                        }
                    } else if rootFirstErr == nil {
                        let p = metadataPath(for: dir)
                        if let f = fopen(p, "r") {
                            fclose(f)
                            rootFirstErr = "fopen ok but plist invalid at \(p)"
                        } else {
                            rootFirstErr = "errno=\(errno) (\(String(cString: strerror(errno)))) at \((dir as NSString).lastPathComponent)"
                        }
                    }
                }
                log("patch: worse_query root scan handle=\(rootHandle) metaOk=\(rootMetaOk)/\(dirs.count) | \(rootFirstErr ?? "none")")
            } else {
                let errPtr = bad_query_last_error()
                let err = errPtr != nil ? String(cString: errPtr!) : ""
                log("patch: worse_query root grant failed handle=\(rootHandle) detail=\(err.isEmpty ? "none" : err)")
            }
        }

        // Method 1: Try bad_query first
        var badQuerySuccessCount = 0
        var badQueryFailCount = 0
        var metadataNilCount = 0
        var prefsReadableCount = 0
        var firstBadQueryFailure: String?
        for dir in dirs {
            guard UUID(uuidString: (dir as NSString).lastPathComponent) != nil else { continue }

            let handle = grantContainerAccess(dir)
            if handle >= 0 {
                badQuerySuccessCount += 1
                defer { bad_query_release(handle) }
                let prefsDir = (dir as NSString).appendingPathComponent("Library/Preferences")
                if access(prefsDir, R_OK) == 0 {
                    prefsReadableCount += 1
                }
                if let metadata = readContainerMetadata(containerPath: dir) {
                    if metadata.bundleID == bundleID {
                        log("patch: metadata scan resolved \(bundleID) -> \(dir)")
                        return dir
                    }
                } else {
                    metadataNilCount += 1
                    if matchesContainerByBundleArtifacts(containerPath: dir, bundleID: bundleID) {
                        log("patch: artifact scan resolved \(bundleID) -> \(dir)")
                        return dir
                    }
                }
            } else if BlobSwapBridge.isActive || KernelExploit.hasSandboxAccess() || !shouldUseBadQuery {
                // Đã có sandbox access (hotd0g / kexploit / iOS < 26): đọc trực tiếp, nếu cần cấp quyền thêm container qua hotd0g
                if let metadata = readContainerMetadata(containerPath: dir) {
                    if metadata.bundleID == bundleID {
                        log("patch: metadata scan resolved \(bundleID) -> \(dir)")
                        return dir
                    }
                } else if BlobSwapBridge.isActive, BlobSwapBridge.grantPath(dir) {
                    if let metadata = readContainerMetadata(containerPath: dir) {
                        if metadata.bundleID == bundleID {
                            log("patch: hotd0g container grant resolved \(bundleID) -> \(dir)")
                            return dir
                        }
                    } else if matchesContainerByBundleArtifacts(containerPath: dir, bundleID: bundleID) {
                        log("patch: hotd0g artifact scan resolved \(bundleID) -> \(dir)")
                        return dir
                    }
                } else if matchesContainerByBundleArtifacts(containerPath: dir, bundleID: bundleID) {
                    log("patch: artifact scan resolved \(bundleID) -> \(dir)")
                    return dir
                }
            } else {
                badQueryFailCount += 1
                if firstBadQueryFailure == nil {
                    let errPtr = bad_query_last_error()
                    let err = errPtr != nil ? String(cString: errPtr!) : ""
                    let uuid = (dir as NSString).lastPathComponent
                    firstBadQueryFailure = "uuid=\(uuid) handle=\(handle) detail=\(err.isEmpty ? "none" : err)"
                }
            }
        }

        if shouldUseBadQuery {
            log("patch: bad_query summary ok=\(badQuerySuccessCount) fail=\(badQueryFailCount) metaNil=\(metadataNilCount) prefsOk=\(prefsReadableCount) | \(firstBadQueryFailure ?? "no uuid dirs")")
        }

        // Method 2: Try bundle path scan (reverse approach - check UUID from data container)
        log("patch: bad_query scan failed, trying bundle path scan")
        for (rootPath, nested) in applicationBundleRoots {
            if let containerPath = findContainerViaBundlePath(bundleID: bundleID, rootPath: rootPath, nested: nested, dataContainers: dirs) {
                log("patch: bundle path scan resolved \(bundleID) -> \(containerPath)")
                return containerPath
            }
        }

        log("patch: metadata scan completed — \(bundleID) not found")
        return nil
    }

    /// Fallback: Find container by scanning bundle paths and extracting UUID from symlinks
    private static func findContainerViaBundlePath(bundleID: String, rootPath: String, nested: Bool, dataContainers: [String]) -> String? {
        var checkedCount = 0
        var emptyNestedCount = 0
        for dataContainer in dataContainers {
            let uuid = (dataContainer as NSString).lastPathComponent
            guard UUID(uuidString: uuid) != nil else { continue }
            checkedCount += 1

            // Construct potential bundle path from UUID
            let potentialBundlePath = (rootPath as NSString).appendingPathComponent(uuid)

            // Try to read Info.plist from bundle directory
            let infoPlistPath = (potentialBundlePath as NSString).appendingPathComponent("Info.plist")
            if let data = try? Data(contentsOf: URL(fileURLWithPath: infoPlistPath)),
               let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
               let foundBundleID = plist["CFBundleIdentifier"] as? String,
               foundBundleID == bundleID {
                log("patch: found match! bundleID=\(bundleID) UUID=\(uuid)")
                return dataContainer
            }

            // For nested structure
            if nested {
                let uuidDirContents = enumerateDirectories(path: potentialBundlePath, quiet: true)
                if uuidDirContents.isEmpty { emptyNestedCount += 1 }
                for subDir in uuidDirContents {
                    let infoPlistPath = (subDir as NSString).appendingPathComponent("Info.plist")
                    if let data = try? Data(contentsOf: URL(fileURLWithPath: infoPlistPath)),
                       let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
                       let foundBundleID = plist["CFBundleIdentifier"] as? String,
                       foundBundleID == bundleID {
                        log("patch: found match (nested)! bundleID=\(bundleID) UUID=\(uuid)")
                        return dataContainer
                    }
                }
            }
        }
        log("patch: bundle scan \(rootPath) checked=\(checkedCount) empty=\(emptyNestedCount)")
        return nil
    }

    // MARK: Primary — MobileInstallation / LSApplicationWorkspace

    static func installedAppsFromAPI() -> [InstalledApp] {
        let raw = installedAppInfo() as? [String: [String: Any]] ?? [:]
        var apps: [InstalledApp] = []
        var missingContainer = 0
        for (bundleID, info) in raw {
            var containerPath = info["container"] as? String ?? ""
            if containerPath.isEmpty {
                var lookupError: NSString?
                if let resolved = MCMActivateContainerPath(2, bundleID, false, &lookupError),
                   isApplicationContainerPath(resolved) {
                    containerPath = resolved
                } else {
                    missingContainer += 1
                }
            }
            // Skip entries we cannot browse — empty path is dropped by mergers anyway.
            guard !containerPath.isEmpty else { continue }
            apps.append(InstalledApp(
                bundleID: bundleID,
                name: info["name"] as? String ?? "",
                containerPath: containerPath,
                version: info["version"] as? String ?? "",
                icon: info["icon"] as? UIImage
            ))
        }
        log("browser: LS/API apps=\(apps.count) raw=\(raw.count) missingContainer=\(missingContainer)")
        return apps
    }

    static func applicationBundleMetadataCatalog() -> [String: ApplicationBundleMetadata] {
        var catalog: [String: ApplicationBundleMetadata] = [:]
        for root in applicationBundleRoots {
            for metadata in applicationBundleMetadata(at: root.path, nested: root.nested) {
                catalog[metadata.bundleID] = metadata
            }
        }
        log("browser: app-bundle metadata resolved \(catalog.count) names")
        return catalog
    }

    static func applyingBundleMetadata(
        to apps: [InstalledApp],
        catalog: [String: ApplicationBundleMetadata]
    ) -> [InstalledApp] {
        apps.map { app in
            guard let metadata = catalog[app.bundleID] else { return app }
            return InstalledApp(
                bundleID: app.bundleID,
                name: AppDisplayNamePolicy.resolve(
                    bundleID: app.bundleID,
                    candidates: [metadata.displayName, app.name]
                ),
                containerPath: app.containerPath,
                version: app.version.isEmpty ? metadata.version : app.version,
                icon: app.icon
            )
        }
    }

    static func dynamicAppIdentifiers() -> [String] {
        var enumerationError: NSString?
        let identifiers = MCMEnumerateIdentifiersForClass(2, 1_024, &enumerationError)
        let enumerationDetail = enumerationError.map { String($0) } ?? "none"
        log("browser: MCM class-2 identifiers=\(identifiers.count) detail=\(enumerationDetail)")
        return identifiers
    }

    static func installedAppsFromMCM(
        identifiers: [String]? = nil,
        bundleMetadata: [String: ApplicationBundleMetadata] = [:]
    ) -> [InstalledApp] {
        let identifiers = identifiers ?? dynamicAppIdentifiers()

        var apps: [InstalledApp] = []
        for (index, bundleID) in identifiers.enumerated() {
            var lookupError: NSString?
            guard let containerPath = MCMActivateContainerPath(2, bundleID, false, &lookupError) else {
                let lookupDetail = lookupError.map { String($0) } ?? "no path"
                if index < 3 { log("mcm[\(index)]: \(bundleID) -> \(lookupDetail)") }
                continue
            }
            if index < 3 { log("mcm[\(index)]: \(bundleID) -> \(containerPath)") }

            let rawInfo = appInfoForBundleID(bundleID) as? [String: Any] ?? [:]
            let metadata = bundleMetadata[bundleID]
            apps.append(InstalledApp(
                bundleID: bundleID,
                name: AppDisplayNamePolicy.resolve(
                    bundleID: bundleID,
                    candidates: [metadata?.displayName, rawInfo["name"] as? String]
                ),
                containerPath: containerPath,
                version: rawInfo["version"] as? String ?? metadata?.version ?? "",
                icon: rawInfo["icon"] as? UIImage
            ))
        }
        log("browser: MCM resolved \(apps.count)/\(identifiers.count) app paths")
        return apps
    }

    // MARK: LaunchServices store discovery

    static func installedAppsFromMHACandidates(
        identifiers: [String],
        bundleMetadata: [String: ApplicationBundleMetadata] = [:],
        progress: (([InstalledApp]) -> Void)? = nil
    ) -> [InstalledApp] {
        guard !identifiers.isEmpty else {
            log("browser: MHA catalog returned no bundle candidates")
            return []
        }

        var apps: [InstalledApp] = []
        for (index, bundleID) in identifiers.enumerated() {
            var lookupError: NSString?
            guard let containerPath = MCMActivateContainerPath(
                2,
                bundleID,
                false,
                &lookupError
            ),
                  isApplicationContainerPath(containerPath) else {
                if index < 3 {
                    let detail = lookupError.map { String($0) } ?? "invalid app-data path"
                    log("mha-candidate[\(index)]: \(bundleID) -> \(detail)")
                }
                continue
            }

            let rawInfo = appInfoForBundleID(bundleID) as? [String: Any] ?? [:]
            let metadata = bundleMetadata[bundleID]
            apps.append(InstalledApp(
                bundleID: bundleID,
                name: AppDisplayNamePolicy.resolve(
                    bundleID: bundleID,
                    candidates: [metadata?.displayName, rawInfo["name"] as? String]
                ),
                containerPath: containerPath,
                version: rawInfo["version"] as? String ?? metadata?.version ?? "",
                icon: rawInfo["icon"] as? UIImage
            ))
            if apps.count <= 5 {
                log("browser: MHA-C2 resolved \(bundleID) -> \(containerPath)")
            }
            if apps.count.isMultiple(of: 8) {
                progress?(apps)
            }
        }

        progress?(apps)
        log("browser: MHA-C2 resolved \(apps.count)/\(identifiers.count) bundle candidates")
        return apps
    }

    private static func applicationBundleMetadata(
        at rootPath: String,
        nested: Bool
    ) -> [ApplicationBundleMetadata] {
        let handle = grantContainerAccess(rootPath)
        defer {
            if handle >= 0 { bad_query_release(handle) }
        }

        let fileManager = FileManager.default
        guard let rootEntries = try? fileManager.contentsOfDirectory(atPath: rootPath) else {
            log("browser: app-bundle metadata unavailable root=\(rootPath) grant=\(handle)")
            return []
        }

        let bundlePaths: [String]
        if nested {
            bundlePaths = rootEntries.prefix(2_048).flatMap { entry -> [String] in
                guard UUID(uuidString: entry) != nil else { return [] }
                let containerPath = (rootPath as NSString).appendingPathComponent(entry)
                let children = (try? fileManager.contentsOfDirectory(atPath: containerPath)) ?? []
                return children.prefix(16).compactMap { child in
                    guard child.hasSuffix(".app") else { return nil }
                    return (containerPath as NSString).appendingPathComponent(child)
                }
            }
        } else {
            bundlePaths = rootEntries.prefix(2_048).compactMap { entry in
                guard entry.hasSuffix(".app") else { return nil }
                return (rootPath as NSString).appendingPathComponent(entry)
            }
        }

        return bundlePaths.compactMap { bundlePath in
            let infoPath = (bundlePath as NSString).appendingPathComponent("Info.plist")
            let infoSize = (try? fileManager.attributesOfItem(atPath: infoPath)[.size] as? NSNumber)?
                .int64Value ?? 0
            guard infoSize > 0, infoSize <= 2 * 1_024 * 1_024 else { return nil }
            guard let plistData = try? Data(contentsOf: URL(fileURLWithPath: infoPath)) else {
                return nil
            }
            return ApplicationBundleMetadataReader.metadata(
                from: plistData,
                localizedInfo: Bundle(path: bundlePath)?.localizedInfoDictionary
            )
        }
    }

    static func launchServicesStoreIdentifiers() -> [String] {
        var cachePaths: [String] = []
        var seenCachePaths = Set<String>()

        func addCachePath(_ rawPath: String) {
            let path = ContainerDiscoveryMerger.canonicalPath(rawPath)
            guard !path.isEmpty, seenCachePaths.insert(path).inserted else { return }
            cachePaths.append(path)
        }

        var leasedCachePaths = Set<String>()
        var serviceLookupError: NSString?
        if let servicePath = MCMActivateContainerPath(
            10,
            "com.apple.lsd",
            false,
            &serviceLookupError
        ) {
            let cachePath = (servicePath as NSString).appendingPathComponent("Library/Caches")
            addCachePath(cachePath)
            leasedCachePaths.insert(ContainerDiscoveryMerger.canonicalPath(cachePath))
        } else if shouldUseBadQuery {
            let detail = serviceLookupError.map { String($0) } ?? "no path"
            log("browser: MCM com.apple.lsd activation unavailable detail=\(detail)")
        }

        let traversedSystemDirectories = enumerateDirectoriesWithTraversalGrant(path: systemDataRoot)
        let systemDirectories = traversedSystemDirectories.isEmpty
            ? enumerateDirectories(path: systemDataRoot)
            : traversedSystemDirectories
        for directory in systemDirectories {
            // Attempt the raw metadata read even without a traversal grant:
            // it succeeds when the sandbox escape is active, which is the
            // only path left when MCM/bad_query grants are denied.
            guard readContainerMetadata(containerPath: directory)?.bundleID == "com.apple.lsd" else {
                continue
            }
            addCachePath((directory as NSString).appendingPathComponent("Library/Caches"))
        }

        // Older and Simulator layouts keep the same store outside the MCM
        // service-container layout. They are harmless fallbacks on device.
        addCachePath("/var/db/lsd")
        addCachePath("/var/mobile/Library/Caches")

        var identifiers: [String] = []
        var seenIdentifiers = Set<String>()
        let maximumCandidateCount = 65_536

        for cachePath in cachePaths where identifiers.count < maximumCandidateCount {
            let hasLease = leasedCachePaths.contains(
                ContainerDiscoveryMerger.canonicalPath(cachePath)
            )
            let handle: Int64
            if hasLease || !shouldUseBadQuery {
                handle = -1
            } else {
                handle = grantContainerAccess(cachePath)
                if handle < 0 {
                    log("browser: LaunchServices traversal grant failed \(cachePath) -> \(handle)")
                    continue
                }
            }
            defer {
                if handle >= 0 { bad_query_release(handle) }
            }

            let names = (try? FileManager.default.contentsOfDirectory(atPath: cachePath)) ?? []
            for name in names where identifiers.count < maximumCandidateCount {
                guard name.hasPrefix("com.apple.LaunchServices-"),
                      name.hasSuffix("-v2.csstore") else {
                    continue
                }
                let storePath = (cachePath as NSString).appendingPathComponent(name)
                guard let size = (try? FileManager.default.attributesOfItem(atPath: storePath)[.size]) as? NSNumber,
                      size.uint64Value > 0,
                      size.uint64Value <= 64 * 1_024 * 1_024,
                      let data = try? Data(contentsOf: URL(fileURLWithPath: storePath), options: .mappedIfSafe) else {
                    continue
                }
                let remaining = maximumCandidateCount - identifiers.count
                let extracted = LaunchServicesCandidateExtractor.identifiers(from: data, limit: remaining)
                for identifier in extracted where seenIdentifiers.insert(identifier).inserted {
                    identifiers.append(identifier)
                }
                log("browser: LaunchServices store \(name) bytes=\(data.count) candidates=\(identifiers.count)")
            }
        }

        log("browser: LaunchServices store total candidates=\(identifiers.count)")
        return identifiers
    }

    static func isApplicationContainerPath(_ path: String) -> Bool {
        let canonicalRoot = ContainerDiscoveryMerger.canonicalPath(appDataRoot)
        let canonicalPath = ContainerDiscoveryMerger.canonicalPath(path)
        guard canonicalPath.hasPrefix(canonicalRoot + "/") else { return false }
        return UUID(uuidString: (canonicalPath as NSString).lastPathComponent) != nil
    }

    // MARK: Filesystem discovery

    static func enumerateDirectories(path: String, maxInode: Int64 = 2_000_000, quiet: Bool = false) -> [String] {
        let clean = path.hasSuffix("/") ? String(path.dropLast()) : path
        guard clean.hasPrefix("/") else { return [] }

        if let names = try? FileManager.default.contentsOfDirectory(atPath: clean), !names.isEmpty {
            return names.map { (clean as NSString).appendingPathComponent($0) }
        }

        if BlobSwapBridge.isActive, BlobSwapBridge.grantPath(clean),
           let names = try? FileManager.default.contentsOfDirectory(atPath: clean), !names.isEmpty {
            return names.map { (clean as NSString).appendingPathComponent($0) }
        }

        var pathC = clean.utf8CString.map { Int8($0) }
        guard let result = bad_query_list(&pathC, maxInode) else {
            if !quiet { log("enumerate: NULL for \(clean)") }
            return []
        }
        defer { free(result) }
        let list = String(cString: result).components(separatedBy: "\n").filter { !$0.isEmpty }
        if !quiet {
            if !list.isEmpty {
                log("enumerate: inode fallback for \(clean) -> \(list.count) entries")
            } else {
                log("enumerate: FileManager+inode unavailable for \(clean)")
            }
        }
        return list
    }

    static func enumerateDirectoriesWithTraversalGrant(path: String) -> [String] {
        if !shouldUseBadQuery {
            if let names = try? FileManager.default.contentsOfDirectory(atPath: path), !names.isEmpty {
                return names.map { (path as NSString).appendingPathComponent($0) }
            }
            return enumerateDirectories(path: path)
        }

        let handle = grantContainerAccess(path)
        if handle >= 0 {
            defer { bad_query_release(handle) }
            if let names = try? FileManager.default.contentsOfDirectory(atPath: path), !names.isEmpty {
                return names.map { (path as NSString).appendingPathComponent($0) }
            }
        } else {
            log("browser: root traversal grant failed \(path) -> \(handle)")
        }

        return enumerateDirectories(path: path)
    }

    static func readContainerMetadata(containerPath: String) -> ContainerMetadata? {
        // Try multiple possible metadata paths
        let possiblePaths = [
            metadataPath(for: containerPath),
            (containerPath as NSString).appendingPathComponent(".MCMMetadata.plist"),
            (containerPath as NSString).appendingPathComponent("Documents/.com.apple.mobile_container_manager.metadata.plist"),
            (appDataRoot as NSString).appendingPathComponent("../../../Shared/AppGen/\((containerPath as NSString).lastPathComponent)/MCMMetadata.plist")
        ]

        for metadataPath in possiblePaths {
            if let metadata = tryReadMetadataFile(at: metadataPath) {
                return metadata
            }
        }

        // Last resort: try to find Info.plist and extract bundle ID
        if let bundleIDFromInfo = extractBundleIDFromContainer(containerPath) {
            return ContainerMetadata(bundleID: bundleIDFromInfo, displayName: "")
        }

        return nil
    }

    private static func tryReadMetadataFile(at path: String) -> ContainerMetadata? {
        var data: Data?

        // Try fopen first
        if let fd = fopen(path, "r") {
            defer { fclose(fd) }
            var buffer = [UInt8](repeating: 0, count: 65536)
            var bytes: [UInt8] = []
            while true {
                let n = fread(&buffer, 1, buffer.count, fd)
                if n <= 0 { break }
                bytes.append(contentsOf: buffer[0..<n])
            }
            if !bytes.isEmpty { data = Data(bytes) }
        }

        // Try FileManager
        if data == nil {
            data = try? Data(contentsOf: URL(fileURLWithPath: path))
        }

        guard let validData = data else { return nil }

        guard let plist = try? PropertyListSerialization.propertyList(from: validData, options: [], format: nil) as? [String: Any] else {
            return nil
        }

        let bundleID = plist["MCMMetadataIdentifier"] as? String ?? ""
        var displayName = ""
        if let info = plist["MCMMetadataInfo"] as? [String: Any] {
            displayName = (info["CFBundleDisplayName"] as? String) ?? (info["CFBundleName"] as? String) ?? ""
        }

        if !bundleID.isEmpty {
            return ContainerMetadata(bundleID: bundleID, displayName: displayName)
        }
        return nil
    }

    private static func extractBundleIDFromContainer(_ containerPath: String) -> String? {
        // Try Info.plist in the bundle directory
        let infoPlistPath = (containerPath as NSString).appendingPathComponent("Info.plist")
        if let data = try? Data(contentsOf: URL(fileURLWithPath: infoPlistPath)),
           let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
           let bundleID = plist["CFBundleIdentifier"] as? String {
            return bundleID
        }
        return nil
    }

    private static func matchesContainerByBundleArtifacts(containerPath: String, bundleID: String) -> Bool {
        let candidates = [
            "Library/Preferences/\(bundleID).plist",
            "Library/Caches/\(bundleID)",
            "Library/HTTPStorages/\(bundleID)",
            "Library/Saved Application State/\(bundleID).savedState",
            "Library/WebKit/\(bundleID)",
            "Library/Cookies/\(bundleID).binarycookies"
        ]
        for rel in candidates {
            let full = (containerPath as NSString).appendingPathComponent(rel)
            if access(full, F_OK) == 0 {
                return true
            }
        }
        return false
    }

    static func metadataPath(for containerPath: String) -> String {
        (containerPath as NSString).appendingPathComponent(
            ".com.apple.mobile_container_manager.metadata.plist"
        )
    }

    static func grantContainerAccess(_ containerPath: String) -> Int64 {
        // Khi BlobSwap (hotd0g) đã mở quyền sandbox thì không cần gọi bad_query
        if BlobSwapBridge.isActive {
            _ = BlobSwapBridge.grantPath(containerPath)
            return -1
        }
        guard shouldUseBadQuery else { return -1 }
        let clean = containerPath.hasSuffix("/") ? String(containerPath.dropLast()) : containerPath
        var pathC = clean.utf8CString.map { Int8($0) }

        if let appGroup = KernelExploit.primaryAppGroup, !appGroup.isEmpty {
            if let groupURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) {
                var groupC = appGroup.utf8CString.map { Int8($0) }
                var groupRootC = groupURL.path.utf8CString.map { Int8($0) }
                let wqHandle = worse_query_grant(&groupC, &groupRootC, &pathC)
                if wqHandle >= 0 {
                    return wqHandle
                }
            }
            var groupC = appGroup.utf8CString.map { Int8($0) }
            let handle = bad_query(&pathC, true, &groupC, false)
            if handle >= 0 {
                return handle
            }
        }
        return bad_query(&pathC, true, nil, false)
    }

    static func containersFromFilesystem() -> [InstalledApp] {
        let grantedDirectories = enumerateDirectoriesWithTraversalGrant(path: appDataRoot)
        let dirs: [String]
        if grantedDirectories.isEmpty {
            dirs = enumerateDirectories(path: appDataRoot)
            log("browser: filesystem root=\(appDataRoot) inode fallback enumerated \(dirs.count) containers")
        } else {
            dirs = grantedDirectories
            log("browser: filesystem root=\(appDataRoot) traversal enumerated \(dirs.count) containers")
        }
        let apps = dirs.compactMap { dir -> InstalledApp? in
            let uuid = (dir as NSString).lastPathComponent
            guard UUID(uuidString: uuid) != nil else { return nil }
            let fallback = ContainerIdentityResolver.fallbackIdentity(containerPath: dir)
            return InstalledApp(
                bundleID: fallback.bundleID,
                name: fallback.displayName,
                containerPath: dir,
                version: "",
                icon: nil
            )
        }
        log("browser: filesystem accepted \(apps.count)/\(dirs.count) app containers")
        return apps
    }

    static func inferredApp(
        for fallback: InstalledApp,
        knownAppsByBundleID: [String: InstalledApp],
        launchServicesIdentifiers: Set<String>
    ) -> InstalledApp? {
        guard UUID(uuidString: fallback.bundleID) != nil else { return fallback }

        // Read the MCM metadata plist directly. With the sandbox escape
        // active the raw read succeeds even when every MCM/bad_query grant
        // is denied; without it the read simply fails and we fall through.
        if let metadata = readContainerMetadata(containerPath: fallback.containerPath) {
            let bundleID = metadata.bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
            if ContainerBundleCandidateResolver.isValidBundleIdentifier(bundleID),
               !bundleID.hasPrefix("systemgroup.") {
                let info = appInfoForBundleID(bundleID) as? [String: Any] ?? [:]
                let resolvedName = metadata.displayName.isEmpty
                    ? (info["name"] as? String ?? bundleID)
                    : metadata.displayName
                return InstalledApp(
                    bundleID: bundleID,
                    name: resolvedName,
                    containerPath: fallback.containerPath,
                    version: info["version"] as? String ?? "",
                    icon: info["icon"] as? UIImage
                )
            }
        } else if BlobSwapBridge.isActive, BlobSwapBridge.grantPath(fallback.containerPath),
                  let metadata = readContainerMetadata(containerPath: fallback.containerPath) {
            let bundleID = metadata.bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
            if ContainerBundleCandidateResolver.isValidBundleIdentifier(bundleID),
               !bundleID.hasPrefix("systemgroup.") {
                let info = appInfoForBundleID(bundleID) as? [String: Any] ?? [:]
                let resolvedName = metadata.displayName.isEmpty
                    ? (info["name"] as? String ?? bundleID)
                    : metadata.displayName
                return InstalledApp(
                    bundleID: bundleID,
                    name: resolvedName,
                    containerPath: fallback.containerPath,
                    version: info["version"] as? String ?? "",
                    icon: info["icon"] as? UIImage
                )
            }
        }

        let handle = grantContainerAccess(fallback.containerPath)
        defer {
            if handle >= 0 { bad_query_release(handle) }
        }

        let libraryPath = (fallback.containerPath as NSString).appendingPathComponent("Library")
        let savedStatePath = (libraryPath as NSString).appendingPathComponent("Saved Application State")
        let preferencesPath = (libraryPath as NSString).appendingPathComponent("Preferences")
        let savedStates = (try? FileManager.default.contentsOfDirectory(atPath: savedStatePath)) ?? []
        let preferences = (try? FileManager.default.contentsOfDirectory(atPath: preferencesPath)) ?? []
        let strongCandidates = ContainerBundleCandidateResolver.candidates(
            savedStateNames: savedStates,
            preferenceFileNames: []
        )
        let candidates = ContainerBundleCandidateResolver.candidates(
            savedStateNames: savedStates,
            preferenceFileNames: preferences
        )

        func resolvedApp(from candidates: [String], source: String) -> InstalledApp? {
            for bundleID in candidates {
                if let known = knownAppsByBundleID[bundleID] {
                    return InstalledApp(
                        bundleID: bundleID,
                        name: known.name,
                        containerPath: fallback.containerPath,
                        version: known.version,
                        icon: known.icon
                    )
                }

                let info = appInfoForBundleID(bundleID) as? [String: Any] ?? [:]
                guard info["found"] as? Bool == true else { continue }
                return InstalledApp(
                    bundleID: bundleID,
                    name: info["name"] as? String ?? bundleID,
                    containerPath: fallback.containerPath,
                    version: info["version"] as? String ?? "",
                    icon: info["icon"] as? UIImage
                )
            }

            guard let bundleID = ContainerBundleCandidateResolver.confirmedCandidate(
                candidates: candidates,
                launchServicesIdentifiers: launchServicesIdentifiers
            ) else {
                return nil
            }
            let uuid = (fallback.containerPath as NSString).lastPathComponent
            log("browser: content+LaunchServices confirmed \(uuid) -> \(bundleID) source=\(source)")
            return InstalledApp(
                bundleID: bundleID,
                name: bundleID,
                containerPath: fallback.containerPath,
                version: "",
                icon: nil
            )
        }

        if let app = resolvedApp(from: candidates, source: "state/preferences") {
            return app
        }
        if let bundleID = strongCandidates.first {
            return InstalledApp(
                bundleID: bundleID,
                name: bundleID,
                containerPath: fallback.containerPath,
                version: "",
                icon: nil
            )
        }

        let artifactPaths = [
            (libraryPath as NSString).appendingPathComponent("SplashBoard/Snapshots"),
            (libraryPath as NSString).appendingPathComponent("Caches/Snapshots"),
            (libraryPath as NSString).appendingPathComponent("Cookies"),
            (libraryPath as NSString).appendingPathComponent("WebKit")
        ]
        let artifactNames = artifactPaths.flatMap {
            (try? FileManager.default.contentsOfDirectory(atPath: $0)) ?? []
        }
        let artifactCandidates = ContainerBundleCandidateResolver.candidates(
            savedStateNames: [],
            preferenceFileNames: [],
            artifactNames: artifactNames
        )
        if let app = resolvedApp(from: artifactCandidates, source: "artifacts") {
            return app
        }

        let uuid = (fallback.containerPath as NSString).lastPathComponent
        let preview = (candidates + artifactCandidates).prefix(6).joined(separator: ",")
        log("browser: unresolved \(uuid) metadata=unavailable savedStates=\(savedStates.count) preferences=\(preferences.count) artifacts=\(artifactNames.count) candidates=[\(preview)]")
        return nil
    }

    static func inferUnidentifiedApps(
        in apps: [InstalledApp],
        knownApps: [InstalledApp],
        launchServicesIdentifiers: Set<String> = []
    ) -> [InstalledApp] {
        let knownByBundleID = Dictionary(knownApps.map { ($0.bundleID, $0) }, uniquingKeysWith: { first, _ in first })
        var inferredCount = 0
        let result = apps.enumerated().map { index, app -> InstalledApp in
            guard UUID(uuidString: app.bundleID) != nil,
                  let inferred = autoreleasepool(invoking: {
                      inferredApp(
                        for: app,
                        knownAppsByBundleID: knownByBundleID,
                        launchServicesIdentifiers: launchServicesIdentifiers
                      )
                  }) else {
                return app
            }
            inferredCount += 1
            if inferredCount <= 5 {
                log("browser: inferred \((app.containerPath as NSString).lastPathComponent) -> \(inferred.bundleID)")
            }
            return inferred
        }
        let unresolvedCount = result.filter { UUID(uuidString: $0.bundleID) != nil }.count
        log("browser: inferred identities for \(inferredCount)/\(apps.count) merged containers; unresolved=\(unresolvedCount)")
        return result
    }

    // MARK: File browsing

    static func listFiles(at path: String) -> [FileEntry] {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(atPath: path) else {
            log("listFiles: FAILED for \(path) errno=\(errno)")
            return []
        }
        var entries: [FileEntry] = []
        for item in items {
            if item.hasPrefix(".") { continue }
            let full = (path as NSString).appendingPathComponent(item)
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: full, isDirectory: &isDir) else { continue }
            let size = isDir.boolValue ? 0 : ((try? fm.attributesOfItem(atPath: full)[.size] as? Int64) ?? 0)
            entries.append(FileEntry(name: item, path: full, isDirectory: isDir.boolValue, size: size))
        }
        return entries.sorted {
            if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    static func readTextFile(at path: String, limit: Int = 200_000) -> String {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else {
            return "Unable to read file."
        }
        let truncated = data.prefix(limit)
        if let text = String(data: truncated, encoding: .utf8) {
            return data.count > limit ? text + "\n… [truncated]" : text
        }
        if let text = String(data: truncated, encoding: .utf16) {
            return data.count > limit ? text + "\n… [truncated]" : text
        }
        return "Binary data (\(data.count) bytes) — not text."
    }
}
