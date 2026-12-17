import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appLanguage) private var language
    @EnvironmentObject private var appState: AppState
    @AppStorage(AppLanguage.storageKey) private var languageCode = AppLanguage.english.rawValue
    @ObservedObject private var appearance = AppAppearanceSettings.shared
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showShareLogSheet = false
    @AppStorage(BlobSwapBridge.tokenDefaultsKey) private var blobSwapToken = ""
    @State private var blobSwapRunning = false
    @State private var blobSwapActive = BlobSwapBridge.isActive
    @State private var blobSwapStatusText = ""
    @State private var showCarrierPicker = false
    @State private var hasCarrier = BlobSwapBridge.hasCarrier()
    @State private var showDeveloperLogSheet = false

    var body: some View {
        ZStack {
            // Nền ảnh được paint ở App.swift (Image("Background") trong ZStack
            // gốc của WindowGroup) → đã phủ kín mọi màn hình, không cần
            // TechBackground() riêng cho Settings.

            NavigationStack {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 16) {
                        profileCard
                        blobSwapCard
                        appearanceCard
                        languageCard
                        deviceCard
                        compatibilityCard

                        Text(language.text("settings.supported_versions_footer"))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 8)
                            .padding(.top, 4)
                    }
                    .padding(.horizontal, AppTheme.pageInset)
                    .padding(.vertical, 16)
                }
                .scrollContentBackgroundCompat()
                .scrollDismissesKeyboardCompat()
                .appBackground()
                .navigationTitle(language.text("settings.title"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(AppTheme.techBackgroundTop.opacity(0.85), for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button(language.text("common.done")) { dismiss() }
                            .fontWeight(.semibold)
                            .foregroundStyle(AppTheme.neonCyan)
                            .shadow(color: AppTheme.neonCyan.opacity(0.55), radius: 6)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .preferredColorScheme(.dark)
        .onChange(of: selectedPhotoItem) { newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self) {
                    appearance.setCustomImageData(data)
                }
            }
        }
        .sheet(isPresented: $showShareLogSheet) {
            ShareSheet(activityItems: [AppLog.shared.exportLogURL()])
        }
        .sheet(isPresented: $showDeveloperLogSheet) {
            LogView()
        }
        .fileImporter(
            isPresented: $showCarrierPicker,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first {
                    let ok = BlobSwapBridge.setCarrierURL(url)
                    hasCarrier = BlobSwapBridge.hasCarrier()
                    blobSwapStatusText = ok
                        ? (language == .english ? "Carrier folder saved — tap Active BlobSwap." : "Đã lưu thư mục Carrier — hãy bấm Active BlobSwap.")
                        : (language == .english ? "Selected folder has no FileProvider ID; pick a folder under On My iPhone or iCloud Drive." : "Thư mục vừa chọn không có FileProvider ID; hãy chọn thư mục trong 'Trên iPhone' hoặc iCloud Drive.")
                }
            case .failure(let err):
                blobSwapStatusText = err.localizedDescription
            }
        }
    }

    // MARK: - Cards

    private var profileCard: some View {
        HStack(spacing: 14) {
            AppLogo(size: 56)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    PulsingDot(color: AppTheme.neonCyan, size: 6)
                    NeonReadout(text: "TheNhanCheat", tint: AppTheme.neonCyan)
                }
                Text(bundleDisplayName)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.primary)
                Text(language.text("common.version", appVersion))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Image(systemName: "qrcode")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(AppTheme.neonMagenta)
                .frame(width: 40, height: 40)
                .background(AppTheme.neonMagenta.opacity(0.12), in: CutCornerRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    CutCornerRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(AppTheme.neonMagenta.opacity(0.55), lineWidth: 1)
                )
                .shadow(color: AppTheme.neonMagenta.opacity(0.45), radius: 8)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .techCard(glow: AppTheme.neonCyan, opacity: 0.18)
    }

    // MARK: - BlobSwap Sandbox Activation Card (iOS 17–27.x)
    private var blobSwapCard: some View {
        let isReady = blobSwapActive || BlobSwapBridge.isActive
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "bolt.shield.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(isReady ? AppTheme.neonLime : AppTheme.neonCyan)
                NeonReadout(
                    text: language == .english ? "BLOBSWAP (IOS 17–27.X)" : "BLOBSWAP (IOS 17–27.X)",
                    tint: isReady ? AppTheme.neonLime : AppTheme.neonCyan
                )
                Spacer()
                Button {
                    showDeveloperLogSheet = true
                } label: {
                    Label("LOG", systemImage: "terminal.fill")
                        .font(.caption2.weight(.bold).monospaced())
                        .foregroundStyle(AppTheme.neonCyan)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(AppTheme.neonCyan.opacity(0.12), in: CutCornerRectangle(cornerRadius: 5))
                }
                .buttonStyle(.plain)

                Text(isReady ? "ACTIVE" : (blobSwapRunning ? "RUNNING" : "IDLE"))
                    .font(.caption2.weight(.bold).monospaced())
                    .foregroundStyle(isReady ? AppTheme.neonLime : AppTheme.neonCyan)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background((isReady ? AppTheme.neonLime : AppTheme.neonCyan).opacity(0.14), in: CutCornerRectangle(cornerRadius: 5))
            }

            Button {
                activateBlobSwap()
            } label: {
                HStack(spacing: 10) {
                    if blobSwapRunning {
                        ProgressView()
                            .tint(.black)
                    } else {
                        Image(systemName: isReady ? "checkmark.shield.fill" : "bolt.fill")
                            .font(.system(size: 15, weight: .bold))
                    }
                    Text(blobSwapRunning
                         ? (language == .english ? "Activating BlobSwap..." : "Đang kích hoạt BlobSwap...")
                         : (isReady
                            ? (language == .english ? "Sandbox Active" : "Đã kích hoạt Sandbox")
                            : (language == .english ? "Active BlobSwap" : "Active BlobSwap (iOS 17–27.x)")))
                        .font(.subheadline.weight(.bold))
                }
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(isReady ? AppTheme.neonLime : AppTheme.neonCyan, in: CutCornerRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(blobSwapRunning || !BlobSwapBridge.isSupportedOS)

            if let profile = BlobSwapBridge.readProvisioningProfile() {
                HStack(spacing: 8) {
                    Label(
                        profile.hasSiriEntitlement ? "Siri: OK" : "Siri: MISSING",
                        systemImage: profile.hasSiriEntitlement ? "checkmark.circle.fill" : "xmark.circle.fill"
                    )
                    .font(.caption2.weight(.bold).monospaced())
                    .foregroundStyle(profile.hasSiriEntitlement ? AppTheme.neonLime : AppTheme.neonRed)

                    Text(hasCarrier ? "Carrier: OK" : "Carrier: AUTO")
                        .font(.caption2.weight(.bold).monospaced())
                        .foregroundStyle(hasCarrier ? AppTheme.neonLime : AppTheme.neonCyan)

                    if !profile.bundleIDMatches && !profile.expectedBundleID.isEmpty {
                        Text("ID ≠ \(profile.expectedBundleID)")
                            .font(.caption2.monospaced())
                            .foregroundStyle(AppTheme.neonAmber)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    } else if !profile.teamName.isEmpty {
                        Text(profile.teamName)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
            }

            // Nút chọn thư mục On My iPhone làm Carrier dự phòng khi tắt iCloud Drive (giống WQFiles)
            Button {
                showCarrierPicker = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "folder.badge.plus")
                        .font(.caption.weight(.bold))
                    Text(language == .english
                         ? "Choose Carrier Folder (On My iPhone)"
                         : "Chọn thư mục Carrier (Trên iPhone)")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(AppTheme.neonIce)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(AppTheme.neonCyan.opacity(0.09), in: CutCornerRectangle(cornerRadius: 9, style: .continuous))
                .overlay(
                    CutCornerRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(AppTheme.neonCyan.opacity(0.32), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)

            if !blobSwapStatusText.isEmpty {
                Text(blobSwapStatusText)
                    .font(.caption2)
                    .foregroundStyle(isReady ? AppTheme.neonLime : AppTheme.neonAmber)
            }

            if !blobSwapToken.isEmpty {
                HStack(spacing: 8) {
                    Text(blobSwapToken)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button {
                        UIPasteboard.general.string = blobSwapToken
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.caption)
                            .foregroundStyle(AppTheme.neonCyan)
                    }
                    .buttonStyle(.plain)

                    Button {
                        BlobSwapBridge.clearToken()
                        blobSwapToken = ""
                        blobSwapActive = false
                        blobSwapStatusText = ""
                    } label: {
                        Image(systemName: "trash")
                            .font(.caption)
                            .foregroundStyle(AppTheme.neonRed)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Color.white.opacity(0.04), in: CutCornerRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .techCard(glow: isReady ? AppTheme.neonLime : AppTheme.neonCyan, opacity: 0.14)
    }

    private func activateBlobSwap() {
        guard !blobSwapRunning else { return }
        blobSwapRunning = true
        blobSwapStatusText = ""
        DispatchQueue.global(qos: .userInitiated).async {
            let ok = BlobSwapBridge.activate()
            DispatchQueue.main.async {
                blobSwapRunning = false
                blobSwapActive = ok || BlobSwapBridge.isActive
                blobSwapToken = BlobSwapBridge.savedToken
                if ok {
                    appState.exploitStatus = .success(method: "BlobSwap (iOS \(AppInfo.versionTuple.major))")
                    blobSwapStatusText = language == .english
                        ? "Active succeeded — sandbox token ready."
                        : "Active thành công — sandbox token đã sẵn sàng."
                } else {
                    blobSwapStatusText = BlobSwapBridge.diagnosticFailureMessage(isEnglish: language == .english)
                }
            }
        }
    }

    private func localized(en: String, vi: String, zh: String) -> String {
        switch language {
        case .english: return en
        case .simplifiedChinese: return zh
        case .vietnamese: return vi
        }
    }

    private var appearanceCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles.tv.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(AppTheme.neonCyan)
                NeonReadout(
                    text: localized(en: "APPEARANCE & EFFECTS", vi: "GIAO DIỆN & HIỆU ỨNG", zh: "外观与特效"),
                    tint: AppTheme.neonCyan
                )
                Spacer()
                Text("\(Int(appearance.effectIntensity * 100))%")
                    .font(.caption2.weight(.bold).monospaced())
                    .foregroundStyle(AppTheme.neonIce)
            }

            effectPresetSection
            effectIntensitySection
            divider
            wallpaperModeSection
            wallpaperSubOptionsSection
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .techCard(glow: AppTheme.neonCyan, opacity: 0.14)
    }

    private var effectPresetSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(localized(en: "Performance & Effects", vi: "Mức hiệu ứng thiết bị", zh: "性能与特效等级"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                ForEach(EffectPreset.allCases) { preset in
                    let isActive = appearance.effectPreset == preset
                    Button {
                        withAnimation(.easeOut(duration: 0.18)) {
                            appearance.applyPreset(preset)
                        }
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: preset.iconName)
                                .font(.system(size: 13, weight: .bold))
                            Text(preset.title(for: language))
                                .font(.caption2.weight(.bold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(isActive ? .black : Color.primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(
                            isActive ? AppTheme.neonCyan : AppTheme.neonCyan.opacity(0.10),
                            in: CutCornerRectangle(cornerRadius: 10, style: .continuous)
                        )
                        .overlay(
                            CutCornerRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(AppTheme.neonCyan.opacity(isActive ? 0.95 : 0.32), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var effectIntensitySection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(localized(en: "Effect Intensity", vi: "Cường độ hiệu ứng", zh: "特效强度"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(Int(appearance.effectIntensity * 100))%")
                    .font(.caption.weight(.bold).monospaced())
                    .foregroundStyle(AppTheme.neonCyan)
            }
            HStack(spacing: 10) {
                Button {
                    appearance.effectIntensity = max(0.0, appearance.effectIntensity - 0.1)
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .foregroundStyle(AppTheme.neonCyan)
                }
                .buttonStyle(.plain)

                Slider(value: $appearance.effectIntensity, in: 0.0...1.0, step: 0.05)
                    .tint(AppTheme.neonCyan)

                Button {
                    appearance.effectIntensity = min(1.0, appearance.effectIntensity + 0.1)
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .foregroundStyle(AppTheme.neonCyan)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var wallpaperModeSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(localized(en: "App Background", vi: "Tùy chỉnh nền App", zh: "应用背景"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            HStack(spacing: 6) {
                ForEach(WallpaperMode.allCases) { mode in
                    let isActive = appearance.wallpaperMode == mode
                    Button {
                        withAnimation(.easeOut(duration: 0.18)) {
                            appearance.wallpaperMode = mode
                        }
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: mode.iconName)
                                .font(.system(size: 13, weight: .bold))
                            Text(mode.title(for: language))
                                .font(.caption2.weight(.bold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(isActive ? .black : Color.primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(
                            isActive ? AppTheme.neonIce : AppTheme.neonCyan.opacity(0.08),
                            in: CutCornerRectangle(cornerRadius: 10, style: .continuous)
                        )
                        .overlay(
                            CutCornerRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(AppTheme.neonCyan.opacity(isActive ? 0.9 : 0.28), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private var wallpaperSubOptionsSection: some View {
        if appearance.wallpaperMode == .liveAnimated {
            VStack(alignment: .leading, spacing: 8) {
                Text(localized(en: "Live Wallpaper Style", vi: "Kiểu hình nền động", zh: "动态壁纸样式"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    ForEach(LiveWallpaperStyle.allCases) { style in
                        let isActive = appearance.liveWallpaperStyle == style
                        Button {
                            appearance.liveWallpaperStyle = style
                        } label: {
                            Text(style.title(for: language))
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(isActive ? .black : AppTheme.neonIce)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7)
                                .background(
                                    isActive ? AppTheme.neonCyan : AppTheme.neonCyan.opacity(0.10),
                                    in: CutCornerRectangle(cornerRadius: 8, style: .continuous)
                                )
                                .overlay(
                                    CutCornerRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(AppTheme.neonCyan.opacity(0.35), lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }

                if appearance.effectPreset == .low {
                    Text(localized(
                        en: "Live animation is paused in Low performance mode.",
                        vi: "Chế độ Máy yếu đang tạm tắt chuyển động để tối ưu pin & FPS.",
                        zh: "低配模式下动态壁纸已暂停以节省性能。"
                    ))
                    .font(.caption2)
                    .foregroundStyle(AppTheme.neonAmber)
                }
            }
        } else if appearance.wallpaperMode == .customImage || appearance.wallpaperMode == .assetImage {
            VStack(alignment: .leading, spacing: 10) {
                if appearance.wallpaperMode == .customImage {
                    HStack(spacing: 8) {
                        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                            HStack(spacing: 6) {
                                Image(systemName: "photo.badge.plus")
                                Text(localized(en: "Choose Photo", vi: "Chọn ảnh từ máy", zh: "选择照片"))
                            }
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(AppTheme.neonCyan, in: CutCornerRectangle(cornerRadius: 9, style: .continuous))
                        }

                        if appearance.customImage != nil {
                            Button {
                                appearance.clearCustomImage()
                            } label: {
                                Image(systemName: "trash.fill")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(AppTheme.neonRed)
                                    .padding(10)
                                    .background(AppTheme.neonRed.opacity(0.12), in: CutCornerRectangle(cornerRadius: 9, style: .continuous))
                                    .overlay(
                                        CutCornerRectangle(cornerRadius: 9, style: .continuous)
                                            .strokeBorder(AppTheme.neonRed.opacity(0.4), lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                HStack {
                    Text(localized(en: "Background Dim", vi: "Độ tối làm nổi chữ", zh: "背景暗度"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(appearance.backgroundDim * 100))%")
                        .font(.caption.weight(.bold).monospaced())
                        .foregroundStyle(AppTheme.neonCyan)
                }
                Slider(value: $appearance.backgroundDim, in: 0.0...0.85, step: 0.05)
                    .tint(AppTheme.neonCyan)
            }
        }
    }

    private var languageCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "globe")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(AppTheme.neonCyan)
                NeonReadout(text: language.text("settings.language"), tint: AppTheme.neonCyan)
                Spacer()
            }

            HStack(spacing: 8) {
                ForEach(AppLanguage.selectableCases) { option in
                    let isActive = option.rawValue == languageCode
                    Button {
                        languageCode = option.rawValue
                    } label: {
                        HStack(spacing: 6) {
                            Text(option.flag)
                                .font(.body)
                            Text(option.shortName)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(isActive ? .black : Color.primary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(
                            isActive
                                ? AppTheme.neonCyan
                                : AppTheme.neonCyan.opacity(0.10),
                            in: CutCornerRectangle(cornerRadius: 10, style: .continuous)
                        )
                        .overlay(
                            CutCornerRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(
                                    AppTheme.neonCyan.opacity(isActive ? 0.9 : 0.35),
                                    lineWidth: 1
                                )
                        )
                        .shadow(
                            color: AppTheme.neonCyan.opacity(isActive ? 0.55 : 0),
                            radius: isActive ? 10 : 0
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .techCard(glow: AppTheme.neonCyan, opacity: 0.12)
    }

    private var deviceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                PulsingDot(color: AppTheme.neonLime, size: 6)
                NeonReadout(text: language.text("common.device"), tint: AppTheme.neonLime)
            }

            VStack(spacing: 0) {
                deviceInfoRow(
                    icon: "iphone",
                    iconColor: AppTheme.neonCyan,
                    label: language.text("dashboard.hardware_model"),
                    value: AppInfo.displayMachineName
                )
                divider
                deviceInfoRow(
                    icon: "apple.logo",
                    iconColor: AppTheme.neonMagenta,
                    label: language.text("settings.ios_version"),
                    value: "\(AppInfo.osVersion) (\(AppInfo.osBuild))"
                )
                divider
                deviceInfoRow(
                    icon: appState.isSupported ? "checkmark.shield.fill" : "exclamationmark.triangle.fill",
                    iconColor: appState.isSupported ? AppTheme.neonLime : AppTheme.neonMagenta,
                    label: language.text("settings.current_version"),
                    value: language.text(appState.isSupported ? "settings.supported" : "settings.unsupported"),
                    valueColor: appState.isSupported ? AppTheme.neonLime : AppTheme.neonMagenta
                )
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .techCard(glow: AppTheme.neonLime, opacity: 0.12)
    }

    private var compatibilityCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "shield.lefthalf.filled")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(AppTheme.neonMagenta)
                NeonReadout(text: language.text("settings.verified_versions"), tint: AppTheme.neonMagenta)
            }

            VStack(alignment: .leading, spacing: 10) {
                compatibilityRow(label: "iOS 16", value: ExploitSupportPolicy.verifiedIOS16Range)
                compatibilityRow(label: "iOS 17", value: ExploitSupportPolicy.verifiedIOS17Range)
                compatibilityRow(label: "iOS 18", value: ExploitSupportPolicy.verifiedIOS18Range)
                compatibilityRow(label: "iOS 26", value: ExploitSupportPolicy.verifiedIOS26Range)
                compatibilityRow(label: "iOS 27", value: ExploitSupportPolicy.verifiedIOS27Range)

                VStack(alignment: .leading, spacing: 4) {
                    Text("iOS 18.7.2–18.7.10 (BlobSwap)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.neonAmber)
                    Text("22H110, 22H120, 22H130, 22H140, 22H150, 22H160, 22H170, 22H180, 22H190")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 2)

                VStack(alignment: .leading, spacing: 4) {
                    Text("iOS 27.0, 27.0.1 & 27.x (BlobSwap)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.neonCyan)
                    ForEach(ExploitSupportPolicy.verifiedIOS27Builds, id: \.build) { version in
                        Text(versionLabel(version))
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .techCard(glow: AppTheme.neonMagenta, opacity: 0.12)
    }

    // MARK: - Shared bits

    private var divider: some View {
        Rectangle()
            .fill(AppTheme.neonCyan.opacity(0.10))
            .frame(height: 1)
            .padding(.vertical, 2)
    }

    private func deviceInfoRow(
        icon: String,
        iconColor: Color,
        label: String,
        value: String,
        valueColor: Color = .primary
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(iconColor)
                .frame(width: 22)
                .shadow(color: iconColor.opacity(0.6), radius: 4)
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(valueColor)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(.vertical, 6)
    }

    private func compatibilityRow(label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(label)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppTheme.neonCyan)
                .frame(width: 56, alignment: .leading)
            Text(value)
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .multilineTextAlignment(.leading)
        }
    }

    private var bundleDisplayName: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? "PROXY IPA OB56"
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "AppReleaseDisplayVersion") as? String
            ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
            ?? "1.0"
    }

    private func versionLabel(
        _ version: (beta: Int, publicBeta: Int?, build: String)
    ) -> String {
        if version.beta == 0 {
            return "Release / Final · \(version.build)"
        }
        if let publicBeta = version.publicBeta {
            return language.text(
                "settings.developer_public_beta_build",
                Int64(version.beta),
                Int64(publicBeta),
                version.build
            )
        }
        return language.text(
            "settings.developer_beta_build",
            Int64(version.beta),
            version.build
        )
    }
}