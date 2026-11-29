import AppKit
import SwiftUI

private struct StatusBannerView: View {
    let message: String
    let showMuteOption: Bool
    let onMute: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "scribble.variable")
                    .foregroundColor(.accentColor)
                    .font(.system(size: 16, weight: .semibold))
                Text(message)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
            if showMuteOption {
                HStack {
                    Spacer()
                    Button(L10n.text("banner.mute"), action: onMute)
                        .buttonStyle(.link)
                        .font(.caption)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(width: 340)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.primary.opacity(0.12), lineWidth: 1)
        )
    }
}

@MainActor
public final class StatusBannerController {
    private var panel: BannerPanel?
    private var autoHideTimer: Timer?

    public init() {}

    public func show(message: String, duration: TimeInterval = 2.6, allowMute: Bool = false, onMute: (() -> Void)? = nil) {
        dismiss()

        let screen = NSScreen.screenContainingPointer ?? NSScreen.main
        let screenFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let bannerSize = NSSize(width: 340, height: allowMute ? 82 : 56)
        let origin = NSPoint(
            x: screenFrame.midX - bannerSize.width / 2.0,
            y: screenFrame.maxY - bannerSize.height - 28
        )

        let bannerPanel = BannerPanel(frame: NSRect(origin: origin, size: bannerSize))
        let view = StatusBannerView(
            message: message,
            showMuteOption: allowMute,
            onMute: { [weak self] in
                onMute?()
                self?.dismiss()
            },
            onDismiss: { [weak self] in
                self?.dismiss()
            }
        )
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(origin: .zero, size: bannerSize)
        bannerPanel.contentView = hosting
        bannerPanel.orderFrontRegardless()
        self.panel = bannerPanel

        autoHideTimer = Timer.scheduledTimer(withTimeInterval: duration, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.dismiss() }
        }
    }

    public func dismiss() {
        autoHideTimer?.invalidate()
        autoHideTimer = nil
        panel?.orderOut(nil)
        panel = nil
    }
}
