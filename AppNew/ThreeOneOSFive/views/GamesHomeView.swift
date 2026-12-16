import SwiftUI
import UIKit

struct GamesHomeView: View {
    @Environment(\.appLanguage) private var language
    @EnvironmentObject private var draftCoordinator: PatchDraftCoordinator
    @StateObject private var store = PatchProjectStore()
    @State private var games: [RemoteGameSummary] = []
    @State private var isLoadingGames = false
    @State private var showingGamePatches = false
    @State private var selectedGame: RemoteGameSummary?

    private let columns = [GridItem(.adaptive(minimum: 140), spacing: 12)]

    var body: some View {
        NavigationStackCompat {
            ScrollView {
                VStack(spacing: 22) {
                    deviceStatusCard
                        .padding(.horizontal, AppTheme.pageInset)
                    gameLibrarySection
                    emptyStatePlaceholder
                }
                .padding(.top, 14)
                .padding(.bottom, 24)
            }
            .frame(maxWidth: .infinity)
            .appBackground()
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { homeToolbar }
            .toolbarBackground(.hidden, for: .navigationBar)
            .refreshable { await loadGames() }
            .task { await loadGames() }
            .sheet(item: $draftCoordinator.request) { request in
                PatchProjectEditorView(
                    existingProject: nil,
                    passwordIsProtected: false,
                    initialDraft: request.draft
                ) { project, password in
                    store.create(project: project, password: password)
                    draftCoordinator.clear()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .tint(AppTheme.accent)
        .preferredColorScheme(.dark)
    }

    /// Grid chứa danh sách game — tách riêng để Swift type-checker xử lý
    /// được trong thời gian hợp lý (tránh timeout compile ở build -O).
    private var gamesGrid: some View {
        LazyVGrid(columns: columns, spacing: 14) {
            ForEach(Array(games.enumerated()), id: \.element.id) { index, game in
                gameCardButton(for: game, at: index)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(16)
        .animation(.easeOut(duration: 0.3), value: games)
        .navigationDestinationCompat(isPresented: $showingGamePatches) {
            if let game = selectedGame {
                GamePatchesView(game: game, store: store)
            }
        }
    }

    private func gameCardButton(for game: RemoteGameSummary, at index: Int) -> some View {
        Button {
            selectedGame = game
            showingGamePatches = true
        } label: {
            GameCardView(
                title: game.name,
                subtitle: game.bundleID.isEmpty ? " " : game.bundleID,
                bannerColor: AppTheme.rowColor(index),
                iconURL: game.iconURL,
                systemIconName: "app.fill",
                accent: AppTheme.rowColor(index)
            )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var emptyStatePlaceholder: some View {
        if games.isEmpty && !isLoadingGames {
            Text(language.text("patch.no_games_yet"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
                .padding(.top, 8)
        }
    }

    @ToolbarContentBuilder
    private var homeToolbar: some ToolbarContent {
        ToolbarItem(placement: .navigationBarLeading) {
            HStack(spacing: 9) {
                AppLogo(size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(AppBranding.string("tabHome", locale: language.rawValue))
                        .font(.system(size: 14, weight: .black, design: .monospaced))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [AppTheme.neonIce, AppTheme.accent],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                    HStack(spacing: 4) {
                        PulsingDot(color: AppTheme.neonLime, size: 5)
                        Text("AI.CORE // ONLINE")
                            .font(.system(size: 8, weight: .bold, design: .monospaced))
                            .tracking(1.2)
                            .foregroundStyle(AppTheme.neonCyan.opacity(0.85))
                    }
                }
            }
        }
        ToolbarItem(placement: .navigationBarTrailing) {
            NavigationLink { SettingsView() } label: {
                Image(systemName: "slider.horizontal.3")
                    .foregroundStyle(AppTheme.accent)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityLabel(AppBranding.string("tabSettings", locale: language.rawValue))
        }
    }

    @MainActor
    private func loadGames() async {
        isLoadingGames = true
        defer { isLoadingGames = false }
        if let fetched = try? await PatchHubService.fetchGames() {
            games = fetched
        }
    }

    private var deviceStatusCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header
            HStack(spacing: 6) {
                ZStack {
                    CutCornerRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(AppTheme.neonCyan.opacity(0.8), lineWidth: 1)
                        .frame(width: 24, height: 24)
                        .background(AppTheme.neonCyan.opacity(0.12).clipShape(CutCornerRectangle(cornerRadius: 6)))
                    Image(systemName: "cpu")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(AppTheme.neonCyan)
                }
                Text(language.text("home.status.title"))
                    .font(.system(size: 12, weight: .black, design: .monospaced))
                    .foregroundStyle(AppTheme.neonCyan)
                    .lineLimit(1)
                Spacer()
                NeonReadout(text: "SYS.AI // READY", tint: AppTheme.neonIce.opacity(0.8))
            }

            VStack(spacing: 9) {
                statusRow(label: language.text("home.status.model"), value: shortHardwareName)
                statusRow(label: language.text("home.status.os"), value: "iOS \(shortOSVersion)")
                statusRow(label: language.text("home.status.root"), value: language.text("home.status.untethered"))
                statusRow(label: language.text("home.status.battery"), value: batteryLevelString)
                statusRow(label: language.text("home.status.storage"), value: storageString)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            CutCornerRectangle(cornerRadius: 16, style: .continuous)
                .fill(AppTheme.techCardFill)
        )
        .overlay(
            CutCornerRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(AppTheme.neonCyan.opacity(0.75), lineWidth: 1.2)
        )
        .shadow(color: AppTheme.neonCyan.opacity(0.2), radius: 6)
    }

    private func statusRow(label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Spacer(minLength: 4)
            Text(value)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }

    private var shortHardwareName: String {
        let name = AppInfo.hardwareDisplayName
        if name.contains("iPhone") {
            return name.replacingOccurrences(of: "iPhone ", with: "iPhone ")
        }
        return name
    }

    private var batteryLevelString: String {
        UIDevice.current.isBatteryMonitoringEnabled = true
        let level = UIDevice.current.batteryLevel
        if level < 0 { return "—" }
        return "\(Int(level * 100))% ⚡"
    }

    private var storageString: String {
        if let attrs = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory()),
           let total = attrs[.systemSize] as? Int64,
           let free = attrs[.systemFreeSize] as? Int64 {
            let used = total - free
            let totalGB = total / (1024 * 1024 * 1024)
            let usedGB = used / (1024 * 1024 * 1024)
            return language.text("home.status.storage_used", totalGB, usedGB)
        }
        return "—"
    }

    // MARK: - Game Library Section
    private var gameLibrarySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 6) {
                    Rectangle()
                        .fill(AppTheme.neonCyan)
                        .frame(width: 3, height: 14)
                    Text(language == .english ? "GAME LIBRARY" : "DANH SÁCH GAME")
                        .font(.system(size: 13, weight: .black, design: .monospaced))
                        .foregroundStyle(.primary)
                }
                Spacer()
                NeonReadout(text: "NEURAL MATRIX", tint: AppTheme.neonCyan.opacity(0.8))
            }
            .padding(.horizontal, 16)

            gamesGrid
        }
    }

    private var shortOSVersion: String {
        let version = AppInfo.osVersion
        if version.hasSuffix(".0") {
            return String(version.dropLast(2))
        }
        return version
    }
}

struct GameCardView: View {
    let title: String
    let subtitle: String
    let bannerColor: Color
    let iconURL: URL?
    let systemIconName: String
    let accent: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                // Banner đã được làm MỜ hơn để ảnh nền (`Background.imageset`) lấp
                // ló qua các thẻ game. Trước đây opacity full → 0.6 → 0.4 che kín
                // ảnh nền; giờ giảm còn 0.55 → 0.28 → 0.18, đồng thời thêm lớp
                // `.blendMode(.plusLighter)` ở cuối để giữ màu neon vẫn pop mà
                // không chặn hoàn toàn background.
                LinearGradient(
                    colors: [
                        bannerColor.opacity(0.55),
                        bannerColor.opacity(0.28),
                        Color.black.opacity(0.18),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .blendMode(.plusLighter)
                // Sheen sweep removed: it was an 8s `repeatForever` LinearGradient
                // offset + rotation + `blendMode(.overlay)` running on EVERY card
                // in the home grid. With 8–15 game cards visible at once that was
                // 8–15 simultaneous always-on animations — the largest single
                // source of frame drops on the home screen. Visual is preserved
                // by the static gradient + icon overlay below.
                iconView
                    .frame(width: 56, height: 56)
                    .clipShape(CutCornerRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        CutCornerRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.35), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.4), radius: 10, y: 6)
            }
            .frame(height: 88)

            VStack(spacing: 3) {
                Text(title)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
                if !subtitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(subtitle)
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.horizontal, 8)
            .padding(.vertical, 10)
            .background(AppTheme.techCardFill)
        }
        .background(Color.black.opacity(0.001))
        .clipShape(CutCornerRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            CutCornerRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            accent.opacity(0.6),
                            accent.opacity(0.15),
                            accent.opacity(0.6),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        // Sheen sweep removed for performance — see comment in `body`.
    }

    @ViewBuilder
    private var iconView: some View {
        if let iconURL {
            CachedAsyncImage(url: iconURL) {
                placeholderIcon
            }
        } else {
            placeholderIcon
        }
    }

    private var placeholderIcon: some View {
        Image(systemName: systemIconName)
            .resizable()
            .scaledToFit()
            .padding(13)
            .foregroundStyle(.white)
    }
}

/// Shows a locally cached copy immediately if one exists (so icons still render offline after
/// their first successful load), then refreshes from the network in the background when
/// possible. See RemoteImageCache for the on-disk persistence.
struct CachedAsyncImage<Placeholder: View>: View {
    let url: URL?
    @ViewBuilder let placeholder: () -> Placeholder

    @State private var uiImage: UIImage?

    var body: some View {
        Group {
            if let uiImage {
                Image(uiImage: uiImage)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                placeholder()
            }
        }
        .task(id: url) {
            guard let url else { return }
            if let cached = RemoteImageCache.cachedImage(for: url) {
                uiImage = cached
            }
            if let fresh = await RemoteImageCache.fetchAndCache(url) {
                uiImage = fresh
            }
        }
    }
}

extension Color {
    init?(hex: String) {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }
        guard value.count == 6, let rgb = UInt32(value, radix: 16) else { return nil }
        self.init(
            red: Double((rgb >> 16) & 0xFF) / 255,
            green: Double((rgb >> 8) & 0xFF) / 255,
            blue: Double(rgb & 0xFF) / 255
        )
    }
}
