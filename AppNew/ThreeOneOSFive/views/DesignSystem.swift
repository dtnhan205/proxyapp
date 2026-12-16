import SwiftUI
import UIKit

// MARK: - Appearance & Performance Settings

enum EffectPreset: String, CaseIterable, Identifiable {
    case low
    case medium
    case high

    var id: String { rawValue }

    var defaultIntensity: Double {
        switch self {
        case .low: return 0.20
        case .medium: return 0.65
        case .high: return 1.00
        }
    }

    func title(for language: AppLanguage) -> String {
        switch (self, language) {
        case (.low, .english): return "Low"
        case (.low, .chineseSimplified): return "低配"
        case (.low, _): return "Máy yếu"
        case (.medium, .english): return "Medium"
        case (.medium, .chineseSimplified): return "中配"
        case (.medium, _): return "Trung bình"
        case (.high, .english): return "High"
        case (.high, .chineseSimplified): return "高配"
        case (.high, _): return "Máy mạnh"
        }
    }

    var iconName: String {
        switch self {
        case .low: return "tortoise.fill"
        case .medium: return "gauge.with.dots.needle.50percent"
        case .high: return "bolt.fill"
        }
    }
}

enum WallpaperMode: String, CaseIterable, Identifiable {
    case cyberGrid
    case liveAnimated
    case customImage
    case assetImage

    var id: String { rawValue }

    func title(for language: AppLanguage) -> String {
        switch (self, language) {
        case (.cyberGrid, .english): return "AI Grid"
        case (.cyberGrid, .chineseSimplified): return "AI网格"
        case (.cyberGrid, _): return "Nền AI"
        case (.liveAnimated, .english): return "Live"
        case (.liveAnimated, .chineseSimplified): return "动态"
        case (.liveAnimated, _): return "Động"
        case (.customImage, .english): return "Photo"
        case (.customImage, .chineseSimplified): return "相册"
        case (.customImage, _): return "Ảnh máy"
        case (.assetImage, .english): return "Classic"
        case (.assetImage, .chineseSimplified): return "经典"
        case (.assetImage, _): return "Mặc định"
        }
    }

    var iconName: String {
        switch self {
        case .cyberGrid: return "cpu"
        case .liveAnimated: return "sparkles"
        case .customImage: return "photo.on.rectangle"
        case .assetImage: return "photo.fill"
        }
    }
}

enum LiveWallpaperStyle: String, CaseIterable, Identifiable {
    case neuralPulse
    case matrixRain
    case oceanWave

    var id: String { rawValue }

    func title(for language: AppLanguage) -> String {
        switch (self, language) {
        case (.neuralPulse, .english): return "Neural AI"
        case (.neuralPulse, .chineseSimplified): return "神经脉冲"
        case (.neuralPulse, _): return "Mạch AI"
        case (.matrixRain, .english): return "Matrix"
        case (.matrixRain, .chineseSimplified): return "矩阵雨"
        case (.matrixRain, _): return "Ma trận"
        case (.oceanWave, .english): return "Ocean"
        case (.oceanWave, .chineseSimplified): return "海浪"
        case (.oceanWave, _): return "Sóng biển"
        }
    }
}

@MainActor
final class AppAppearanceSettings: ObservableObject {
    static let shared = AppAppearanceSettings()

    private enum Keys {
        static let effectPreset = "appearance.effectPreset"
        static let effectIntensity = "appearance.effectIntensity"
        static let wallpaperMode = "appearance.wallpaperMode"
        static let liveStyle = "appearance.liveWallpaperStyle"
        static let backgroundDim = "appearance.backgroundDim"
    }

    @Published var effectPreset: EffectPreset {
        didSet { UserDefaults.standard.set(effectPreset.rawValue, forKey: Keys.effectPreset) }
    }

    @Published var effectIntensity: Double {
        didSet { UserDefaults.standard.set(effectIntensity, forKey: Keys.effectIntensity) }
    }

    @Published var wallpaperMode: WallpaperMode {
        didSet { UserDefaults.standard.set(wallpaperMode.rawValue, forKey: Keys.wallpaperMode) }
    }

    @Published var liveWallpaperStyle: LiveWallpaperStyle {
        didSet { UserDefaults.standard.set(liveWallpaperStyle.rawValue, forKey: Keys.liveStyle) }
    }

    @Published var backgroundDim: Double {
        didSet { UserDefaults.standard.set(backgroundDim, forKey: Keys.backgroundDim) }
    }

    @Published var customImage: UIImage?

    private var customWallpaperURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("custom_app_wallpaper.jpg")
    }

    private init() {
        let defaults = UserDefaults.standard
        let preset = EffectPreset(rawValue: defaults.string(forKey: Keys.effectPreset) ?? "") ?? .high
        self.effectPreset = preset
        if defaults.object(forKey: Keys.effectIntensity) != nil {
            self.effectIntensity = defaults.double(forKey: Keys.effectIntensity)
        } else {
            self.effectIntensity = preset.defaultIntensity
        }
        self.wallpaperMode = WallpaperMode(rawValue: defaults.string(forKey: Keys.wallpaperMode) ?? "") ?? .cyberGrid
        self.liveWallpaperStyle = LiveWallpaperStyle(rawValue: defaults.string(forKey: Keys.liveStyle) ?? "") ?? .neuralPulse
        if defaults.object(forKey: Keys.backgroundDim) != nil {
            self.backgroundDim = defaults.double(forKey: Keys.backgroundDim)
        } else {
            self.backgroundDim = 0.35
        }
        self.customImage = Self.loadImage(from: customWallpaperURL)
    }

    func applyPreset(_ preset: EffectPreset) {
        effectPreset = preset
        effectIntensity = preset.defaultIntensity
    }

    func setCustomImageData(_ data: Data) {
        guard let image = UIImage(data: data),
              let jpeg = image.jpegData(compressionQuality: 0.88) else { return }
        try? jpeg.write(to: customWallpaperURL, options: .atomic)
        customImage = image
        wallpaperMode = .customImage
    }

    func clearCustomImage() {
        try? FileManager.default.removeItem(at: customWallpaperURL)
        customImage = nil
        if wallpaperMode == .customImage {
            wallpaperMode = .cyberGrid
        }
    }

    private static func loadImage(from url: URL) -> UIImage? {
        guard FileManager.default.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    var effectiveGlow: Double {
        switch effectPreset {
        case .low: return 0.0
        case .medium: return min(1.0, effectIntensity * 0.75)
        case .high: return effectIntensity
        }
    }

    var allowsAnimations: Bool {
        effectPreset != .low && effectIntensity > 0.08
    }

    var allowsScanlines: Bool {
        effectPreset == .high && effectIntensity >= 0.55
    }

    var liveFrameInterval: TimeInterval {
        switch effectPreset {
        case .low: return 1.0
        case .medium: return 1.0 / 24.0
        case .high: return 1.0 / 60.0
        }
    }

    var densityScale: Double {
        let base: Double = effectPreset == .low ? 0.35 : (effectPreset == .medium ? 0.65 : 1.0)
        return max(0.25, base * max(0.3, effectIntensity))
    }
}

// Shared light ocean blue / cyber AI hacker theme. Legacy token names keep feature views compatible.
enum AppTheme {
    static let accent = Color(red: 0.22, green: 0.74, blue: 0.97) // Light ocean blue (#38BDF8)
    static let pageBackground = Color(red: 0.012, green: 0.043, blue: 0.090) // Deep cyber navy (#030B17)
    static let consoleBackground = Color(red: 0.027, green: 0.078, blue: 0.149) // (#071426)
    static let pageInset: CGFloat = 16
    static let rowIconSize: CGFloat = 17
    static let rowIconFrame: CGFloat = 28
    static let fileRowIconSize: CGFloat = 17
    static let fileRowIconFrame: CGFloat = 30
    static let fileRowHeight: CGFloat = 60
    static let appIconSize: CGFloat = 32
    static let emptyIconSize: CGFloat = 30
    static let selectionIconSize: CGFloat = 18
    static let neonCyan = accent
    static let neonIce = Color(red: 0.73, green: 0.90, blue: 0.99) // Glacial sky blue (#BAE6FD)
    static let neonMagenta = Color(red: 0.40, green: 0.91, blue: 0.98) // Electric aqua AI glow (#67E8F9)
    static let neonLime = Color(red: 0.20, green: 0.83, blue: 0.60) // Terminal online green (#34D399)
    static let neonAmber = Color(red: 0.98, green: 0.75, blue: 0.14)
    static let neonViolet = Color(red: 0.01, green: 0.52, blue: 0.78) // Deep ocean blue (#0284C7)
    static let neonRed = Color(red: 0.97, green: 0.44, blue: 0.44)
    static let techBackgroundTop = Color(red: 0.035, green: 0.106, blue: 0.200) // (#091B33)
    static let techBackgroundMid = pageBackground
    static let techBackgroundBottom = Color(red: 0.008, green: 0.024, blue: 0.051) // (#02060D)
    static let techGlow = accent
    static let techCardFill = Color(red: 0.031, green: 0.086, blue: 0.161).opacity(0.92) // (#081629)
    static let techCardStroke = accent.opacity(0.38)
    static let rowPalette: [Color] = [neonCyan, neonIce, neonMagenta, neonViolet]
    static func rowColor(_ index: Int) -> Color { rowPalette[abs(index % rowPalette.count)] }
}

/// Straight cut corners shared by fills, clipping and inset borders.
struct CutCornerRectangle: InsettableShape {
    var cornerRadius: CGFloat
    var insetAmount: CGFloat = 0

    init(cornerRadius: CGFloat = 12, style: RoundedCornerStyle = .continuous) {
        self.cornerRadius = cornerRadius
    }

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard r.width > 0, r.height > 0 else { return Path() }
        let c = min(max(0, cornerRadius - insetAmount * 0.585786), min(r.width, r.height) / 2)
        var p = Path()
        p.move(to: CGPoint(x: r.minX + c, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - c, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + c))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - c))
        p.addLine(to: CGPoint(x: r.maxX - c, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + c, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY - c))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + c))
        p.closeSubpath()
        return p
    }

    func inset(by amount: CGFloat) -> CutCornerRectangle {
        var copy = self
        copy.insetAmount += amount
        return copy
    }
}

struct TechBackground: View {
    @ObservedObject private var appearance = AppAppearanceSettings.shared

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [AppTheme.techBackgroundTop, AppTheme.pageBackground, AppTheme.techBackgroundBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            switch appearance.wallpaperMode {
            case .cyberGrid:
                cyberGridLayer
            case .liveAnimated:
                liveAnimatedLayer
            case .customImage:
                if let customImage = appearance.customImage {
                    imageLayer(Image(uiImage: customImage))
                } else {
                    cyberGridLayer
                }
            case .assetImage:
                imageLayer(Image("Background"))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func imageLayer(_ image: Image) -> some View {
        GeometryReader { geo in
            ZStack {
                image
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                Color.black.opacity(appearance.backgroundDim)
                if appearance.effectiveGlow > 0.1 {
                    RadialGradient(
                        colors: [AppTheme.accent.opacity(0.14 * appearance.effectiveGlow), .clear],
                        center: .topTrailing,
                        startRadius: 0,
                        endRadius: 420
                    )
                }
            }
        }
        .ignoresSafeArea()
    }

    private var cyberGridLayer: some View {
        let glow = appearance.effectiveGlow
        return ZStack {
            if glow > 0.01 {
                RadialGradient(
                    colors: [AppTheme.accent.opacity(0.20 * glow), .clear],
                    center: .topTrailing,
                    startRadius: 0,
                    endRadius: 460
                )
                RadialGradient(
                    colors: [AppTheme.neonViolet.opacity(0.15 * glow), .clear],
                    center: .bottomLeading,
                    startRadius: 0,
                    endRadius: 420
                )
            }
            Canvas { context, size in
                let step: CGFloat = appearance.effectPreset == .low ? 48 : 32
                var grid = Path()
                for x in stride(from: CGFloat(0), through: size.width, by: step) {
                    grid.move(to: CGPoint(x: x, y: 0))
                    grid.addLine(to: CGPoint(x: x, y: size.height))
                }
                for y in stride(from: CGFloat(0), through: size.height, by: step) {
                    grid.move(to: CGPoint(x: 0, y: y))
                    grid.addLine(to: CGPoint(x: size.width, y: y))
                }
                context.stroke(grid, with: .color(AppTheme.accent.opacity(0.025 + 0.03 * glow)), lineWidth: 0.5)

                if appearance.allowsScanlines {
                    var scanlines = Path()
                    for y in stride(from: CGFloat(0), through: size.height, by: 6) {
                        scanlines.move(to: CGPoint(x: 0, y: y))
                        scanlines.addLine(to: CGPoint(x: size.width, y: y))
                    }
                    context.stroke(scanlines, with: .color(Color.white.opacity(0.015 * glow)), lineWidth: 0.5)
                }

                var rail = Path()
                rail.move(to: CGPoint(x: size.width * 0.68, y: 0))
                rail.addLine(to: CGPoint(x: size.width, y: size.width * 0.32))
                rail.move(to: CGPoint(x: 0, y: size.height * 0.72))
                rail.addLine(to: CGPoint(x: size.width * 0.28, y: size.height))
                context.stroke(rail, with: .color(AppTheme.accent.opacity(0.08 + 0.10 * glow)), lineWidth: 1)

                let nodePoints = [
                    CGPoint(x: size.width * 0.68, y: 0),
                    CGPoint(x: size.width * 0.84, y: size.width * 0.16),
                    CGPoint(x: size.width * 0.28, y: size.height * 0.96)
                ]
                for pt in nodePoints {
                    let dot = Path(ellipseIn: CGRect(x: pt.x - 2.5, y: pt.y - 2.5, width: 5, height: 5))
                    context.fill(dot, with: .color(AppTheme.neonIce.opacity(0.25 + 0.30 * glow)))
                }
            }
        }
    }

    private var liveAnimatedLayer: some View {
        let paused = !appearance.allowsAnimations
        return TimelineView(.animation(minimumInterval: appearance.liveFrameInterval, paused: paused)) { timeline in
            let t = paused ? 0.0 : timeline.date.timeIntervalSinceReferenceDate
            let glow = max(0.2, appearance.effectiveGlow)
            let density = appearance.densityScale
            let style = appearance.liveWallpaperStyle

            ZStack {
                cyberGridLayer
                Canvas { context, size in
                    switch style {
                    case .neuralPulse:
                        let nodeCount = max(8, Int(22 * density))
                        var nodes: [CGPoint] = []
                        nodes.reserveCapacity(nodeCount)
                        for i in 0..<nodeCount {
                            let fi = Double(i)
                            let x = size.width * (0.1 + 0.8 * (0.5 + 0.5 * sin(t * (0.28 + fi * 0.017) + fi * 1.3)))
                            let y = size.height * (0.08 + 0.84 * (0.5 + 0.5 * cos(t * (0.22 + fi * 0.013) + fi * 2.1)))
                            nodes.append(CGPoint(x: x, y: y))
                        }
                        var links = Path()
                        for i in 0..<nodes.count {
                            for j in (i + 1)..<nodes.count {
                                let dx = nodes[i].x - nodes[j].x
                                let dy = nodes[i].y - nodes[j].y
                                if (dx * dx + dy * dy) < 18000 {
                                    links.move(to: nodes[i])
                                    links.addLine(to: nodes[j])
                                }
                            }
                        }
                        context.stroke(links, with: .color(AppTheme.accent.opacity(0.22 * glow)), lineWidth: 0.9)
                        for pt in nodes {
                            let dot = Path(ellipseIn: CGRect(x: pt.x - 2.5, y: pt.y - 2.5, width: 5, height: 5))
                            context.fill(dot, with: .color(AppTheme.neonIce.opacity(0.65 * glow)))
                        }

                    case .matrixRain:
                        let cols = max(10, Int(26 * density))
                        let colWidth = size.width / CGFloat(cols)
                        for c in 0..<cols {
                            let fc = Double(c)
                            let speed = 55.0 + (fc.truncatingRemainder(dividingBy: 5.0)) * 22.0
                            let yHead = CGFloat((t * speed + fc * 73.0).truncatingRemainder(dividingBy: Double(size.height + 160))) - 80
                            let x = CGFloat(c) * colWidth + colWidth * 0.5
                            let trailRect = CGRect(x: x - 1, y: yHead - 64, width: 2, height: 64)
                            context.fill(
                                Path(trailRect),
                                with: .linearGradient(
                                    Gradient(colors: [.clear, AppTheme.accent.opacity(0.45 * glow), AppTheme.neonIce.opacity(0.85 * glow)]),
                                    startPoint: CGPoint(x: x, y: yHead - 64),
                                    endPoint: CGPoint(x: x, y: yHead)
                                )
                            )
                            let headDot = Path(ellipseIn: CGRect(x: x - 2, y: yHead - 2, width: 4, height: 4))
                            context.fill(headDot, with: .color(AppTheme.neonIce.opacity(0.9 * glow)))
                        }

                    case .oceanWave:
                        let waveCount = max(2, Int(4 * density))
                        for w in 0..<waveCount {
                            let fw = Double(w)
                            var path = Path()
                            let baseY = size.height * (0.28 + 0.16 * fw)
                            path.move(to: CGPoint(x: 0, y: baseY))
                            for x in stride(from: CGFloat(0), through: size.width, by: 16) {
                                let nx = Double(x / max(1, size.width))
                                let y = baseY + CGFloat(sin(nx * .pi * 2.5 + t * (0.9 + fw * 0.25) + fw) * (18.0 + fw * 6.0))
                                path.addLine(to: CGPoint(x: x, y: y))
                            }
                            context.stroke(
                                path,
                                with: .color((w % 2 == 0 ? AppTheme.accent : AppTheme.neonIce).opacity(0.28 * glow)),
                                lineWidth: 1.5
                            )
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Neon Card Style

private struct TechCardStyle: ViewModifier {
    @ObservedObject private var appearance = AppAppearanceSettings.shared
    var glowColor: Color = AppTheme.neonCyan
    var glowOpacity: Double = 0.14

    func body(content: Content) -> some View {
        let glow = appearance.effectiveGlow
        content
            .background(AppTheme.techCardFill, in: CutCornerRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                CutCornerRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                glowColor.opacity(0.25 + 0.35 * glow),
                                glowColor.opacity(0.10 + 0.08 * glow),
                                glowColor.opacity(0.25 + 0.30 * glow),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .overlay(alignment: .topLeading) {
                HStack(spacing: 3) {
                    Rectangle().fill(glowColor).frame(width: 24, height: 2)
                    Circle().fill(AppTheme.neonIce).frame(width: 3, height: 3)
                }
                .padding(.leading, 18)
            }
            .overlay(alignment: .bottomTrailing) {
                Rectangle().fill(glowColor.opacity(0.65)).frame(width: 18, height: 2).padding(.trailing, 18)
            }
            .shadow(color: glow > 0.05 ? glowColor.opacity(glowOpacity * glow) : .clear, radius: glow > 0.05 ? 10 * glow : 0, y: 2)
    }
}

extension View {
    func techCard(glow: Color = AppTheme.neonCyan, opacity: Double = 0.12) -> some View {
        modifier(TechCardStyle(glowColor: glow, glowOpacity: opacity))
    }
}

// MARK: - Toast

struct ToastMessage: Identifiable, Equatable {
    let id = UUID()
    var text: String
}

/// A brief, self-dismissing confirmation pill shown after a successful toggle.
private struct ToastOverlay: ViewModifier {
    @Binding var toast: ToastMessage?

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let toast {
                    HStack(spacing: 9) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(AppTheme.neonLime)
                        Text(toast.text)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(.ultraThinMaterial, in: CutCornerRectangle(cornerRadius: 5))
                    .overlay(
                        CutCornerRectangle(cornerRadius: 5).strokeBorder(AppTheme.neonCyan.opacity(0.55), lineWidth: 1)
                    )
                    .shadow(color: AppTheme.neonCyan.opacity(0.35), radius: 20, y: 6)
                    .padding(.horizontal, 24)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .id(toast.id)
                    .task(id: toast.id) {
                        try? await Task.sleep(nanoseconds: 2_200_000_000)
                        if self.toast?.id == toast.id {
                            self.toast = nil
                        }
                    }
                }
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.78), value: toast)
    }
}

extension View {
    func toast(_ message: Binding<ToastMessage?>) -> some View {
        modifier(ToastOverlay(toast: message))
    }
}

// MARK: - Pulsing Dot

/// A small dot that pulses in size and opacity, used as a "live / syncing" indicator.
///
/// Performance: kept lightweight — only the outer halo animates, the inner
/// dot stays static. Animation runs at 3.2s/cycle so frames between cycles
/// are cheap, and only mutates when reduce-motion is off.
struct PulsingDot: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var appearance = AppAppearanceSettings.shared
    var color: Color = AppTheme.neonLime
    var size: CGFloat = 8

    @State private var pulse: Double = 0

    var body: some View {
        let shouldAnimate = !reduceMotion && appearance.allowsAnimations
        ZStack {
            Circle()
                .fill(color.opacity(0.28))
                .frame(width: size * 2.0, height: size * 2.0)
                .scaleEffect(shouldAnimate ? CGFloat(1.0 + pulse * 0.35) : 1.0)
                .opacity(shouldAnimate ? (0.45 - pulse * 0.30) : 0.30)
            Circle()
                .fill(color)
                .frame(width: size, height: size)
                .shadow(color: appearance.effectiveGlow > 0.05 ? color.opacity(0.8 * appearance.effectiveGlow) : .clear, radius: 4 * appearance.effectiveGlow)
        }
        .onAppear {
            guard shouldAnimate else { return }
            withAnimation(.easeOut(duration: 3.2).repeatForever(autoreverses: false)) {
                pulse = 1.0
            }
        }
    }
}

// MARK: - Neon Readout (HUD caps text)

/// Occasional subtitle text styled in monospaced neon caps — like a HUD readout.
struct NeonReadout: View {
    let text: String
    var tint: Color = AppTheme.neonCyan

    var body: some View {
        Text(text)
            .font(.caption2.weight(.bold))
            .tracking(1.6)
            .textCase(.uppercase)
            .foregroundStyle(tint)
            .shadow(color: tint.opacity(0.6), radius: 4)
    }
}

// MARK: - Neon Shimmer Bar

/// Thay thế dòng text "X replacement rules" — đếm số lượng rule bằng một thanh
/// mỏng có ánh sáng neon lướt qua liên tục.
struct NeonShimmerBar: View {
    let count: Int
    var tint: Color = AppTheme.neonCyan
    @State private var phase: CGFloat = -0.5

    /// Timer 250ms thay vì 50ms - giảm CPU usage.
    private let timer = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()

    private var width: CGFloat {
        let base: CGFloat = 28
        let extra = CGFloat(min(count, 12)) * 6.5
        return min(base + extra, 110)
    }

    var body: some View {
        ZStack(alignment: .leading) {
            CutCornerRectangle(cornerRadius: 2, style: .continuous)
                .fill(tint.opacity(0.10))
                .frame(width: width, height: 4)

            CutCornerRectangle(cornerRadius: 2, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [tint.opacity(0.0), tint.opacity(0.95), tint.opacity(0.0)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: width * 0.55, height: 4)
                .offset(x: phase * width)
                .shadow(color: tint.opacity(0.85), radius: 6)

            Circle()
                .fill(tint)
                .frame(width: 4, height: 4)
                .offset(x: phase * width + (width * 0.275))
                .shadow(color: tint, radius: 4)
        }
        .frame(width: width, height: 4)
        .onReceive(timer) { _ in
            phase += 0.02
            if phase > 1.5 { phase = -0.5 }
        }
        .accessibilityLabel(Text("\(count) replacement rules"))
    }
}

// MARK: - Patch Icon Catalog

/// Chọn ngẫu nhiên icon SF Symbol cho một patch dựa vào id ổn định của nó.
/// Mỗi lần build server trả về nhiều patch, mỗi row sẽ hiện một icon khác
/// nhau nhưng cố định theo id (không bị đổi khi redraw).
enum PatchIconCatalog {
    static let symbols: [String] = [
        "bolt.fill",
        "sparkles",
        "wand.and.stars",
        "shield.lefthalf.filled",
        "cpu.fill",
        "bolt.shield.fill",
        "scope",
        "target",
        "diamond.fill",
        "hexagon.fill",
        "atom",
        "rays",
        "flame.fill",
        "snowflake",
        "burst.fill",
        "circle.hexagongrid.fill",
        "bolt.horizontal.fill",
        "gamecontroller.fill",
        "trophy.fill",
        "star.fill",
        "shield.fill",
        "bolt.ring.closed",
        "ladybug.fill",
        "cross.case.fill",
    ]

    /// Hash id của patch thành index ổn định → icon cố định.
    static func symbol(for id: UUID) -> String {
        let bytes = id.uuidString.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }
        let idx = abs(bytes) % symbols.count
        return symbols[idx]
    }
}

// MARK: - Neon Toggle

/// A bespoke neon toggle styled for the cyberpunk theme. The track is a translucent neon capsule
/// that fills with a cyan→magenta gradient when on, and a dim grey when off. The knob is a small
/// glowing disc.
struct NeonToggleStyle: ToggleStyle {
    var onColor: Color = AppTheme.neonCyan
    var offColor: Color = Color.white.opacity(0.18)

    func makeBody(configuration: Configuration) -> some View {
        Button {
            withAnimation(.easeOut(duration: 0.16)) { configuration.isOn.toggle() }
        } label: {
            ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                CutCornerRectangle(cornerRadius: 5)
                    .fill(configuration.isOn ? onColor.opacity(0.20) : offColor.opacity(0.4))
                    .overlay(CutCornerRectangle(cornerRadius: 5)
                        .strokeBorder(configuration.isOn ? onColor : offColor, lineWidth: 1))
                CutCornerRectangle(cornerRadius: 2)
                    .fill(configuration.isOn ? onColor : Color.white.opacity(0.5))
                    .frame(width: 18, height: 18)
                    .overlay {
                        Image(systemName: configuration.isOn ? "checkmark" : "minus")
                            .font(.system(size: 9, weight: .black))
                            .foregroundStyle(AppTheme.pageBackground)
                    }
                    .padding(4)
            }
            .frame(width: 48, height: 26)
            .frame(minWidth: 48, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
                .toggleStyle(SwitchToggleStyle())
        }
    }
}

extension View {
    /// Convenience to apply the cyberpunk neon style with a chosen accent color on a Toggle.
    /// Placed on `View` rather than `Toggle` because `.labelsHidden()` returns `some View`,
    /// so the call site no longer has a concrete `Toggle` to dispatch to.
    func neonToggleTint(_ color: Color = AppTheme.neonCyan) -> some View {
        self.toggleStyle(NeonToggleStyle(onColor: color))
    }
}

// MARK: - AppNew minimal UI primitives (kept from original AppNew DesignSystem)

struct AppRowIcon: View {
    let systemName: String
    var tint: Color = AppTheme.accent
    var symbolSize: CGFloat = AppTheme.rowIconSize
    var frameSize: CGFloat = AppTheme.rowIconFrame

    var body: some View {
        ZStack {
            CutCornerRectangle(cornerRadius: 7, style: .continuous)
                .fill(tint.opacity(0.12))
            Image(systemName: systemName)
                .font(.system(size: symbolSize, weight: .medium))
                .foregroundStyle(tint)
        }
        .frame(width: frameSize, height: frameSize)
        .accessibilityHidden(true)
    }
}

struct AppSearchField: View {
    @Binding var text: String
    let prompt: String
    let clearLabel: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            TextField(prompt, text: $text)
                .font(.body)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(clearLabel)
            }
        }
        .padding(.horizontal, 11)
        .frame(minHeight: 36)
        .background(
            Color(uiColor: .secondarySystemFill),
            in: CutCornerRectangle(cornerRadius: 10, style: .continuous)
        )
        .padding(.horizontal, AppTheme.pageInset)
        .padding(.vertical, 8)
        .background(.bar)
    }
}

struct AppLogo: View {
    var size: CGFloat = 44
    var body: some View {
        ZStack {
            CutCornerRectangle(cornerRadius: size * 0.22)
                .fill(
                    LinearGradient(
                        colors: [AppTheme.techBackgroundTop, AppTheme.consoleBackground],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            CutCornerRectangle(cornerRadius: size * 0.22)
                .strokeBorder(
                    LinearGradient(
                        colors: [AppTheme.neonIce, AppTheme.accent, AppTheme.neonViolet],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: max(1.2, size * 0.04)
                )
            Image(systemName: "cpu.fill")
                .font(.system(size: size * 0.46, weight: .bold))
                .foregroundStyle(
                    LinearGradient(
                        colors: [AppTheme.neonIce, AppTheme.accent],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .shadow(color: AppTheme.accent.opacity(0.75), radius: size * 0.12)
        }
        .frame(width: size, height: size)
        .shadow(color: AppTheme.accent.opacity(0.35), radius: size * 0.18)
        .accessibilityHidden(true)
    }
}

// MARK: - Color hex helper
// `Color(hex:)` đã được khai báo ở GamesHomeView.swift (line 290), không để tránh
// "invalid redeclaration" error.

// Shared backdrop for NavigationStack, forms, lists and sheets.
extension View {
    func appBackground() -> some View {
        self.background { TechBackground() }
    }
}
