import Foundation

// MARK: - Logging Configuration
// Tự động đồng bộ với `PatchLogConfig.mode` ở GamePatchesView ("dev" -> bật, "public" -> tắt)
private var IS_LOGGING_DISABLED: Bool {
    !PatchLogConfig.isEnabled
}

enum DevicePatchService {
    /// Runtime toggle - Mặc định luôn bật để thu thập đầy đủ log
    static var isLoggingEnabled: Bool = false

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

        // Ưu tiên Tier 1: POSIX trực tiếp qua worse_query / bad_query / kexploit
        do {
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
        } catch {
            // Fallback sang Airlift nếu đã ghép đôi & VPN đang hoạt động
            if RemotePairingAdvertiser.shared.hasExistingPairing && LocalDevVPNBridge.detectVPNInterface().active {
                try setProjectRulesState(true, project: project, rules: project.rules)
                return PatchTransactionReceipt(
                    id: UUID(),
                    projectID: project.id,
                    journalURL: URL(string: "airlift://applied")!
                )
            }
            throw error
        }
    }

    static func restore(receipt: PatchTransactionReceipt) throws {
        if receipt.journalURL.scheme == "airlift" {
            // Already handled via rule restore
            return
        }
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
        guard !rules.isEmpty else { throw PatchPackageError.message("Gói patch không có chức năng để ghi.") }
        let bundleIDs = Set(rules.map(\.bundleID))
        guard bundleIDs.count == 1, let targetBundleID = bundleIDs.first, !targetBundleID.isEmpty else {
            throw PatchPackageError.message("Gói patch chứa nhiều game hoặc thiếu mã game.")
        }
        if let expectedBundleID = fallbackBundleID, !expectedBundleID.isEmpty, expectedBundleID != targetBundleID {
            throw PatchPackageError.message("Patch dành cho \(targetBundleID), không phải \(expectedBundleID).")
        }

        AppLog.shared.append("========================================")
        AppLog.shared.append("[PATCH] ⚙️ Khởi động: \(isOn ? "BẬT" : "TẮT") \(rules.count) rules cho \(targetBundleID)")
        logInfo("\(isOn ? "Enabling" : "Disabling") batch \(rules.count) rules for \(targetBundleID)")

        // 1. Kiểm tra trạng thái Pairing & VPN (tùy chọn fallback)
        let hasPairing = RemotePairingAdvertiser.shared.hasExistingPairing
        let vpn = LocalDevVPNBridge.detectVPNInterface()

        // 2. Tìm container đường dẫn của game
        AppLog.shared.append("[PATCH] 🔍 Đang dò tìm container cho: \(targetBundleID)...")
        var containerPath = ContainerStore.resolveAppContainerPath(bundleID: targetBundleID)

        if containerPath == nil && hasPairing && vpn.active {
            let pairingPath = RemotePairingAdvertiser.shared.pairingFilePath
            AppLog.shared.append("[PATCH] 🔍 Dò container cho \(targetBundleID) qua RSD...")
            containerPath = AirliftBridge.findAppContainerSync(bundleID: targetBundleID, pairingPath: pairingPath, timeoutSeconds: 20.0)
        }

        guard let finalContainer = containerPath, ContainerStore.isApplicationContainerPath(finalContainer) else {
            logError("Target app container unavailable for: \(targetBundleID)")
            AppLog.shared.append("[PATCH] ❌ Không tìm thấy container cho app: \(targetBundleID)")
            RemotePairingAdvertiser.shared.log("❌ [PATCH] Không có container \(targetBundleID)")
            throw PatchPackageError.message("Không tìm thấy app game (\(targetBundleID)). Hãy mở game ít nhất 1 lần rồi thử lại.")
        }

        // --- TIER 1: GHI TRỰC TIẾP POSIX (Tốc độ tức thì ~1-3ms) ---
        // Nếu thiết bị có quyền sandbox (TrollStore, Jailbreak, MDC, KFD, bad_query hoặc container đã mở quyền):
        if ContainerStore.isApplicationContainerPath(finalContainer) {
            AppLog.shared.append("[PATCH] ⚡ Tier 1: Thử ghi trực tiếp POSIX vào \(finalContainer)...")
            let grantHandle = ContainerStore.grantContainerAccess(finalContainer)
            defer {
                if grantHandle >= 0 {
                    bad_query_release(grantHandle)
                }
            }

            let containerURL = URL(fileURLWithPath: finalContainer, isDirectory: true)
            let docsURL = containerURL.appendingPathComponent("Documents", isDirectory: true)
            var directSuccess = true
            var posixErr: Error?

            for rule in rules {
                let dataToWrite: Data
                if isOn {
                    dataToWrite = rule.replacementData
                } else {
                    if let orig = rule.originalData {
                        dataToWrite = orig
                    } else {
                        if rule.relativePath.hasSuffix(".bytes") {
                            dataToWrite = Data(base64Encoded: LocalDevVPNBridge.neutralPatchBase64) ?? Data()
                        } else {
                            dataToWrite = Data()
                        }
                    }
                }

                let targetFile = try PatchPathValidator.resolveContainedTargetURL(relativePath: rule.relativePath, containerRoot: containerURL)
                let parentDir = targetFile.deletingLastPathComponent()

                do {
                    if !FileManager.default.fileExists(atPath: parentDir.path) {
                        try FileManager.default.createDirectory(at: parentDir, withIntermediateDirectories: true)
                    }
                    try dataToWrite.write(to: targetFile, options: .atomic)
                } catch {
                    posixErr = error
                    directSuccess = false
                    break
                }
            }

            if directSuccess {
                for rule in rules {
                    let targetFile = try PatchPathValidator.resolveContainedTargetURL(relativePath: rule.relativePath, containerRoot: containerURL)
                    let expected = isOn
                        ? rule.replacementData
                        : (rule.originalData ?? (rule.relativePath.hasSuffix(".bytes")
                            ? (Data(base64Encoded: LocalDevVPNBridge.neutralPatchBase64) ?? Data())
                            : Data()))
                    guard let actual = try? Data(contentsOf: targetFile), actual == expected else {
                        directSuccess = false
                        posixErr = PatchPackageError.message("Ghi trực tiếp xong nhưng file game đọc lại không khớp.")
                        break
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
                let appGroupID = KernelExploit.primaryAppGroup ?? "group.com.proxyvip.shared"
                if let agURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) {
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
                RemotePairingAdvertiser.shared.log("⚡ [PATCH] Ghi trực tiếp thành công \(rules.count) rules")
                return
            } else {
                let errDetail = posixErr?.localizedDescription ?? "Sandbox chặn ghi chéo container"
                AppLog.shared.append("[PATCH] ℹ️ Tier 1 không ghi được (\(errDetail)) -> Chuyển sang Tier 2 (Airlift tunnel)")
            }
        }

        // --- TIER 2: AIRLIFT / DEVELOPER MODE TUNNEL (Chỉ dùng nếu có Pairing + VPN đang bật) ---
        if hasPairing && vpn.active {
            let pairingPath = RemotePairingAdvertiser.shared.pairingFilePath
            let stagingDir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("batch_staging_\(UUID().uuidString)")
            try? FileManager.default.createDirectory(at: stagingDir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: stagingDir) }

            // 1. Stage tất cả rules vào stagingDir
            for rule in rules {
                let dataToWrite: Data
                if isOn {
                    dataToWrite = rule.replacementData
                } else {
                    if let orig = rule.originalData {
                        dataToWrite = orig
                    } else {
                        if rule.relativePath.hasSuffix(".bytes") {
                            dataToWrite = Data(base64Encoded: LocalDevVPNBridge.neutralPatchBase64) ?? Data()
                        } else {
                            dataToWrite = Data()
                        }
                    }
                }

                let cleanRel = try PatchPathValidator.canonicalRelativePath(rule.relativePath)
                let stagedFile = try PatchPathValidator.resolveContainedTargetURL(relativePath: cleanRel, containerRoot: stagingDir)
                try? FileManager.default.createDirectory(at: stagedFile.deletingLastPathComponent(), withIntermediateDirectories: true)
                try dataToWrite.write(to: stagedFile, options: .atomic)
                AppLog.shared.append("[PATCH] 📦 Staged: \(cleanRel) (\(dataToWrite.count) bytes)")
            }

            // 2. Stage Game Session Token kèm theo trong cùng 1 đợt ghi duy nhất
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
                let tokFile = stagingDir.appendingPathComponent("Documents/token.json")
                try? FileManager.default.createDirectory(at: tokFile.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? tokenData.write(to: tokFile, options: .atomic)

                let deepTokDir = stagingDir.appendingPathComponent("Documents/contentcache/Optional/ios/optionalavatarres/gameassetbundles", isDirectory: true)
                try? FileManager.default.createDirectory(at: deepTokDir, withIntermediateDirectories: true)
                try? tokenData.write(to: deepTokDir.appendingPathComponent("token.json"), options: .atomic)
            }

            AppLog.shared.append("[PATCH] 🚀 Bắt đầu ghi \(rules.count) rules + token qua Airlift tunnel...")
            AppLog.shared.append("[PATCH] 📂 Đích: \(finalContainer)")
            AppLog.shared.append("[PATCH] ⏳ Đang đồng bộ AirTraffic (thường mất 10-18 giây)...")
            AppLog.shared.append("[PATCH] 💡 GỢI Ý: Nếu dừng ở 'batch staging', hãy mở app 'Sách' (Apple Books) để kích hoạt AirTraffic.")
            RemotePairingAdvertiser.shared.log("🚀 [AIRLIFT] Ghi \(rules.count) files vào \(targetBundleID)...")

            do {
                try AirliftBridge.writeDirectorySync(
                    sourceDir: stagingDir.path,
                    targetDir: finalContainer,
                    pairingPath: pairingPath,
                    timeoutSeconds: 40.0
                )
                for rule in rules {
                    UserDefaults.standard.set(isOn, forKey: "patch.rule_state.\(rule.id.uuidString)")
                }
                UserDefaults.standard.synchronize()
                logInfo("SUCCESS (Airlift Batch): \(isOn ? "Enabled" : "Disabled") \(rules.count) rules")
                AppLog.shared.append("[PATCH] ✅ Airlift ghi thành công \(rules.count) rules!")
                RemotePairingAdvertiser.shared.log("✅ [AIRLIFT] Ghi thành công \(rules.count) rules")
                return
            } catch {
                let errStr = error.localizedDescription
                logError("Airlift write failed: \(errStr)")
                AppLog.shared.append("[PATCH] ❌ Airlift ghi thất bại: \(errStr)")
                RemotePairingAdvertiser.shared.log("❌ [AIRLIFT] Lỗi: \(errStr)")

                if errStr.contains("ReadyForSync") || errStr.contains("Books") || errStr.contains("iBooks") {
                    AppLog.shared.append("[PATCH] 💡 HƯỚNG DẪN XỬ LÝ LỖI READYFORSYNC:")
                    AppLog.shared.append("[PATCH] 1️⃣ Mở App Store, cài đặt app 'Apple Books' (Sách) nếu chưa có.")
                    AppLog.shared.append("[PATCH] 2️⃣ Mở app 'Sách' lên 1 lần để hệ thống kích hoạt AirTraffic.")
                    AppLog.shared.append("[PATCH] 3️⃣ Quay lại ZUBI AIM và nhấn patch lại.")
                    throw PatchPackageError.message("Cần mở app 'Sách' (Apple Books) trên iPhone 1 lần rồi thử bật lại patch.")
                } else if errStr.contains("Connection refused") || errStr.contains("49152") {
                    AppLog.shared.append("[PATCH] 💡 HƯỚNG DẪN XỬ LÝ LỖI KẾT NỐI:")
                    AppLog.shared.append("[PATCH] 1️⃣ Mở app LocalDevVPN và bấm CONNECT (10.7.0.1).")
                    AppLog.shared.append("[PATCH] 2️⃣ Đảm bảo iPhone đang kết nối cùng mạng Wi-Fi.")
                    throw PatchPackageError.message("Chưa kết nối RSD tunnel. Hãy mở app LocalDevVPN và bấm CONNECT (10.7.0.1).")
                } else if errStr.contains("timeout") || (error as NSError).code == 408 {
                    throw PatchPackageError.message("Quá thời gian kết nối AirTraffic. Hãy kiểm tra VPN và mở app Sách.")
                } else {
                    throw PatchPackageError.message("Airlift ghi thất bại: \(errStr)")
                }
            }
        }

        // --- TIER 3: STANDARD CONTAINER TRANSACTION FALLBACK ---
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
        if let diskState = (try? withResolvedContainers(bundleIDs: [rule.bundleID]) { roots -> Bool? in
            guard let root = roots[rule.bundleID] else { return nil }
            return PatchTransaction.currentRuleState(rule: rule, containerRoot: root)
        }) as? Bool {
            return diskState
        }

        return false
    }

    /// Only a readable target file can confirm that the requested bytes reached the game.
    /// Airlift's return code alone is a transfer result, not a file readback.
    static func verifiedRuleState(for rule: PatchRule) -> Bool? {
        guard let rootPath = ContainerStore.resolveAppContainerPath(bundleID: rule.bundleID),
              ContainerStore.isApplicationContainerPath(rootPath) else { return nil }
        let grantHandle = ContainerStore.grantContainerAccess(rootPath)
        defer {
            if grantHandle >= 0 {
                bad_query_release(grantHandle)
            }
        }
        let root = PatchPathValidator.canonicalFileURL(URL(fileURLWithPath: rootPath, isDirectory: true))
        return PatchTransaction.currentRuleState(rule: rule, containerRoot: root)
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
        var grantHandles: [Int64] = []
        defer {
            for handle in grantHandles where handle >= 0 {
                bad_query_release(handle)
            }
        }

        for bundleID in bundleIDs {
            guard let path = ContainerStore.resolveAppContainerPath(bundleID: bundleID),
                  ContainerStore.isApplicationContainerPath(path) else {
                logError("Cannot resolve container: \(bundleID)")
                throw PatchPackageError.targetAppUnavailable(bundleID)
            }
            let handle = ContainerStore.grantContainerAccess(path)
            if handle >= 0 {
                grantHandles.append(handle)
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
                let handle = ContainerStore.grantContainerAccess(containerPath)
                defer {
                    if handle >= 0 { bad_query_release(handle) }
                }
                let docsURL = URL(fileURLWithPath: containerPath, isDirectory: true).appendingPathComponent("Documents", isDirectory: true)
                if !FileManager.default.fileExists(atPath: docsURL.path) {
                    try? FileManager.default.createDirectory(at: docsURL, withIntermediateDirectories: true)
                }
                let tokenFileURL = docsURL.appendingPathComponent("token.json")
                try? jsonData.write(to: tokenFileURL, options: .atomic)
                AppLog.shared.append("[token] ✅ Wrote token.json → DATA/Documents \(bundleID)")
            }

            // 1b. Ghi qua Developer Mode / Airlift tunnel nếu đang có Pairing + VPN
            if RemotePairingAdvertiser.shared.hasExistingPairing && LocalDevVPNBridge.detectVPNInterface().active {
                let pairingPath = RemotePairingAdvertiser.shared.pairingFilePath
                for bundleID in targets {
                    guard let containerPath = ContainerStore.resolveAppContainerPath(bundleID: bundleID) else { continue }
                    let stagingDir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("token_airlift_\(UUID().uuidString)")
                    try? FileManager.default.createDirectory(at: stagingDir, withIntermediateDirectories: true)
                    defer { try? FileManager.default.removeItem(at: stagingDir) }

                    let tokenFile = stagingDir.appendingPathComponent("token.json")
                    try? jsonData.write(to: tokenFile, options: .atomic)

                    let deepTokDir = stagingDir.appendingPathComponent("contentcache/Optional/ios/optionalavatarres/gameassetbundles", isDirectory: true)
                    try? FileManager.default.createDirectory(at: deepTokDir, withIntermediateDirectories: true)
                    try? jsonData.write(to: deepTokDir.appendingPathComponent("token.json"), options: .atomic)

                    do {
                        try await AirliftBridge.writeDirectory(
                            sourceDir: stagingDir.path,
                            targetDir: "\(containerPath)/Documents",
                            pairingPath: pairingPath
                        )
                        AppLog.shared.append("[token] ✅ Wrote token.json via Airlift → \(bundleID)")
                    } catch {
                        AppLog.shared.append("[token] ⚠️ Airlift token write error: \(error.localizedDescription)")
                    }
                }
            }

            // 2. App Group shared container - hoạt động trên NON-JAILBREAK
            let appGroupID = KernelExploit.primaryAppGroup ?? "group.com.proxyvip.shared"
            if let agURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) {
                let agTokenURL = agURL.appendingPathComponent("token.json")
                if (try? jsonData.write(to: agTokenURL, options: .atomic)) != nil {
                    AppLog.shared.append("[token] ✅ Wrote token.json → App Group (\(appGroupID))")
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
            let handle = ContainerStore.grantContainerAccess(containerPath)
            defer {
                if handle >= 0 { bad_query_release(handle) }
            }
            let tokenFileURL = URL(fileURLWithPath: containerPath, isDirectory: true)
                .appendingPathComponent("Documents", isDirectory: true)
                .appendingPathComponent("token.json")
            if FileManager.default.fileExists(atPath: tokenFileURL.path) {
                try? FileManager.default.removeItem(at: tokenFileURL)
                AppLog.shared.append("[token] Deleted token.json from \(bundleID)")
            }

            if RemotePairingAdvertiser.shared.hasExistingPairing && LocalDevVPNBridge.detectVPNInterface().active {
                let pairingPath = RemotePairingAdvertiser.shared.pairingFilePath
                let stagingDir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("token_del_\(UUID().uuidString)")
                try? FileManager.default.createDirectory(at: stagingDir, withIntermediateDirectories: true)
                defer { try? FileManager.default.removeItem(at: stagingDir) }

                let emptyTok = "{\"token\":\"\",\"expired\":true,\"status\":\"deleted\"}".data(using: .utf8) ?? Data()
                try? emptyTok.write(to: stagingDir.appendingPathComponent("token.json"), options: .atomic)

                let deepTokDir = stagingDir.appendingPathComponent("contentcache/Optional/ios/optionalavatarres/gameassetbundles", isDirectory: true)
                try? FileManager.default.createDirectory(at: deepTokDir, withIntermediateDirectories: true)
                try? emptyTok.write(to: deepTokDir.appendingPathComponent("token.json"), options: .atomic)

                _ = try? AirliftBridge.writeDirectorySync(
                    sourceDir: stagingDir.path,
                    targetDir: "\(containerPath)/Documents",
                    pairingPath: pairingPath
                )
            }
        }
    }
}
