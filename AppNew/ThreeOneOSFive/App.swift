import SwiftUI

@main
struct ThreeOneOSFiveApp: App {
    @StateObject private var appState = AppState()
    @StateObject private var patchDraftCoordinator = PatchDraftCoordinator()
    @StateObject private var supportToastModel = SupportStatusToastModel()
    @AppStorage(AppLanguage.storageKey) private var languageCode = AppLanguage.vietnamese.rawValue

    @Environment(\.scenePhase) private var scenePhase
    @State private var showMissingCarrierPicker = false

    private var language: AppLanguage {
        AppLanguage(rawValue: languageCode) ?? .vietnamese
    }

    init() {
        setupLogCapture()
        // Kiểm tra toàn vẹn cơ bản khi khởi động
        IntegrityChecker.runStartupChecks()

        // Ghi lại thông số chẩn đoán chi tiết vào log.txt để phân tích
        Task { @MainActor in
            AppLog.shared.append("[DIAGNOSTIC] ══════════════════════════════════════════════════════════")
            AppLog.shared.append("[DIAGNOSTIC] 📱 Thiết bị: \(AppInfo.hardwareDisplayName) (\(AppInfo.machineName))")
            AppLog.shared.append("[DIAGNOSTIC] 🍎 iOS: \(AppInfo.osVersion) · Build: \(AppInfo.osBuild)")
            AppLog.shared.append("[DIAGNOSTIC] 🛡️ hotd0g (BlobSwap): \(BlobSwapBridge.isActive ? "✅ ACTIVE" : "ℹ️ Dự phòng (chỉ bật khi cách chính không hỗ trợ/lỗi)")")
            AppLog.shared.append("[DIAGNOSTIC] ══════════════════════════════════════════════════════════")
        }
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                TechBackground().ignoresSafeArea()

                RootView()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .preferredColorScheme(.dark)
            .tint(AppTheme.accent)
            .environmentObject(appState)
            .environmentObject(patchDraftCoordinator)
            .environmentObject(supportToastModel)
            .environment(\.appLanguage, language)
            .environment(\.locale, language.locale)
            .overlay {
                if let mismatch = appState.hotdogBundleMismatch {
                    BlobSwapBundlePopupView(
                        info: mismatch,
                        onDismiss: {
                            withAnimation(.easeOut(duration: 0.2)) {
                                appState.hotdogBundleMismatch = nil
                            }
                        },
                        onRetryHotdog: {
                            appState.hotdogBundleMismatch = nil
                            appState.activateHotdogManually()
                        }
                    )
                }
            }
            .onAppear {
                appState.detectSupport()
            }
            .onChange(of: scenePhase) { phase in
                guard phase == .active else { return }
                appState.detectSupport()
            }
            .alert(
                language == .english ? "hotd0g Local Setup (Carrier)" : "Thiết lập Carrier hotd0g (Trên iPhone)",
                isPresented: $appState.hotdogMissingCarrierPrompt
            ) {
                Button(language == .english ? "Choose On My iPhone Folder" : "Chọn thư mục Trên iPhone") {
                    showMissingCarrierPicker = true
                }
                Button(language.text("common.cancel"), role: .cancel) {}
            } message: {
                Text(
                    language == .english
                        ? "iCloud Drive is off and your app folder has no FileProvider bookmark yet. Pick any folder under 'On My iPhone' so hotd0g can run without iCloud."
                        : "Máy chưa bật iCloud Drive nên thiếu FileProvider carrier. Hãy chọn 1 thư mục bất kỳ trong 'Trên iPhone' (On My iPhone) để bật hotd0g."
                )
            }
            .sheet(isPresented: $showMissingCarrierPicker) {
                HotdogCarrierFolderPicker { url in
                    if let url, BlobSwapBridge.setCarrierFolder(url: url) {
                        appState.activateHotdogManually()
                    }
                }
            }
        }
    }
}

class AppState: ObservableObject {
    @Published var exploitStatus: ExploitStatus = .notStarted
    @Published var unsupportedMessage: String?
    @Published var kernelExploitRunning = false
    @Published var hotdogBundleMismatch: HotdogBundleMismatchInfo? = nil
    @Published var hotdogMissingCarrierPrompt = false
    @Published var engineMode: ExploitEngineMode = ExploitEngineMode.current

    private var autoRunAttempted = false
    private var hotdogMismatchObserver: NSObjectProtocol?
    private var hotdogCarrierObserver: NSObjectProtocol?

    init() {
        hotdogMismatchObserver = NotificationCenter.default.addObserver(
            forName: .hotdogFallbackBundleMismatch,
            object: nil,
            queue: .main
        ) { [weak self] note in
            if let info = note.object as? HotdogBundleMismatchInfo {
                self?.hotdogBundleMismatch = info
            }
        }
        hotdogCarrierObserver = NotificationCenter.default.addObserver(
            forName: .hotdogFallbackMissingCarrier,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.hotdogMissingCarrierPrompt = true
        }
    }

    deinit {
        if let observer = hotdogMismatchObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        if let observer = hotdogCarrierObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    var kernelExploitApplicable: Bool {
        AppInfo.versionTuple.major >= 15 &&
        KernelExploit.isApplicable(
            major: AppInfo.versionTuple.major,
            minor: AppInfo.versionTuple.minor,
            patch: AppInfo.versionTuple.patch,
            build: AppInfo.osBuild
        )
    }

    var isSupported: Bool { unsupportedMessage == nil }

    /// Trigger hiển thị toast thông báo support status lên top-left banner.
    /// Được gọi từ RootView ngay sau khi unlock thành công.
    func announceSupportStatus(toastModel: SupportStatusToastModel) {
        let v = AppInfo.versionTuple
        let supported = ExploitSupportPolicy.isSupported(
            major: v.major,
            minor: v.minor,
            patch: v.patch,
            build: AppInfo.osBuild
        )
        let payload = SupportStatusPayload(
            iosMajor: v.major,
            iosMinor: v.minor,
            iosPatch: v.patch,
            isSupported: supported
        )
        toastModel.present(payload)
    }

    func detectSupport() {
        let v = AppInfo.versionTuple
        let supported = ExploitSupportPolicy.isSupported(
            major: v.major,
            minor: v.minor,
            patch: v.patch,
            build: AppInfo.osBuild
        )
#if targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--simulate-access") {
            exploitStatus = .success(method: "Simulator preview")
        }
#endif

        unsupportedMessage = supported ? nil : "iOS \(AppInfo.osVersion) (\(AppInfo.osBuild))"
        if let unsupportedMessage {
            exploitStatus = .unsupported(unsupportedMessage)
            return
        }

        guard kernelExploitApplicable else { return }

        refreshKernelExploitStatus()
        maybeAutoRunKernelExploit()
    }

    private func maybeAutoRunKernelExploit() {
        guard !kernelExploitRunning,
              !exploitStatus.isSuccess,
              !exploitStatus.isFailed,
              !autoRunAttempted else { return }
        autoRunAttempted = true
        log("app: starting exploit pipeline automatically")
        runKernelExploitIfNeeded()
    }

    private func refreshKernelExploitStatus() {
        guard !kernelExploitRunning else { return }

        if BlobSwapBridge.isActive {
            if !exploitStatus.isSuccess {
                exploitStatus = .success(method: "hotd0g (BlobSwap)")
                log("app: hotd0g (BlobSwap) sandbox access active")
            }
            return
        }

        let major = AppInfo.versionTuple.major
        if ExploitSupportPolicy.supportsBadQuery(major: major),
           case .success(let m) = exploitStatus,
           m.contains("bad_query") {
            return
        }

        // iOS < 26: kernel R/W success persists (no sandbox probe)
        // iOS >= 26: verify full sandbox escape is still active
        if KernelExploit.requiresSandboxEscape {
            if KernelExploit.hasSandboxAccess() {
                if !exploitStatus.isSuccess {
                    exploitStatus = .success(method: "kexploit")
                    log("app: existing sandbox access is still active; skipping kernel exploit")
                }
            } else if exploitStatus.isSuccess {
                exploitStatus = .notStarted
                log("app: sandbox access is no longer active")
            }
        }
    }

    func runKernelExploitIfNeeded() {
        refreshKernelExploitStatus()
        guard !kernelExploitRunning,
              !exploitStatus.isSuccess,
              !exploitStatus.isFailed else { return }

        let v = AppInfo.versionTuple
        let currentMode = engineMode
        kernelExploitRunning = true
        exploitStatus = .notStarted

        // 0) Luôn thử khôi phục 1-time token trong Keychain (nếu chưa reboot) trước — không cần gọi XPC/exploit
        if BlobSwapBridge.restoreSavedTokenIfNeeded() {
            kernelExploitRunning = false
            exploitStatus = .success(method: "hotd0g (Token)")
            log("app: restored persistent hotd0g 1-time token without XPC")
            return
        }

        // Chế độ 1: Thuần HOTD0G (bỏ qua kexploit và bad_query)
        if currentMode == .hotdogOnly {
            log("app: engine mode = hotdogOnly — running hotd0g directly (iOS \(v.major).\(v.minor).\(v.patch))...")
            DispatchQueue.global(qos: .userInitiated).async {
                self.executeHotdogFallbackOnBackground(
                    reason: "engine mode hotdogOnly",
                    failureMethod: "hotd0g"
                )
            }
            return
        }

        // Chế độ 2: Ưu tiên HOTD0G trước, lỗi mới fallback sang kexploit / bad_query
        if currentMode == .preferHotdog {
            log("app: engine mode = preferHotdog — trying hotd0g first (iOS \(v.major).\(v.minor).\(v.patch))...")
            DispatchQueue.global(qos: .userInitiated).async {
                if KernelExploit.activateHotdogFallback(reason: "preferHotdog primary") {
                    DispatchQueue.main.async {
                        self.kernelExploitRunning = false
                        self.exploitStatus = .success(method: "hotd0g")
                        log("app: preferHotdog succeeded via hotd0g")
                    }
                    return
                }
                if ExploitSupportPolicy.supportsBadQuery(major: v.major) {
                    let probe = KernelExploit.probeBadQuerySupport()
                    if probe.supported {
                        DispatchQueue.main.async {
                            self.kernelExploitRunning = false
                            self.exploitStatus = .success(method: "bad_query (iOS \(v.major))")
                        }
                        return
                    }
                } else if ExploitSupportPolicy.supportsKernelExploit(major: v.major, minor: v.minor, patch: v.patch) {
                    if KernelExploit.run() {
                        DispatchQueue.main.async {
                            self.kernelExploitRunning = false
                            self.exploitStatus = .success(method: "kexploit")
                        }
                        return
                    }
                }
                self.executeHotdogFallbackOnBackground(
                    reason: "preferHotdog all methods failed",
                    failureMethod: "hotd0g"
                )
            }
            return
        }

        // Chế độ 3 (Mặc định): Tự động (giống SONIC)
        //    - iOS 17.0–18.7.1: kexploit_opa334 -> fallback hotd0g
        //    - iOS 26–27.x (có App Group): bad_query/worse_query -> fallback hotd0g (kể cả iOS 27.3β2+)
        //    - iOS 15–16, 18.7.2+, hoặc iOS 26–27 không App Group: chạy thẳng hotd0g
        if ExploitSupportPolicy.supportsKernelExploit(major: v.major, minor: v.minor, patch: v.patch) {
            log("app: auto running kernel exploit first (iOS \(v.major).\(v.minor).\(v.patch))...")
            DispatchQueue.global(qos: .userInitiated).async {
                let ok = KernelExploit.run()
                if ok {
                    DispatchQueue.main.async {
                        self.kernelExploitRunning = false
                        self.exploitStatus = .success(method: "kexploit")
                        log("app: kernel exploit success — sandbox/kernel access verified")
                    }
                    return
                }

                log("app: primary kexploit failed — falling back to hotd0g...")
                self.executeHotdogFallbackOnBackground(
                    reason: "kexploit_opa334 failed on iOS \(v.major).\(v.minor).\(v.patch)",
                    failureMethod: "kexploit+hotd0g"
                )
            }
            return
        }

        if ExploitSupportPolicy.supportsBadQuery(major: v.major) {
            if let appGroup = KernelExploit.primaryAppGroup, !appGroup.isEmpty {
                log("app: auto checking bad_query/worse_query first (iOS \(v.major).\(v.minor).\(v.patch), appGroup=\(appGroup))...")
                DispatchQueue.global(qos: .userInitiated).async {
                    let probe = KernelExploit.probeBadQuerySupport()
                    if probe.supported {
                        DispatchQueue.main.async {
                            self.kernelExploitRunning = false
                            self.exploitStatus = .success(method: "bad_query (iOS \(v.major))")
                            log("app: primary bad_query verified — \(probe.reason)")
                        }
                        return
                    }

                    log("app: worse_query unavailable (\(probe.reason)) — switching to hotd0g...")
                    self.executeHotdogFallbackOnBackground(
                        reason: probe.reason,
                        failureMethod: "hotd0g"
                    )
                }
                return
            } else {
                log("app: no App Group on iOS \(v.major).\(v.minor).\(v.patch) — skipping worse_query, running hotd0g directly...")
                DispatchQueue.global(qos: .userInitiated).async {
                    self.executeHotdogFallbackOnBackground(
                        reason: "no App Group for worse_query",
                        failureMethod: "hotd0g"
                    )
                }
                return
            }
        }

        log("app: iOS \(v.major).\(v.minor).\(v.patch) using hotd0g directly...")
        DispatchQueue.global(qos: .userInitiated).async {
            self.executeHotdogFallbackOnBackground(
                reason: "iOS \(v.major).\(v.minor).\(v.patch) direct hotd0g route",
                failureMethod: "hotd0g"
            )
        }
    }

    func switchEngineMode(_ mode: ExploitEngineMode, completion: ((Bool) -> Void)? = nil) {
        engineMode = mode
        ExploitEngineMode.current = mode
        autoRunAttempted = true
        exploitStatus = .notStarted
        runKernelExploitIfNeeded()
        completion?(true)
    }

    func markTokenImported(method: String = "hotd0g (Token)") {
        exploitStatus = .success(method: method)
        hotdogBundleMismatch = nil
        hotdogMissingCarrierPrompt = false
    }

    func activateHotdogManually(completion: ((Bool, HotdogBundleMismatchInfo?) -> Void)? = nil) {
        guard !kernelExploitRunning else { return }
        kernelExploitRunning = true
        DispatchQueue.global(qos: .userInitiated).async {
            let ok = KernelExploit.activateHotdogFallback(reason: "manual activation from Settings")
            let mismatch = BlobSwapBridge.bundleMismatchInfo(forceCheck: !ok)
            DispatchQueue.main.async {
                self.kernelExploitRunning = false
                if ok {
                    self.exploitStatus = .success(method: "hotd0g (BlobSwap)")
                } else {
                    self.exploitStatus = .failed(method: "hotd0g (BlobSwap)", code: -1)
                }
                if let mismatch {
                    self.hotdogBundleMismatch = mismatch
                }
                completion?(ok, mismatch)
            }
        }
    }

    private func executeHotdogFallbackOnBackground(reason: String, failureMethod: String) {
        let fallbackOK = KernelExploit.activateHotdogFallback(reason: reason)
        let mismatch = BlobSwapBridge.bundleMismatchInfo(forceCheck: !fallbackOK)
        DispatchQueue.main.async {
            self.kernelExploitRunning = false
            if fallbackOK {
                self.exploitStatus = .success(method: "hotd0g (BlobSwap)")
                if let mismatch {
                    self.hotdogBundleMismatch = mismatch
                }
            } else {
                self.exploitStatus = .failed(method: failureMethod, code: -1)
                if let mismatch {
                    self.hotdogBundleMismatch = mismatch
                }
                log("app: hotd0g fallback failed — \(BlobSwapBridge.diagnosticFailureMessage(isEnglish: true))")
            }
        }
    }
}
