import SwiftUI

@main
struct ThreeOneOSFiveApp: App {
    @StateObject private var appState = AppState()
    @StateObject private var patchDraftCoordinator = PatchDraftCoordinator()
    @StateObject private var supportToastModel = SupportStatusToastModel()
    @AppStorage(AppLanguage.storageKey) private var languageCode = AppLanguage.vietnamese.rawValue

    @Environment(\.scenePhase) private var scenePhase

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
        }
    }
}

class AppState: ObservableObject {
    @Published var exploitStatus: ExploitStatus = .notStarted
    @Published var unsupportedMessage: String?
    @Published var kernelExploitRunning = false
    @Published var hotdogBundleMismatch: HotdogBundleMismatchInfo? = nil

    private var autoRunAttempted = false
    private var hotdogMismatchObserver: NSObjectProtocol?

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
    }

    deinit {
        if let observer = hotdogMismatchObserver {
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
        kernelExploitRunning = true
        exploitStatus = .notStarted

        // 1) Ưu tiên các phương pháp hiện có trước:
        //    - iOS 16–18.7.1: kexploit_opa334 + sandbox_escape
        //    - iOS 26–27.x:   bad_query / worse_query
        if ExploitSupportPolicy.supportsKernelExploit(major: v.major, minor: v.minor, patch: v.patch) {
            log("app: running primary kernel exploit first (iOS \(v.major).\(v.minor).\(v.patch))...")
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

                // Sau cùng: kexploit thất bại -> chuyển sang hotd0g (BlobSwap)
                log("app: primary kexploit failed — falling back to hotd0g (BlobSwap)...")
                self.executeHotdogFallbackOnBackground(
                    reason: "kexploit_opa334 failed on iOS \(v.major).\(v.minor).\(v.patch)",
                    failureMethod: "kexploit+hotd0g"
                )
            }
            return
        }

        if ExploitSupportPolicy.supportsBadQuery(major: v.major) {
            log("app: checking primary bad_query/worse_query first (iOS \(v.major).\(v.minor).\(v.patch))...")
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

                // Sau cùng: bad_query không hỗ trợ / lỗi -> chuyển sang hotd0g (BlobSwap)
                log("app: primary bad_query unavailable (\(probe.reason)) — switching to hotd0g fallback...")
                self.executeHotdogFallbackOnBackground(
                    reason: probe.reason,
                    failureMethod: "hotd0g (BlobSwap)"
                )
            }
            return
        }

        // 2) Các phiên bản iOS không nằm trong kexploit / bad_query (vd 18.7.2–18.7.10)
        //    -> chuyển sang hotd0g (BlobSwap) làm giải pháp sau cùng
        log("app: prior methods do not support iOS \(v.major).\(v.minor).\(v.patch) — switching to hotd0g fallback...")
        DispatchQueue.global(qos: .userInitiated).async {
            self.executeHotdogFallbackOnBackground(
                reason: "iOS \(v.major).\(v.minor).\(v.patch) unsupported by prior methods",
                failureMethod: "hotd0g (BlobSwap)"
            )
        }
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
