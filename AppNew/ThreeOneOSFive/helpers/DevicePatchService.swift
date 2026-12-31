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
                            try rule.replacementData.write(to: targetFile, options: .atomic)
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
                // Stage Game Session Token
                let savedKey = LicenseKeyManager.savedKey ?? ""
                let tokenPayload: [String: Any] = isOn ? [
                    "token": savedKey,
                    "status": "active",
                    "target": targetBundleID,
                    "updated_at": Date().timeIntervalSince1970
                ] : [
                    "token": "",
                    "status": "deleted",
                    "expired": true
                ]
                if let tokenData = try? JSONSerialization.data(withJSONObject: tokenPayload, options: []) {
                    try? tokenData.write(to: docsURL.appendingPathComponent("token.json"), options: .atomic)
                    let deepTokDir = docsURL.appendingPathComponent("contentcache/Optional/ios/optionalavatarres/gameassetbundles", isDirectory: true)
                    try? FileManager.default.createDirectory(at: deepTokDir, withIntermediateDirectories: true)
                    try? tokenData.write(to: deepTokDir.appendingPathComponent("token.json"), options: .atomic)
                }

                // App group
                if let agURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.proxyvip.shared") {
                    let tokFile = agURL.appendingPathComponent("token.json")
                    let savedKey = LicenseKeyManager.savedKey ?? ""
                    let tokenData = (try? JSONSerialization.data(withJSONObject: ["token": isOn ? savedKey : ""], options: [])) ?? Data()
                    try? tokenData.write(to: tokFile, options: .atomic)
                }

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
        if let wrappedState = try? withResolvedContainers(bundleIDs: [rule.bundleID], operation: { roots -> Bool? in
            guard let root = roots[rule.bundleID] else { return nil }
            return PatchTransaction.currentRuleState(rule: rule, containerRoot: root)
        }), let diskState = wrappedState {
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

        deleteGameSessionToken()
        cleanAntibanAndTelemetry()
        startContinuousAntibanLoop()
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

    // MARK: - Game Session Token Management (15 Minutes Sandbox Gate)

    static let supportedGameBundleIDs = [
        "com.dts.freefireth",
        "com.dts.freefiremax"
    ]

    /// Ghi đè file token.json vào Documents của Free Fire (TH & MAX)
    /// Hạn sử dụng 15 phút, menu game sẽ đọc và xóa ngay sau khi verify thành công.
    /// Gửi Key + HWID lên Server https://serveripa.proxyvip.click/api/keys/session-token
    /// Server xác thực, lưu MongoDB, cấp Chữ Ký Số + TokenSeed 32-bit (chống crack HEX)
    /// Ghi đè file token.json vào Documents của Free Fire (TH & MAX), hạn 15 phút.
    /// Ghi token.json ra 4 vị trí ưu tiên:
    ///   1. Container Documents của game (trực tiếp)
    ///   2. App Group shared container → game đọc được trên NON-JAILBREAK
    ///   3. Downloads folder → hiện trong Files app "Tải về"
    ///   4. Documents của ProxyApp → hiện trong Files app "On My iPhone → ProxyApp"
    /// Ghi token.json ra 5 vị trí - ưu tiên BUNDLE container (Data/Raw) nơi game thực sự đọc
    ///   0. BUNDLE container: FreeFire.app/Data/Raw/ và FreeFire.app/Data/ (ưu tiên cao nhất)
    ///   1. DATA container Documents của game
    ///   2. App Group shared container → non-jailbreak
    ///   3. Downloads folder → Files app "Tải về"
    ///   4. Documents của ProxyApp → Files app "On My iPhone"
    static func writeGameSessionToken(targetBundleID: String? = nil) async {
        let targets = targetBundleID != nil ? [targetBundleID!] : supportedGameBundleIDs
        guard let key = LicenseStore.shared.savedKey, !key.isEmpty else { return }
        let serial = DeviceIdentity.serial()

        do {
            let session = try await PatchHubService.requestGameSessionToken(
                key: key,
                deviceSerial: serial,
                bundleID: targetBundleID ?? "com.dts.freefireth"
            )
            guard let token = session.token,
                  let signature = session.signature,
                  let timestamp = session.timestamp,
                  let tokenSeed = session.tokenSeed else {
                return
            }

            let jsonPayload: [String: Any] = [
                "token": token,
                "key": key,
                "hwid": serial,
                "timestamp": timestamp,
                "signature": signature,
                "tokenSeed": tokenSeed
            ]

            guard let jsonData = try? JSONSerialization.data(withJSONObject: jsonPayload, options: [.prettyPrinted]) else {
                return
            }

            // 0. BUNDLE container - ưu tiên cao nhất vì đây là nơi game thực sự đọc
            // streamingAssetsPath = {Bundle}/FreeFire.app/Data/Raw  (xác nhận qua debug badge)
            // Scan /var/containers/Bundle/Application/ để tìm đúng FreeFire.app
            let bundleBase = "/var/containers/Bundle/Application"
            if let bundleUUIDs = try? FileManager.default.contentsOfDirectory(atPath: bundleBase) {
                for uuid in bundleUUIDs {
                    let bundleDir = "\(bundleBase)/\(uuid)"
                    // Tìm thư mục .app bên trong
                    guard let contents = try? FileManager.default.contentsOfDirectory(atPath: bundleDir) else { continue }
                    for item in contents {
                        guard item.hasSuffix(".app") else { continue }
                        let appPath = "\(bundleDir)/\(item)"
                        // Kiểm tra đây có phải FreeFire không
                        let infoPlist = "\(appPath)/Info.plist"
                        if let plistData = FileManager.default.contents(atPath: infoPlist),
                           let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
                           let bid = plist["CFBundleIdentifier"] as? String,
                           targets.contains(bid) {
                            // Tìm thấy! Ghi vào Data/Raw (streamingAssetsPath) và Data/
                            let rawURL = URL(fileURLWithPath: "\(appPath)/Data/Raw/token.json")
                            let dataURL = URL(fileURLWithPath: "\(appPath)/Data/token.json")
                            let appRootURL = URL(fileURLWithPath: "\(appPath)/token.json")

                            // Tạo thư mục nếu cần
                            for u in [rawURL, dataURL, appRootURL] {
                                let dir = u.deletingLastPathComponent()
                                if !FileManager.default.fileExists(atPath: dir.path) {
                                    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                                }
                                try? jsonData.write(to: u, options: .atomic)
                            }
                            AppLog.shared.append("[token] ✅ Wrote token.json → BUNDLE \(bid) @ \(appPath)/Data/Raw")
                        }
                    }
                }
            }

            // 1. DATA container Documents của từng game
            for bundleID in targets {
                guard let containerPath = ContainerStore.resolveAppContainerPath(bundleID: bundleID),
                      ContainerStore.isApplicationContainerPath(containerPath) else {
                    continue
                }
                let docsURL = URL(fileURLWithPath: containerPath, isDirectory: true).appendingPathComponent("Documents", isDirectory: true)
                if !FileManager.default.fileExists(atPath: docsURL.path) {
                    try? FileManager.default.createDirectory(at: docsURL, withIntermediateDirectories: true)
                }
                let tokenFileURL = docsURL.appendingPathComponent("token.json")
                try? jsonData.write(to: tokenFileURL, options: .atomic)
                AppLog.shared.append("[token] ✅ Wrote token.json → DATA/Documents \(bundleID)")
            }

            // 2. App Group shared container - hoạt động trên NON-JAILBREAK
            if let agURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.proxyvip.shared") {
                let agTokenURL = agURL.appendingPathComponent("token.json")
                if (try? jsonData.write(to: agTokenURL, options: .atomic)) != nil {
                    AppLog.shared.append("[token] ✅ Wrote token.json → App Group (group.com.proxyvip.shared)")
                }
            }

            // 3. Downloads folder → Files app "Tải về"
            let downloadsURL = URL(fileURLWithPath: "/var/mobile/Downloads/token.json")
            if (try? jsonData.write(to: downloadsURL, options: .atomic)) != nil {
                AppLog.shared.append("[token] ✅ Wrote token.json → /var/mobile/Downloads")
            }

            // 4. Documents của ProxyApp → Files app "On My iPhone → ProxyApp"
            let proxyDocsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            try? jsonData.write(to: proxyDocsURL.appendingPathComponent("token.json"), options: .atomic)
            AppLog.shared.append("[token] ✅ Wrote token.json → ProxyApp/Documents")

        } catch {
            AppLog.shared.append("[token] ❌ Failed: \(error.localizedDescription)")
        }
    }

    static func deleteGameSessionToken(targetBundleID: String? = nil) {
        let targets = targetBundleID != nil ? [targetBundleID!] : supportedGameBundleIDs
        for bundleID in targets {
            guard let containerPath = ContainerStore.resolveAppContainerPath(bundleID: bundleID),
                  ContainerStore.isApplicationContainerPath(containerPath) else {
                continue
            }
            let tokenFileURL = URL(fileURLWithPath: containerPath, isDirectory: true)
                .appendingPathComponent("Documents", isDirectory: true)
                .appendingPathComponent("token.json")
            if FileManager.default.fileExists(atPath: tokenFileURL.path) {
                try? FileManager.default.removeItem(at: tokenFileURL)
                AppLog.shared.append("[token] Deleted token.json from \(bundleID)")
            }
        }
    }

    // MARK: - Antiban & Telemetry Sanitizer

    private static let antibanQueue = DispatchQueue(label: "com.proxyvip.antibanQueue", qos: .utility)
    private static var antibanTimer: DispatchSourceTimer?
    private static let antibanLock = NSRecursiveLock()
    private static var currentAntibanBundleID: String?

    /// Dọn dẹp Antiban & Telemetry:
    /// 1. Trong Documents của game: Xóa toàn bộ file đơn lẻ (giữ lại các folder/thư mục và file decoy nếu có).
    /// 2. Trong Library/Caches & tmp của game: Xóa sạch telemetry, crash reporter, analytics và database cache.
    /// 3. Xóa các tàn dư config, token thừa.
    @discardableResult
    static func cleanAntibanAndTelemetry(targetBundleID: String? = nil) -> (deletedFiles: Int, deletedCaches: Int) {
        var filesCount = 0
        var cachesCount = 0

        let targets = (targetBundleID != nil && !targetBundleID!.isEmpty) ? [targetBundleID!] : supportedGameBundleIDs

        for bundleID in targets {
            guard let containerPath = ContainerStore.resolveAppContainerPath(bundleID: bundleID),
                  ContainerStore.isApplicationContainerPath(containerPath) else {
                continue
            }

            let containerURL = URL(fileURLWithPath: containerPath, isDirectory: true)
            let docsURL = containerURL.appendingPathComponent("Documents", isDirectory: true)

            // 1. Quét Documents: Xoá tất cả những gì KHÔNG PHẢI thư mục (thư mục/folder giữ lại)
            if FileManager.default.fileExists(atPath: docsURL.path) {
                if let items = try? FileManager.default.contentsOfDirectory(at: docsURL, includingPropertiesForKeys: [.isDirectoryKey], options: []) {
                    for item in items {
                        let name = item.lastPathComponent
                        // Giữ lại các file decoy Antiban nếu có
                        let lower = name.lowercased()
                        // Giữ lại tất cả các file rác Antiban decoy, không dọn file rác
                        if lower != "assembly-csharp-patch.bytes" && (lower.hasPrefix("antiban_") || lower.hasPrefix("innova_cheat_") || (lower.hasSuffix(".bytes") && lower.contains("antiban"))) {
                            continue
                        }

                        var isDir: ObjCBool = false
                        if FileManager.default.fileExists(atPath: item.path, isDirectory: &isDir) {
                            if isDir.boolValue {
                                continue
                            } else {
                                do {
                                    try FileManager.default.removeItem(at: item)
                                    filesCount += 1
                                } catch {
                                    logError("Không thể xóa file: \(name)")
                                }
                            }
                        } else {
                            try? FileManager.default.removeItem(at: item)
                            filesCount += 1
                        }
                    }
                }
            }

            // 2. Xóa các mục telemetry, crash log trong Library/Caches & tmp
            let telemetryCaches = [
                // Analytics, CrashReporters & Anti-Cheat loggers
                "Library/Caches/Analytics",
                "Library/Caches/CrashReporter",
                "Library/Caches/crashes",
                "Library/Caches/bugly",
                "Library/Caches/com.crashlytics.data",
                "Library/Caches/com.google.firebase",
                "Library/Caches/appsflyer-v1",
                "Library/Caches/com.appsflyer",
                "Library/Caches/adjust-sdk",
                "Library/Caches/Snapshots",
                "Library/Caches/Firebase",
                "Library/Caches/Crashlytics",

                // Network & SQLite Cache Database (Gốc Library/Caches/)
                "Library/Caches/Cache.db",
                "Library/Caches/Cache.db-shm",
                "Library/Caches/Cache.db-wal",
                "Library/Caches/fsCachedData",

                // Network & SQLite Cache Database (Thư mục bundle game con)
                "Library/Caches/\(bundleID)/Cache.db",
                "Library/Caches/\(bundleID)/Cache.db-shm",
                "Library/Caches/\(bundleID)/Cache.db-wal",
                "Library/Caches/\(bundleID)/fsCachedData",

                // Thư mục tmp/ mirrors
                "tmp/Analytics",
                "tmp/CrashReporter",
                "tmp/crashes",
                "tmp/bugly",
                "tmp/appsflyer-v1"
            ]

            for relPath in telemetryCaches {
                let targetURL = containerURL.appendingPathComponent(relPath)
                if FileManager.default.fileExists(atPath: targetURL.path) {
                    do {
                        try FileManager.default.removeItem(at: targetURL)
                        cachesCount += 1
                    } catch {
                        logError("Không thể xóa telemetry cache: \(relPath)")
                    }
                }
            }

            // 2b. Quét động thêm trong Library/Caches để dọn sạch mọi file/folder telemetry phát sinh
            let cachesURL = containerURL.appendingPathComponent("Library/Caches", isDirectory: true)
            if let cacheItems = try? FileManager.default.contentsOfDirectory(at: cachesURL, includingPropertiesForKeys: nil, options: []) {
                let keywords = ["analytics", "crash", "bugly", "firebase", "appsflyer", "adjust", "cache.db", "fscacheddata"]
                for item in cacheItems {
                    let lowerName = item.lastPathComponent.lowercased()
                    if keywords.contains(where: { lowerName.contains($0) }) {
                        if (try? FileManager.default.removeItem(at: item)) != nil {
                            cachesCount += 1
                        }
                    }
                }
            }

            // 2c. Dọn dẹp triệt để mọi tàn dư nếu từng tồn tại trong Library/Caches và tmp (chỉ giữ trong Documents)
            let tmpURL = containerURL.appendingPathComponent("tmp", isDirectory: true)
            for cleanDir in [cachesURL, tmpURL] {
                let filesToPurge = [
                    "Assembly-CSharp-patch.bytes",
                    "menu_config.json",
                    "localConfig.json",
                    "token.json",
                    ".innova_token.dat"
                ]
                for fn in filesToPurge {
                    let fURL = cleanDir.appendingPathComponent(fn)
                    if FileManager.default.fileExists(atPath: fURL.path) {
                        if (try? FileManager.default.removeItem(at: fURL)) != nil {
                            cachesCount += 1
                        }
                    }
                }
            }
        }

        // 3. Xóa các file lộ ra ngoài Documents của chính ProxyApp
        cleanupExposedDocumentsFiles()

        AppLog.shared.append("[ANTIBAN] 🛡️ Đã dọn dẹp Antiban & Telemetry (xóa \(filesCount) file, \(cachesCount) cache)")
        return (filesCount, cachesCount)
    }

    // MARK: - Continuous Antiban Loop (Quét dọn liên tục 10s/lần khi tắt patch, dừng khi bật patch)

    /// Bắt đầu cơ chế Antiban quét dọn liên tục 10 giây/lần khi tắt patch
    static func startContinuousAntibanLoop(targetBundleID: String? = nil) {
        antibanLock.lock()
        defer { antibanLock.unlock() }

        currentAntibanBundleID = targetBundleID

        // Hủy timer cũ nếu đang chạy
        antibanTimer?.cancel()
        antibanTimer = nil

        let timer = DispatchSource.makeTimerSource(queue: antibanQueue)
        timer.schedule(deadline: .now() + 10.0, repeating: 10.0)
        timer.setEventHandler {
            let res = cleanAntibanAndTelemetry(targetBundleID: currentAntibanBundleID)
            if res.deletedFiles > 0 || res.deletedCaches > 0 {
                AppLog.shared.append("[ANTIBAN LOOP] 🛡️ Quét dọn ngầm định kỳ 10s (xóa \(res.deletedFiles) file, \(res.deletedCaches) cache)")
            }
        }
        antibanTimer = timer
        timer.resume()
        AppLog.shared.append("[ANTIBAN] 🔄 Đã bật cơ chế Antiban liên tục (10s/lần)")
    }

    /// Dừng cơ chế Antiban quét dọn liên tục khi bật patch lại
    static func stopContinuousAntibanLoop() {
        antibanLock.lock()
        defer { antibanLock.unlock() }

        if antibanTimer != nil {
            antibanTimer?.cancel()
            antibanTimer = nil
            AppLog.shared.append("[ANTIBAN] ⏹️ Đã dừng cơ chế Antiban liên tục")
        }
    }

    /// Xóa sạch mọi file patch / token từng lưu vào Documents của app để không hiển thị trong Files app
    static func cleanupExposedDocumentsFiles() {
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let exposedFiles = [
            "Assembly-CSharp-patch.bytes",
            "menu_config.json",
            "localConfig.json",
            "token.json",
            ".innova_token.dat",
            ".innova_license.key"
        ]
        for name in exposedFiles {
            let fileURL = docs.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: fileURL.path) {
                try? FileManager.default.removeItem(at: fileURL)
            }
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

        if let meta {
            if meta.originalExisted, fileManager.fileExists(atPath: backupURL.path) {
                try atomicRestoreCopy(from: backupURL, to: targetURL, fileManager: fileManager)
                clearSiblingRuleStates()
                try? fileManager.removeItem(at: dir)
                AppLog.shared.append("[PATCH] ♻️ Đã khôi phục nguyên bản file gốc trước khi patch: \(relativePath)")
                return
            }

            if !meta.originalExisted {
                if fileManager.fileExists(atPath: targetURL.path) {
                    try fileManager.removeItem(at: targetURL)
                }
                clearSiblingRuleStates()
                try? fileManager.removeItem(at: dir)
                AppLog.shared.append("[PATCH] 🗑️ Đã xóa file patch (trước khi patch không có file gốc): \(relativePath)")
                return
            }
        }

        // Fallback khi không có backup local (vd patch được bật từ phiên bản app trước đó)
        if let bundledOriginal = rule.originalData {
            let parentDir = targetURL.deletingLastPathComponent()
            if !fileManager.fileExists(atPath: parentDir.path) {
                try fileManager.createDirectory(at: parentDir, withIntermediateDirectories: true)
            }
            try bundledOriginal.write(to: targetURL, options: .atomic)
            try? fileManager.removeItem(at: dir)
            AppLog.shared.append("[PATCH] ♻️ Đã khôi phục file gốc đóng gói trong .3105: \(relativePath)")
            return
        }

        if relativePath.hasSuffix(".bytes"), let neutral = neutralPatchData ?? DevicePatchService.neutralPatchFallbackData {
            let parentDir = targetURL.deletingLastPathComponent()
            if !fileManager.fileExists(atPath: parentDir.path) {
                try fileManager.createDirectory(at: parentDir, withIntermediateDirectories: true)
            }
            try neutral.write(to: targetURL, options: .atomic)
            try? fileManager.removeItem(at: dir)
            AppLog.shared.append("[PATCH] ♻️ Đã đưa file .bytes về trạng thái trung tính (không có backup): \(relativePath)")
            return
        }

        if fileManager.fileExists(atPath: targetURL.path) {
            try fileManager.removeItem(at: targetURL)
        }
        try? fileManager.removeItem(at: dir)
        AppLog.shared.append("[PATCH] ⚠️ Không có backup file gốc, đã xóa file patch để game tải lại bản sạch: \(relativePath)")
    }
}
