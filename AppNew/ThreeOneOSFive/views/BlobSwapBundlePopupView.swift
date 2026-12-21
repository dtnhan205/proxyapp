import SwiftUI
import UIKit

/// Popup nổi cảnh báo khi cơ chế dự phòng `hotd0g (BlobSwap)` cần chạy
/// nhưng Bundle ID của app chưa được đổi khớp với Bundle ID chứng chỉ.
struct BlobSwapBundlePopupView: View {
    let info: HotdogBundleMismatchInfo
    let onDismiss: () -> Void
    let onRetryHotdog: () -> Void

    @Environment(\.appLanguage) private var language
    @State private var copied = false

    private var isVietnamese: Bool {
        language == .vietnamese
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.68)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    ZStack {
                        CutCornerRectangle(cornerRadius: 8, style: .continuous)
                            .fill(AppTheme.neonAmber.opacity(0.16))
                            .frame(width: 34, height: 34)
                            .overlay(
                                CutCornerRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(AppTheme.neonAmber.opacity(0.75), lineWidth: 1)
                            )
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(AppTheme.neonAmber)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(isVietnamese ? "CẦN ĐỔI BUNDLE ID (HOTD0G)" : "BUNDLE ID CHANGE REQUIRED (HOTD0G)")
                            .font(.system(size: 12, weight: .black, design: .monospaced))
                            .tracking(0.8)
                            .foregroundStyle(AppTheme.neonAmber)
                        if !info.teamName.isEmpty {
                            Text(info.teamName)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer(minLength: 4)

                    Button(action: onDismiss) {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.secondary)
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                }

                Text(isVietnamese
                     ? "Cách chính không khả dụng trên máy này nên app đang chuyển sang dự phòng hotd0g (BlobSwap). Tuy nhiên Bundle ID hiện tại chưa khớp với Bundle ID chứng chỉ."
                     : "Primary methods are unavailable on this device, so the app switched to hotd0g (BlobSwap) fallback. Your current Bundle ID does not match the signing certificate.")
                    .font(.footnote)
                    .foregroundStyle(Color.white.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: 8) {
                    bundleInfoRow(
                        label: isVietnamese ? "Bundle ID hiện tại:" : "Current Bundle ID:",
                        value: info.currentBundleID,
                        tint: AppTheme.neonMagenta
                    )

                    Divider().background(Color.white.opacity(0.12))

                    VStack(alignment: .leading, spacing: 4) {
                        Text(isVietnamese ? "Bundle ID chứng chỉ cần đổi:" : "Required Certificate Bundle ID:")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppTheme.neonCyan)

                        HStack(spacing: 8) {
                            Text(info.recommendedBundleID)
                                .font(.system(size: 13, weight: .bold, design: .monospaced))
                                .foregroundStyle(AppTheme.neonIce)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .textSelection(.enabled)

                            Spacer(minLength: 6)

                            Button {
                                UIPasteboard.general.string = info.recommendedBundleID
                                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    copied = true
                                }
                                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        copied = false
                                    }
                                }
                            } label: {
                                Label(
                                    copied
                                        ? (isVietnamese ? "Đã chép" : "Copied")
                                        : (isVietnamese ? "Sao chép" : "Copy"),
                                    systemImage: copied ? "checkmark" : "doc.on.doc"
                                )
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Color.black)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    (copied ? AppTheme.neonLime : AppTheme.neonCyan),
                                    in: CutCornerRectangle(cornerRadius: 7, style: .continuous)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if !info.hasSiriEntitlement {
                        Text(isVietnamese
                             ? "Lưu ý: Chứng chỉ cũng cần có quyền Siri (com.apple.developer.siri) khi ký trong ESign/KSign."
                             : "Note: Your signing certificate also needs com.apple.developer.siri entitlement in ESign/KSign.")
                            .font(.caption2)
                            .foregroundStyle(AppTheme.neonAmber)
                    }
                }
                .padding(12)
                .background(Color.black.opacity(0.45), in: CutCornerRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    CutCornerRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(AppTheme.neonCyan.opacity(0.28), lineWidth: 1)
                )

                Text(isVietnamese
                     ? "Hướng dẫn: Bấm Sao chép -> mở ESign/KSign sửa Bundle ID khi ký IPA -> cài lại và mở app."
                     : "Steps: Tap Copy -> edit Bundle ID in ESign/KSign when signing the IPA -> reinstall and launch.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 10) {
                    Button(action: onDismiss) {
                        Text(isVietnamese ? "Đóng" : "Dismiss")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color.white.opacity(0.08), in: CutCornerRectangle(cornerRadius: 9, style: .continuous))
                            .overlay(
                                CutCornerRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)

                    Button {
                        UIPasteboard.general.string = info.recommendedBundleID
                        copied = true
                        onRetryHotdog()
                    } label: {
                        Text(isVietnamese ? "Chép & Thử lại" : "Copy & Retry")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Color.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(AppTheme.neonCyan, in: CutCornerRectangle(cornerRadius: 9, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(18)
            .frame(maxWidth: 380)
            .background(
                CutCornerRectangle(cornerRadius: 16, style: .continuous)
                    .fill(AppTheme.techBackgroundTop.opacity(0.96))
                    .overlay(
                        CutCornerRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [AppTheme.neonAmber.opacity(0.9), AppTheme.neonCyan.opacity(0.55)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1.2
                            )
                    )
            )
            .shadow(color: AppTheme.neonCyan.opacity(0.28), radius: 22)
            .padding(.horizontal, 20)
        }
        .transition(.opacity.combined(with: .scale(scale: 0.95)))
        .zIndex(999)
    }

    private func bundleInfoRow(label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value.isEmpty ? "(none)" : value)
                .font(.caption.monospaced())
                .foregroundStyle(tint)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }
}
