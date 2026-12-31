import CryptoKit
import Foundation

// MARK: - Logging Configuration
// Tự động đồng bộ với `PatchLogConfig.mode` ở GamePatchesView ("dev" -> bật, "public" -> tắt)
private var IS_LOGGING_DISABLED: Bool {
    !PatchLogConfig.isEnabled
}

enum DevicePatchService {
    /// Neutral patch placeholder (0 method hook) used when disabling `.bytes` rules without original backup.
    private static let neutralPatchBase64 = "y6K0DbIZo2ZkSUZpeC5JTEZpeEludGVyZmFjZUJyaWRnZSwgQXNzZW1ibHktQ1NoYXJwLCBWZXJzaW9uPTAuODYuMC41MTgsIEN1bHR1cmU9bmV1dHJhbCwgUHVibGljS2V5VG9rZW49bnVsbAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABjSUZpeC5XcmFwcGVyc01hbmFnZXJJbXBsLCBBc3NlbWJseS1DU2hhcnAsIFZlcnNpb249MC44Ni4wLjUxOCwgQ3VsdHVyZT1uZXV0cmFsLCBQdWJsaWNLZXlUb2tlbj1udWxsSywgQXNzZW1ibHktQ1NoYXJwLCBWZXJzaW9uPTAuODYuMC41MTgsIEN1bHR1cmU9bmV1dHJhbCwgUHVibGljS2V5VG9rZW49bnVsbAAAAAAAAAAAAA=="

    static var neutralPatchFallbackData: Data? {
        Data(base64Encoded: neutralPatchBase64)
    }

    /// Runtime toggle - Tự động bật theo PatchLogConfig.isEnabled để thu thập đầy đủ log developer
    static var isLoggingEnabled: Bool = PatchLogConfig.isEnabled

    /// Toggle logging on/off at runtime
    static func toggleLogging() {
        isLoggingEnabled.toggle()
        AppLog.shared.append("[PATCH] Chế độ chi tiết: \(isLoggingEnabled ? "BẬT" : "TẮT")")
    }

    @inline(__always)
    private static func log(_ message: String) {
        print("[PATCH] \(message)")
        AppLog.shared.append("[PATCH] \(message)")
    }

    @inline(__always)
    private static func logInfo(_ message: String) {
        print("[PATCH] \(message)")
        AppLog.shared.append("[PATCH] \(message)")
    }

    @inline(__always)
    private static func logError(_ message: String) {
        print("[PATCH ERROR] \(message)")
        AppLog.shared.append("[PATCH ERROR] ❌ \(message)")
    }

    static func apply(project: PatchProject) throws -> PatchTransactionReceipt {
        let bundleIDs = orderedBundleIdentifiers(in: project)
        logInfo("Applying project: \(project.name)")

        return try withResolvedContainers(bundleIDs: bundleIDs) { roots in
            try PatchTransaction.apply(
                project: project,
                backupRoot: try PatchProjectLibrary.backupRootURL(),
                containerResolver: { bundleID in
                    guard let root = roots[bundleID] else {
                        logError("App not found: \(bundleID)")
                        throw PatchPackageError.targetAppUnavailable(bundleID)
                    }
                    return root
                }
            )
        }
    }

    static func restore(receipt: PatchTransactionReceipt) throws {
        let bundleIDs = try PatchTransaction.requiredBundleIdentifiers(for: receipt)
        logInfo("Restoring receipt: \(receipt.id.uuidString.prefix(8))...")
        try withResolvedContainers(bundleIDs: bundleIDs) { roots in
            try PatchTransaction.restore(
                receipt: receipt,
                containerResolver: { bundleID in
                    guard let root = roots[bundleID] else {
                        logError("App not found: \(bundleID)")
                        throw PatchPackageError.targetAppUnavailable(bundleID)
                    }
                    return root
                }
            )
        }
    }

    static func latestReceipt(projectID: UUID) -> PatchTransactionReceipt? {
        guard let backupRoot = try? PatchProjectLibrary.backupRootURL() else { return nil }
        return PatchTransaction.latestReceipt(projectID: projectID, backupRoot: backupRoot)
    }

    /// Toggle a single rule on/off instantly — no full project transaction needed
    /// because both contents (replacement + original) are bundled in the package.
    /// Bật hoặc tắt hàng loạt rules của một Project trong 1 lần ghi AirTraffic duy nhất (Single-Shot Fast Batch)
    static func setProjectRulesState(_ isOn: Bool, project: PatchProject, rules: [PatchRule], fallbackBundleID: String? = nil) throws {
        var targetBundleID = rules.first(where: { !$0.bundleID.isEmpty })?.bundleID ?? (fallbackBundleID ?? "")
        if targetBundleID.isEmpty { targetBundleID = "com.dts.freefireth" }

        AppLog.shared.append("========================================")
        AppLog.shared.append("[PATCH] ⚙️ Khởi động: \(isOn ? "BẬT" : "TẮT") \(rules.count) rules cho \(targetBundleID)")
        logInfo("\(isOn ? "Enabling" : "Disabling") batch \(rules.count) rules for \(targetBundleID)")

        // 1. Tìm container đường dẫn của game
        AppLog.shared.append("[PATCH] 🔍 Đang dò tìm container cho: \(targetBundleID)...")
        var containerPath = ContainerStore.resolveAppContainerPath(bundleID: targetBundleID)

        if containerPath == nil, let fb = fallbackBundleID, !fb.isEmpty, fb != targetBundleID {
            AppLog.shared.append("[PATCH] 🔄 Thử fallback bundleID: \(fb)...")
            targetBundleID = fb
            containerPath = ContainerStore.resolveAppContainerPath(bundleID: fb)
        }

        if containerPath == nil {
            // Cross-fallback between FreeFire TH and MAX
            if targetBundleID == "com.dts.freefireth" {
                AppLog.shared.append("[PATCH] 🔄 Thử tìm container Free Fire MAX (com.dts.freefiremax)...")
                containerPath = ContainerStore.resolveAppContainerPath(bundleID: "com.dts.freefiremax")
                if containerPath != nil { targetBundleID = "com.dts.freefiremax" }
            } else if targetBundleID == "com.dts.freefiremax" {
                AppLog.shared.append("[PATCH] 🔄 Thử tìm container Free Fire TH (com.dts.freefireth)...")
                containerPath = ContainerStore.resolveAppContainerPath(bundleID: "com.dts.freefireth")
                if containerPath != nil { targetBundleID = "com.dts.freefireth" }
            }
        }

        guard let finalContainer = containerPath, !finalContainer.isEmpty else {
            logError("Target app container unavailable for: \(targetBundleID)")
            AppLog.shared.append("[PATCH] ❌ Không tìm thấy container cho app: \(targetBundleID)")
            throw PatchPackageError.message("Không tìm thấy app game (\(targetBundleID)). Hãy mở game ít nhất 1 lần rồi thử lại.")
        }

        // --- TIER 1: GHI TRỰC TIẾP POSIX (Tốc độ tức thì ~1-3ms) ---
        // Nếu thiết bị có quyền sandbox (TrollStore, Jailbreak, MDC, KFD, bad_query hoặc container đã mở quyền):
        if ContainerStore.isApplicationContainerPath(finalContainer) {
            AppLog.shared.append("[PATCH] ⚡ Tier 1: Thử ghi trực tiếp POSIX vào \(finalContainer)/Documents...")
            let grantHandle = ContainerStore.grantContainerAccess(finalContainer)
            defer {
                if grantHandle >= 0 {
                    bad_query_release(grantHandle)
                }
            }
            if grantHandle < 0 && BlobSwapBridge.isActive {
                _ = BlobSwapBridge.grantPath(finalContainer)
            }

            let docsURL = URL(fileURLWithPath: finalContainer, isDirectory: true).appendingPathComponent("Documents", isDirectory: true)
            let neutralData = Data(base64Encoded: Self.neutralPatchBase64)
            var directSuccess = true
            var posixErr: Error?

            func tryWriteAllRules() -> (ok: Bool, err: Error?) {
                for rule in rules {
                    let cleanRel = (try? PatchPathValidator.canonicalRelativePath(rule.relativePath)) ?? rule.relativePath
                    let subPath: String
                    if cleanRel.hasPrefix("Documents/") {
                        subPath = String(cleanRel.dropFirst("Documents/".count))
                    } else if cleanRel == "Documents" {
                        subPath = rule.replacementFilename
                    } else {
                        subPath = cleanRel
                    }

                    let targetFile = docsURL.appendingPathComponent(subPath)
                    let parentDir = targetFile.deletingLastPathComponent()

                    if isOn {
                        do {
                            if !FileManager.default.fileExists(atPath: parentDir.path) {
                                try FileManager.default.createDirectory(at: parentDir, withIntermediateDirectories: true)
                            }
                            try PatchOriginalBackupStore.captureOriginalIfNeeded(
                                targetURL: targetFile,
                                bundleID: targetBundleID,
                                relativePath: cleanRel,
                                projectID: project.id,
                                rule: rule,
                                neutralPatchData: neutralData
                            )
                            try PatchOriginalBackupStore.atomicWritePreservingAttributes(
                                rule.replacementData,
                                to: targetFile
                            )
                        } catch {
                            return (false, error)
                        }
                    } else {
                        do {
                            try PatchOriginalBackupStore.restoreOriginal(
                                to: targetFile,
                                bundleID: targetBundleID,
                                relativePath: cleanRel,
                                projectID: project.id,
                                rule: rule,
                                neutralPatchData: neutralData
                            )
                        } catch {
                            return (false, error)
                        }
                    }
                }
                return (true, nil)
            }

            let firstAttempt = tryWriteAllRules()
            directSuccess = firstAttempt.ok
            posixErr = firstAttempt.err

            if !directSuccess {
                // Nếu chưa bật hotd0g hoặc cần grant trực tiếp cho container này -> thử hotd0g rồi ghi lại
                if BlobSwapBridge.isActive || KernelExploit.activateHotdogFallback(reason: "Tier 1 POSIX retry for \(targetBundleID)") {
                    if BlobSwapBridge.grantPath(finalContainer) {
                        let retryAttempt = tryWriteAllRules()
                        directSuccess = retryAttempt.ok
                        posixErr = retryAttempt.err
                    }
                }
            }

            if directSuccess {
                AppLog.shared.append("[PATCH] ✅ Tier 1 thành công: Ghi trực tiếp \(rules.count) rules trong 1ms!")

                for rule in rules {
                    UserDefaults.standard.set(isOn, forKey: "patch.rule_state.\(rule.id.uuidString)")
                }
                UserDefaults.standard.synchronize()

                logInfo("SUCCESS (Direct POSIX): \(isOn ? "Enabled" : "Disabled") \(rules.count) rules in 1ms")
                AppLog.shared.append("[PATCH] ⚡ Ghi trực tiếp thành công \(rules.count) rules vào Container (\(targetBundleID))!")
                return
            } else {
                let errDetail = posixErr?.localizedDescription ?? "Sandbox chặn ghi chéo container"
                AppLog.shared.append("[PATCH] ℹ️ Tier 1 không ghi được (\(errDetail)) -> Chuyển sang Standard Transaction")
            }
        }

        // --- TIER 2: STANDARD CONTAINER TRANSACTION FALLBACK ---
        do {
            try withResolvedContainers(bundleIDs: [targetBundleID]) { roots in
                guard let root = roots[targetBundleID] else {
                    throw PatchPackageError.message("Không tìm thấy container cho \(targetBundleID)")
                }
                for rule in rules {
                    try PatchTransaction.setRuleState(isOn, rule: rule, containerRoot: root)
                    UserDefaults.standard.set(isOn, forKey: "patch.rule_state.\(rule.id.uuidString)")
                    logInfo("SUCCESS: \(isOn ? "Enabled" : "Disabled"): \(rule.relativePath)")
                }
                UserDefaults.standard.synchronize()
            }
            logInfo("SUCCESS (Standard Transaction): \(isOn ? "Enabled" : "Disabled") \(rules.count) rules")
            return
        } catch let err as PatchPackageError {
            throw err
        } catch {
            logError("All tiers failed for \(targetBundleID): \(error.localizedDescription)")
            throw PatchPackageError.message("Ghi file thất bại: \(error.localizedDescription)")
        }
    }

    static func setRuleState(_ isOn: Bool, rule: PatchRule, fallbackBundleID: String? = nil) throws {
        try setProjectRulesState(isOn, project: PatchProject(id: UUID(), name: "", rules: [rule]), rules: [rule], fallbackBundleID: fallbackBundleID)
    }

    /// Read what's currently on disk for this rule and report whether it matches
    /// the replacement (`true`), the original (`false`), or neither (`nil`).
    static func currentRuleState(for rule: PatchRule) -> Bool? {
        // 1. Kiểm tra trạng thái đã lưu trong UserDefaults (Ưu tiên hàng đầu cho Jailed iOS với Airlift)
        if let saved = UserDefaults.standard.object(forKey: "patch.rule_state.\(rule.id.uuidString)") as? Bool {
            return saved
        }

        // 2. Kiểm tra trên disk thật nếu có quyền đọc container (TrollStore / Jailbreak)
        if let diskState = try? withResolvedContainers(bundleIDs: [rule.bundleID], operation: { roots -> Bool? in
            guard let root = roots[rule.bundleID] else { return nil }
            return PatchTransaction.currentRuleState(rule: rule, containerRoot: root)
        }) {
            return diskState
        }

        return false
    }

    /// Kết quả thống kê của một lần auto-restore. Caller dùng để log cho user.
    struct AutoRestoreReport {
        var projectsScanned: Int = 0
        var transactionsRestored: Int = 0
        var rulesReverted: Int = 0
        var skipped: Int = 0
        var failures: [(projectName: String, reason: String)] = []
    }

    /// Revert MỌI patch đang active trên thiết bị về file gốc. Được gọi khi
    /// key hết hạn / bị revoke / build bị revoke — giữ nguyên patch project
    /// trong thư viện + license key trong UserDefaults; user gia hạn key
    /// xong vẫn dùng lại được (toggle sẽ tự apply lại).
    ///
    /// Hai cơ chế restore cùng lúc để cover mọi trường hợp:
    ///   1. **Journal-based**: với mọi project có `latestReceipt` (do
    ///      `PatchTransaction.apply` tạo), gọi `restore(receipt:)` để revert
    ///      files theo backup trong `Backups/{projectID}/{transactionID}/`.
    ///   2. **Rule-based**: với mọi rule còn đang bật (`currentRuleState`),
    ///      gọi `setRuleState(false, rule:)` để restore `originalData` được
    ///      bundle trong rule (hoặc xoá file với VIP / new-file rule).
    ///
    /// Mỗi project được xử lý độc lập — một project lỗi (container không
    /// truy cập được, file gốc đã bị xoá khỏi backup, …) không chặn các
    /// project khác. Kết quả tổng hợp trong `AutoRestoreReport`.
    @discardableResult
    static func restoreAllAppliedPatches() -> AutoRestoreReport {
        let items = PatchProjectLibrary.load()
        var report = AutoRestoreReport()
        report.projectsScanned = items.count
        patchLog("Auto-restore: scanning \(items.count) patch project(s)")

        for item in items {
            let projectName = item.project?.name ?? item.summary.packageID.uuidString

            // 1) Revert theo journal (transaction-based apply)
            if let receipt = latestReceipt(projectID: item.id) {
                do {
                    try restore(receipt: receipt)
                    report.transactionsRestored += 1
                    patchLog("Auto-restore: reverted journal \(receipt.id.uuidString.prefix(8))… for \(projectName)")
                } catch let error as PatchPackageError {
                    let msg = "\(error.localizationKey)\(error.localizationArgument.map { ": \($0)" } ?? "")"
                    report.failures.append((projectName: projectName, reason: "journal: \(msg)"))
                    patchLogError("Auto-restore: journal revert failed for \(projectName) — \(msg)")
                } catch {
                    report.failures.append((projectName: projectName, reason: "journal: \(error.localizedDescription)"))
                    patchLogError("Auto-restore: journal revert failed for \(projectName) — \(error.localizedDescription)")
                }
            }

            // 2) Revert từng rule đang ON (toggle-based patches — không có backup riêng,
            //    nhưng rule đã bundle sẵn originalData nên có thể revert an toàn).
            var project = item.project
            if project == nil {
                if let data = try? PatchProjectLibrary.readPackage(at: item.packageURL) {
                    if item.summary.isPasswordProtected {
                        project = (try? PatchPackageCodec.decode(data, password: PatchPackageCodec.defaultServerPassword))?.project
                    } else {
                        project = (try? PatchPackageCodec.decode(data, password: nil))?.project
                    }
                }
            }
            guard let project else {
                report.skipped += 1
                continue
            }
            for rule in project.rules where rule.canToggle {
                let isOn = currentRuleState(for: rule) == true
                guard isOn else { continue }
                do {
                    try setRuleState(false, rule: rule)
                    report.rulesReverted += 1
                    patchLog("Auto-restore: reverted rule \(rule.relativePath) in \(projectName)")
                } catch let error as PatchPackageError {
                    let msg = "\(error.localizationKey)\(error.localizationArgument.map { ": \($0)" } ?? "")"
                    report.failures.append((projectName: projectName, reason: "rule \(rule.relativePath): \(msg)"))
                    patchLogError("Auto-restore: rule revert failed for \(projectName) — \(msg)")
                } catch {
                    report.failures.append((projectName: projectName, reason: "rule \(rule.relativePath): \(error.localizedDescription)"))
                    patchLogError("Auto-restore: rule revert failed for \(projectName) — \(error.localizedDescription)")
                }
            }
        }

        patchLog("Auto-restore: done — \(report.transactionsRestored) transaction(s), \(report.rulesReverted) rule(s), \(report.failures.count) failure(s), \(report.skipped) skipped")
        AppLog.shared.append("[license] auto-restore: \(report.transactionsRestored) txn, \(report.rulesReverted) rule(s) reverted across \(report.projectsScanned) project(s)")
        if !report.failures.isEmpty {
            for f in report.failures {
                AppLog.shared.append("[license] auto-restore FAIL \(f.projectName): \(f.reason)")
            }
        }
        return report
    }

    private static func orderedBundleIdentifiers(in project: PatchProject) -> [String] {
        project.allBundleIdentifiers
    }

    private static func withResolvedContainers<T>(
        bundleIDs: [String],
        operation: ([String: URL]) throws -> T
    ) throws -> T {
        var roots: [String: URL] = [:]

        for bundleID in bundleIDs {
            guard let path = ContainerStore.resolveAppContainerPath(bundleID: bundleID),
                  ContainerStore.isApplicationContainerPath(path) else {
                logError("Cannot resolve container: \(bundleID)")
                throw PatchPackageError.targetAppUnavailable(bundleID)
            }
            roots[bundleID] = PatchPathValidator.canonicalFileURL(URL(fileURLWithPath: path, isDirectory: true))
        }
        return try operation(roots)
    }
}

/// Quản lý cache cục bộ cho các file thô gốc được Admin tải lên server (`/api/original-files`).
/// Khi người dùng Tắt patch mà máy không có bản gốc lưu trước đó (hoặc gói `.3105` không kèm `originalData`),
/// app lấy đúng file gốc từ đây ghi đè trả lại cho game.
enum ServerOriginalFileStore {
    private static let lock = NSLock()
    private static let indexFilename = "index.json"

    private static var rootURL: URL {
        AppPaths.backupsURL.appendingPathComponent("server_originals", isDirectory: true)
    }

    private static var indexURL: URL {
        rootURL.appendingPathComponent(indexFilename)
    }

    private static func fileURL(for item: RemoteOriginalFileSummary) -> URL {
        rootURL.appendingPathComponent("\(item.id).bin")
    }

    private static func normalized(_ path: String) -> String {
        path.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
            .replacingOccurrences(of: "\\", with: "/")
    }

    private static func loadIndex() -> [RemoteOriginalFileSummary] {
        guard let data = try? Data(contentsOf: indexURL),
              let items = try? JSONDecoder().decode([RemoteOriginalFileSummary].self, from: data) else {
            return []
        }
        return items
    }

    private static func saveIndex(_ items: [RemoteOriginalFileSummary]) {
        try? FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: indexURL, options: .atomic)
        }
    }

    private static func sha256Hex(ofFile url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try? handle.read(upToCount: 1_024 * 1_024), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return Data(hasher.finalize()).map { String(format: "%02x", $0) }.joined()
    }

    private static func bestMatch(
        forBundleID bundleID: String,
        relativePath: String,
        in items: [RemoteOriginalFileSummary]
    ) -> RemoteOriginalFileSummary? {
        let normRel = normalized(relativePath)
        let leaf = (normRel as NSString).lastPathComponent
        let cleanBundle = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)

        // 1. Khớp chính xác bundleID + relativePath
        if let exact = items.first(where: {
            !$0.relativePath.isEmpty &&
            $0.bundleID == cleanBundle &&
            normalized($0.relativePath) == normRel
        }) {
            return exact
        }

        // 2. Khớp relativePath dùng chung (bundleID rỗng)
        if let sharedRel = items.first(where: {
            !$0.relativePath.isEmpty &&
            $0.bundleID.isEmpty &&
            normalized($0.relativePath) == normRel
        }) {
            return sharedRel
        }

        // 3. Khớp bundleID + tên file (khi admin up file thô gốc không nhập full relativePath)
        if !leaf.isEmpty, let byBundleFile = items.first(where: {
            $0.bundleID == cleanBundle && $0.fileName == leaf
        }) {
            return byBundleFile
        }

        // 4. Khớp tên file trên mọi bundle (vd FreeFire TH vs MAX dùng chung file tài nguyên)
        if !leaf.isEmpty, let byFile = items.first(where: { $0.fileName == leaf }) {
            return byFile
        }

        return nil
    }

    static func cachedFileURL(bundleID: String, relativePath: String) -> URL? {
        lock.lock()
        let items = loadIndex()
        lock.unlock()

        guard let match = bestMatch(forBundleID: bundleID, relativePath: relativePath, in: items) else {
            return nil
        }
        let target = fileURL(for: match)
        guard FileManager.default.fileExists(atPath: target.path) else {
            return nil
        }
        return target
    }

    static func syncOriginals(bundleID: String? = nil) async {
        guard let items = try? await PatchHubService.fetchOriginalFiles() else { return }
        lock.lock()
        saveIndex(items)
        lock.unlock()

        let targets: [RemoteOriginalFileSummary]
        if let bundleID, !bundleID.isEmpty {
            targets = items.filter { $0.bundleID.isEmpty || $0.bundleID == bundleID }
        } else {
            targets = items
        }

        for item in targets {
            await cacheIfNeeded(item)
        }
    }

    static func ensureCachedOriginals(for rules: [PatchRule], targetBundleID: String) async {
        guard let items = try? await PatchHubService.fetchOriginalFiles() else { return }
        lock.lock()
        saveIndex(items)
        lock.unlock()

        var seenIDs = Set<String>()
        for rule in rules {
            let cleanRel = (try? PatchPathValidator.canonicalRelativePath(rule.relativePath)) ?? rule.relativePath
            let bid = rule.bundleID.isEmpty ? targetBundleID : rule.bundleID
            guard let match = bestMatch(forBundleID: bid, relativePath: cleanRel, in: items)
                    ?? bestMatch(forBundleID: targetBundleID, relativePath: cleanRel, in: items) else {
                continue
            }
            if seenIDs.insert(match.id).inserted {
                await cacheIfNeeded(match)
            }
        }
    }

    private static func cacheIfNeeded(_ item: RemoteOriginalFileSummary) async {
        let dest = fileURL(for: item)
        if FileManager.default.fileExists(atPath: dest.path),
           !item.sha256.isEmpty,
           sha256Hex(ofFile: dest) == item.sha256.lowercased() {
            return
        }

        do {
            let tempURL = try await PatchHubService.downloadOriginalFile(item)
            defer { try? FileManager.default.removeItem(at: tempURL) }
            try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
            let staging = rootURL.appendingPathComponent(".\(item.id).tmp-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: staging) }
            try FileManager.default.moveItem(at: tempURL, to: staging)
            if FileManager.default.fileExists(atPath: dest.path) {
                try? FileManager.default.removeItem(at: dest)
            }
            try FileManager.default.moveItem(at: staging, to: dest)
            AppLog.shared.append("[PATCH] ⬇️ Đã tải cache file thô gốc từ server: \(item.fileName)")
        } catch {
            AppLog.shared.append("[PATCH] ⚠️ Không tải được file thô gốc \(item.fileName): \(error.localizedDescription)")
        }
    }
}

/// Lưu và khôi phục file gốc trong container game theo từng đường dẫn đích (`bundleID + relativePath`),
/// giúp việc bật/tắt công tắc patch luôn giữ nguyên file gốc ban đầu của game trước khi patch.
enum PatchOriginalBackupStore {
    private struct Metadata: Codable {
        let bundleID: String
        let relativePath: String
        let originalExisted: Bool
        let originalSHA256: String?
        var activeRuleIDs: [String]
        var activeProjectIDs: [String]?
    }

    private static let lock = NSLock()
    private static let metadataFilename = "meta.json"
    private static let backupFilename = "original.bin"

    private static func directoryURL(bundleID: String, relativePath: String) -> URL {
        let keyInput = "\(bundleID)\0\(relativePath)"
        let keyHex = SHA256.hash(data: Data(keyInput.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        return AppPaths.backupsURL
            .appendingPathComponent("rule_originals", isDirectory: true)
            .appendingPathComponent(keyHex, isDirectory: true)
    }

    private static func loadMetadata(in dir: URL) -> Metadata? {
        let url = dir.appendingPathComponent(metadataFilename)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Metadata.self, from: data)
    }

    private static func saveMetadata(_ metadata: Metadata, in dir: URL) throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(metadata)
        try data.write(to: dir.appendingPathComponent(metadataFilename), options: .atomic)
    }

    private static func sha256Hex(ofFile url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1_024 * 1_024), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return Data(hasher.finalize()).map { String(format: "%02x", $0) }.joined()
    }

    private static func sha256Hex(of data: Data) -> String {
        Data(SHA256.hash(data: data)).map { String(format: "%02x", $0) }.joined()
    }

    static func atomicWritePreservingAttributes(
        _ data: Data,
        to targetURL: URL,
        fileManager: FileManager = .default
    ) throws {
        let parentDir = targetURL.deletingLastPathComponent()
        if !fileManager.fileExists(atPath: parentDir.path) {
            try fileManager.createDirectory(at: parentDir, withIntermediateDirectories: true)
        }

        let stagingURL = parentDir.appendingPathComponent(".3105-patch-\(UUID().uuidString)")
        var attributes: [FileAttributeKey: Any] = [:]
        if let currentAttrs = try? fileManager.attributesOfItem(atPath: targetURL.path) {
            if let permissions = currentAttrs[.posixPermissions] {
                attributes[.posixPermissions] = permissions
            }
            if let protection = currentAttrs[.protectionKey] {
                attributes[.protectionKey] = protection
            }
        }
        guard fileManager.createFile(atPath: stagingURL.path, contents: data, attributes: attributes) else {
            throw PatchPackageError.applyFailed
        }
        defer { try? fileManager.removeItem(at: stagingURL) }

        let handle = try FileHandle(forWritingTo: stagingURL)
        try handle.synchronize()
        try handle.close()

        guard rename(stagingURL.path, targetURL.path) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EACCES)
        }
    }

    private static func atomicRestoreCopy(from backupURL: URL, to targetURL: URL, fileManager: FileManager) throws {
        let parentDir = targetURL.deletingLastPathComponent()
        if !fileManager.fileExists(atPath: parentDir.path) {
            try fileManager.createDirectory(at: parentDir, withIntermediateDirectories: true)
        }

        let stagingURL = parentDir.appendingPathComponent(".3105-restore-\(UUID().uuidString)")
        defer { try? fileManager.removeItem(at: stagingURL) }

        try fileManager.copyItem(at: backupURL, to: stagingURL)
        if let currentAttrs = try? fileManager.attributesOfItem(atPath: targetURL.path) {
            var retained: [FileAttributeKey: Any] = [:]
            if let permissions = currentAttrs[.posixPermissions] {
                retained[.posixPermissions] = permissions
            }
            if let protection = currentAttrs[.protectionKey] {
                retained[.protectionKey] = protection
            }
            if !retained.isEmpty {
                try? fileManager.setAttributes(retained, ofItemAtPath: stagingURL.path)
            }
        }

        let handle = try FileHandle(forWritingTo: stagingURL)
        try handle.synchronize()
        try handle.close()

        guard rename(stagingURL.path, targetURL.path) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EACCES)
        }
    }

    static func captureOriginalIfNeeded(
        targetURL: URL,
        bundleID: String,
        relativePath: String,
        projectID: UUID? = nil,
        rule: PatchRule,
        neutralPatchData: Data?,
        fileManager: FileManager = .default
    ) throws {
        lock.lock()
        defer { lock.unlock() }

        let dir = directoryURL(bundleID: bundleID, relativePath: relativePath)
        let backupURL = dir.appendingPathComponent(backupFilename)

        // Nếu đã có backup hợp lệ cho đường dẫn này (vd bật nhiều patch trùng 1 file),
        // tuyệt đối không ghi đè bản gốc; chỉ bổ sung rule ID đang dùng.
        if var existingMeta = loadMetadata(in: dir),
           (!existingMeta.originalExisted || fileManager.fileExists(atPath: backupURL.path)) {
            var changed = false
            if !existingMeta.activeRuleIDs.contains(rule.id.uuidString) {
                existingMeta.activeRuleIDs.append(rule.id.uuidString)
                changed = true
            }
            if let pid = projectID?.uuidString {
                var pids = existingMeta.activeProjectIDs ?? []
                if !pids.contains(pid) {
                    pids.append(pid)
                    existingMeta.activeProjectIDs = pids
                    changed = true
                }
            }
            if changed {
                try? saveMetadata(existingMeta, in: dir)
            }
            return
        }

        // Kiểm tra tồn tại bằng lstat để phân biệt đúng ENOENT vs EPERM/EACCES
        var st = stat()
        let statOK = (lstat(targetURL.path, &st) == 0)
        if !statOK {
            let err = errno
            if err != ENOENT {
                throw POSIXError(POSIXErrorCode(rawValue: err) ?? .EACCES)
            }
            let meta = Metadata(
                bundleID: bundleID,
                relativePath: relativePath,
                originalExisted: false,
                originalSHA256: nil,
                activeRuleIDs: [rule.id.uuidString],
                activeProjectIDs: projectID.map { [$0.uuidString] } ?? []
            )
            try saveMetadata(meta, in: dir)
            AppLog.shared.append("[PATCH] 💾 Đã ghi nhận trước khi patch chưa có file gốc: \(relativePath)")
            return
        }

        if (st.st_mode & S_IFMT) == S_IFLNK {
            throw PatchPackageError.symbolicLinkUnsupported
        }

        let fileSize = Int64(st.st_size)
        guard fileSize > 0 else {
            AppLog.shared.append("[PATCH] ⚠️ Bỏ qua backup vì file hiện tại rỗng (0 byte): \(relativePath)")
            return
        }

        let currentDigest = try sha256Hex(ofFile: targetURL)
        if currentDigest == sha256Hex(of: rule.replacementData) {
            // Đã là file replacement hiện tại, không lưu đè thành file gốc
            return
        }
        if let neutral = neutralPatchData, currentDigest == sha256Hex(of: neutral) {
            return
        }

        try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        let stagingBackup = dir.appendingPathComponent(".\(backupFilename).tmp-\(UUID().uuidString)")
        defer { try? fileManager.removeItem(at: stagingBackup) }
        try fileManager.copyItem(at: targetURL, to: stagingBackup)
        if fileManager.fileExists(atPath: backupURL.path) {
            try fileManager.removeItem(at: backupURL)
        }
        try fileManager.moveItem(at: stagingBackup, to: backupURL)

        let meta = Metadata(
            bundleID: bundleID,
            relativePath: relativePath,
            originalExisted: true,
            originalSHA256: currentDigest,
            activeRuleIDs: [rule.id.uuidString],
            activeProjectIDs: projectID.map { [$0.uuidString] } ?? []
        )
        try saveMetadata(meta, in: dir)
        AppLog.shared.append("[PATCH] 💾 Đã sao lưu file gốc (\(fileSize) B): \(relativePath)")
    }

    static func restoreOriginal(
        to targetURL: URL,
        bundleID: String,
        relativePath: String,
        projectID: UUID? = nil,
        rule: PatchRule,
        neutralPatchData: Data?,
        fileManager: FileManager = .default
    ) throws {
        lock.lock()
        defer { lock.unlock() }

        let dir = directoryURL(bundleID: bundleID, relativePath: relativePath)
        let backupURL = dir.appendingPathComponent(backupFilename)
        let meta = loadMetadata(in: dir)

        func clearSiblingRuleStates() {
            guard let meta else { return }
            for id in meta.activeRuleIDs where id != rule.id.uuidString {
                UserDefaults.standard.removeObject(forKey: "patch.rule_state.\(id)")
            }
            if let pids = meta.activeProjectIDs,
               let raw = UserDefaults.standard.string(forKey: "patch.activeProjectStates"),
               var states = try? JSONDecoder().decode([String: Bool].self, from: Data(raw.utf8)) {
                var changed = false
                for pid in pids where pid != projectID?.uuidString {
                    if states[pid] == true {
                        states[pid] = false
                        changed = true
                    }
                }
                if changed, let encoded = try? JSONEncoder().encode(states),
                   let json = String(data: encoded, encoding: .utf8) {
                    UserDefaults.standard.set(json, forKey: "patch.activeProjectStates")
                }
            }
        }

        if let meta, meta.originalExisted, fileManager.fileExists(atPath: backupURL.path) {
            try atomicRestoreCopy(from: backupURL, to: targetURL, fileManager: fileManager)
            clearSiblingRuleStates()
            try? fileManager.removeItem(at: dir)
            AppLog.shared.append("[PATCH] ♻️ Đã khôi phục nguyên bản file gốc trước khi patch: \(relativePath)")
            return
        }

        // Nếu chưa có bản gốc lưu cục bộ (hoặc file .3105 không kèm originalData), ưu tiên lấy file thô gốc từ server
        if let serverOriginalURL = ServerOriginalFileStore.cachedFileURL(bundleID: bundleID, relativePath: relativePath)
            ?? ServerOriginalFileStore.cachedFileURL(bundleID: rule.bundleID, relativePath: relativePath) {
            try atomicRestoreCopy(from: serverOriginalURL, to: targetURL, fileManager: fileManager)
            clearSiblingRuleStates()
            try? fileManager.removeItem(at: dir)
            AppLog.shared.append("[PATCH] ♻️ Đã khôi phục file thô gốc từ server: \(relativePath)")
            return
        }

        if let meta, !meta.originalExisted {
            if fileManager.fileExists(atPath: targetURL.path) {
                try fileManager.removeItem(at: targetURL)
            }
            clearSiblingRuleStates()
            try? fileManager.removeItem(at: dir)
            AppLog.shared.append("[PATCH] 🗑️ Đã xóa file patch (trước khi patch không có file gốc): \(relativePath)")
            return
        }

        // Fallback khi không có backup local (vd patch được bật từ phiên bản app trước đó)
        if let bundledOriginal = rule.originalData {
            try atomicWritePreservingAttributes(bundledOriginal, to: targetURL, fileManager: fileManager)
            clearSiblingRuleStates()
            try? fileManager.removeItem(at: dir)
            AppLog.shared.append("[PATCH] ♻️ Đã khôi phục file gốc đóng gói trong .3105: \(relativePath)")
            return
        }

        if relativePath.hasSuffix(".bytes"), let neutral = neutralPatchData ?? DevicePatchService.neutralPatchFallbackData {
            try atomicWritePreservingAttributes(neutral, to: targetURL, fileManager: fileManager)
            clearSiblingRuleStates()
            try? fileManager.removeItem(at: dir)
            AppLog.shared.append("[PATCH] ♻️ Đã đưa file .bytes về trạng thái trung tính (không có backup): \(relativePath)")
            return
        }

        if fileManager.fileExists(atPath: targetURL.path) {
            try fileManager.removeItem(at: targetURL)
        }
        clearSiblingRuleStates()
        try? fileManager.removeItem(at: dir)
        AppLog.shared.append("[PATCH] ⚠️ Không có backup file gốc, đã xóa file patch để game tải lại bản sạch: \(relativePath)")
    }
}
