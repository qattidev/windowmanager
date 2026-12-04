import AppKit
import QuartzCore
import WindowManagerCore

@MainActor
public final class SnapPreviewOverlayController: OverlayPresenting {
    private static let animationDuration: TimeInterval = 0.10
    private static let cornerRadius: CGFloat = 12.0
    private static let borderWidth: CGFloat = 2.0

    private let panel: NSPanel
    private let visualEffectView: NSVisualEffectView
    private var isVisible = false

    public init() {
        let panel = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.ignoresMouseEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]

        let effectView = NSVisualEffectView(frame: .zero)
        effectView.material = .hudWindow
        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.autoresizingMask = [.width, .height]
        effectView.wantsLayer = true
        effectView.layer?.cornerRadius = Self.cornerRadius
        effectView.layer?.masksToBounds = true
        effectView.layer?.borderWidth = Self.borderWidth
        effectView.layer?.borderColor = NSColor.controlAccentColor
            .withAlphaComponent(0.85)
            .cgColor

        panel.contentView = effectView
        self.panel = panel
        self.visualEffectView = effectView
    }

    public func showPreview(frame: QuartzRect, primaryScreenHeight: Double) {
        let appKitFrame = frame.toAppKit(primaryDisplayHeight: primaryScreenHeight)
        guard appKitFrame.width > 0, appKitFrame.height > 0 else {
            return
        }

        visualEffectView.layer?.borderColor = NSColor.controlAccentColor
            .withAlphaComponent(0.85)
            .cgColor

        if !isVisible {
            panel.setFrame(appKitFrame, display: true)
            panel.alphaValue = 0.0
            panel.orderFrontRegardless()
            isVisible = true

            NSAnimationContext.runAnimationGroup { context in
                context.duration = Self.animationDuration
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().alphaValue = 1.0
            }
            return
        }

        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.animationDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(appKitFrame, display: true)
        }
    }

    public func hidePreview() {
        guard isVisible else { return }
        isVisible = false
        panel.orderOut(nil)
    }
}
