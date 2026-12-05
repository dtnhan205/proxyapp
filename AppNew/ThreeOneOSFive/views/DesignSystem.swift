import SwiftUI

// ZUBI AIM — Graphite / Volt. Shared by every app screen.
enum AppTheme {
    static let accent = Color(red: 0.82, green: 0.96, blue: 0.22)
    static let pageBackground = Color(red: 0.047, green: 0.055, blue: 0.063)
    static let consoleBackground = Color(red: 0.075, green: 0.086, blue: 0.094)
    static let pageInset: CGFloat = 16
    static let rowIconSize: CGFloat = 17
    static let rowIconFrame: CGFloat = 28
    static let fileRowIconSize: CGFloat = 17
    static let fileRowIconFrame: CGFloat = 30
    static let fileRowHeight: CGFloat = 60
    static let appIconSize: CGFloat = 32
    static let emptyIconSize: CGFloat = 30
    static let selectionIconSize: CGFloat = 18
    // Legacy token names remain so existing feature views share the new palette.
    static let neonCyan = accent
    static let neonIce = Color(red: 0.93, green: 1.00, blue: 0.69)
    static let neonMagenta = Color(red: 0.37, green: 0.76, blue: 0.72)
    static let neonLime = Color(red: 0.56, green: 0.85, blue: 0.48)
    static let neonAmber = Color(red: 0.95, green: 0.75, blue: 0.32)
    static let neonViolet = Color(red: 0.63, green: 0.68, blue: 0.78)
    static let neonRed = Color(red: 1.00, green: 0.37, blue: 0.34)
    static let techBackgroundTop = pageBackground
    static let techBackgroundMid = Color(red: 0.063, green: 0.071, blue: 0.078)
    static let techBackgroundBottom = Color(red: 0.031, green: 0.039, blue: 0.043)
    static let techGlow = accent
    static let techCardFill = Color(red: 0.082, green: 0.094, blue: 0.102)
    static let techCardStroke = Color.white.opacity(0.14)
    static let rowPalette: [Color] = [neonCyan, neonMagenta, neonIce, neonAmber, neonViolet]
    static func rowColor(_ index: Int) -> Color { rowPalette[abs(index % rowPalette.count)] }
}

/// A true chamfered rectangle. The initializer matches the old shape so the
/// same geometry works for fills, clipping, hit targets, and inset borders.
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

/// Original Z monogram; shared by the menu, loading state, and activation view.
struct ZubiMark: Shape {
    func path(in rect: CGRect) -> Path {
        let pts: [(CGFloat, CGFloat)] = [
            (0.18, 0.18), (0.84, 0.18), (0.84, 0.32), (0.46, 0.65),
            (0.84, 0.65), (0.84, 0.82), (0.16, 0.82), (0.16, 0.68),
            (0.55, 0.35), (0.18, 0.35)
        ]
        var p = Path()
        for (i, pt) in pts.enumerated() {
            let point = CGPoint(x: rect.minX + pt.0 * rect.width, y: rect.minY + pt.1 * rect.height)
            if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
        }
        p.closeSubpath()
        return p
    }
}

struct TechBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [AppTheme.pageBackground, AppTheme.techBackgroundBottom],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Canvas { context, size in
                var grid = Path()
                for x in stride(from: CGFloat(0), through: size.width, by: 36) {
                    grid.move(to: CGPoint(x: x, y: 0))
                    grid.addLine(to: CGPoint(x: x, y: size.height))
                }
                for y in stride(from: CGFloat(0), through: size.height, by: 36) {
                    grid.move(to: CGPoint(x: 0, y: y))
                    grid.addLine(to: CGPoint(x: size.width, y: y))
                }
                context.stroke(grid, with: .color(.white.opacity(0.025)), lineWidth: 0.5)
                var rail = Path()
                rail.move(to: CGPoint(x: size.width * 0.70, y: 0))
                rail.addLine(to: CGPoint(x: size.width, y: size.width * 0.30))
                context.stroke(rail, with: .color(AppTheme.accent.opacity(0.12)), lineWidth: 1)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Neon Card Style

private struct TechCardStyle: ViewModifier {
    var glowColor: Color = AppTheme.neonCyan
    var glowOpacity: Double = 0.12

    func body(content: Content) -> some View {
        content
            .background(AppTheme.techCardFill, in: CutCornerRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                CutCornerRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                glowColor.opacity(0.45),
                                glowColor.opacity(0.18),
                                glowColor.opacity(0.45),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .overlay(alignment: .topLeading) {
                Rectangle().fill(glowColor).frame(width: 32, height: 2).padding(.leading, 18)
            }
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
                    .background(.ultraThinMaterial, in: CutCornerRectangle(cornerRadius: 4))
                    .overlay(
                        CutCornerRectangle(cornerRadius: 4).strokeBorder(AppTheme.neonCyan.opacity(0.55), lineWidth: 1)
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
    var color: Color = AppTheme.neonLime
    var size: CGFloat = 8

    @State private var pulse: Double = 0

    var body: some View {
        ZStack {
            CutCornerRectangle(cornerRadius: 4)
                .fill(color.opacity(0.28))
                .frame(width: size * 2.0, height: size * 2.0)
                .scaleEffect(reduceMotion ? 1.0 : CGFloat(1.0 + pulse * 0.35))
                .opacity(reduceMotion ? 0.30 : (0.45 - pulse * 0.30))
            CutCornerRectangle(cornerRadius: 4)
                .fill(color)
                .frame(width: size, height: size)
                .shadow(color: color.opacity(0.8), radius: 4)
        }
        .onAppear {
            guard !reduceMotion else { return }
            // Slowed from 2.2s → 3.2s; reduced scale amplitude from 0.6 → 0.35
            // and opacity swing from 0.45 → 0.30. Cuts per-frame work roughly
            // in half without losing the "live" feel.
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

            CutCornerRectangle(cornerRadius: 4)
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
        Image("ZubiLogo")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .clipShape(CutCornerRectangle(cornerRadius: size * 0.12))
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
