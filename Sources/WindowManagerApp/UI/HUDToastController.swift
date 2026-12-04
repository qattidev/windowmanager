import AppKit
import QuartzCore
import WindowManagerCore

@MainActor
public final class HUDToastController: HUDPresenting {
    private static let dismissDelay: TimeInterval = 1.4
    private static let verticalOffsetAboveDock: CGFloat = 80.0
    private static let horizontalPadding: CGFloat = 20.0
    private static let verticalPadding: CGFloat = 12.0
    private static let minWidth: CGFloat = 180.0

    private let panel: NSPanel
    private let containerView: NSVisualEffectView
    private let titleLabel: NSTextField
    private let subtitleLabel: NSTextField
    private let stackView: NSStackView
    private var dismissWorkItem: DispatchWorkItem?

    public init() {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 240, height: 52),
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
        effectView.wantsLayer = true
        effectView.layer?.masksToBounds = true
        effectView.layer?.borderWidth = 1.0
        effectView.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.35).cgColor

        let titleField = NSTextField(labelWithString: "")
        titleField.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        titleField.textColor = .labelColor
        titleField.alignment = .center
        titleField.lineBreakMode = .byTruncatingTail

        let subtitleField = NSTextField(labelWithString: "")
        subtitleField.font = NSFont.systemFont(ofSize: 11, weight: .regular)
        subtitleField.textColor = .secondaryLabelColor
        subtitleField.alignment = .center
        subtitleField.lineBreakMode = .byTruncatingTail

        let stack = NSStackView(views: [titleField, subtitleField])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false

        effectView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: effectView.leadingAnchor, constant: Self.horizontalPadding),
            stack.trailingAnchor.constraint(equalTo: effectView.trailingAnchor, constant: -Self.horizontalPadding),
            stack.topAnchor.constraint(equalTo: effectView.topAnchor, constant: Self.verticalPadding),
            stack.bottomAnchor.constraint(equalTo: effectView.bottomAnchor, constant: -Self.verticalPadding)
        ])

        panel.contentView = effectView

        self.panel = panel
        self.containerView = effectView
        self.titleLabel = titleField
        self.subtitleLabel = subtitleField
        self.stackView = stack
    }

    public func showToast(title: String, subtitle: String?) {
        dismissWorkItem?.cancel()

        titleLabel.stringValue = title
        if let subtitle, !subtitle.isEmpty {
            subtitleLabel.stringValue = subtitle
            subtitleLabel.isHidden = false
        } else {
            subtitleLabel.stringValue = ""
            subtitleLabel.isHidden = true
        }

        stackView.layoutSubtreeIfNeeded()
        let contentSize = stackView.fittingSize
        let width = max(Self.minWidth, contentSize.width + Self.horizontalPadding * 2.0)
        let height = max(38.0, contentSize.height + Self.verticalPadding * 2.0)

        containerView.frame = NSRect(x: 0, y: 0, width: width, height: height)
        containerView.layer?.cornerRadius = height / 2.0

        let targetScreen = activeScreen()
        let visibleFrame = targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let originX = (visibleFrame.midX - width / 2.0).rounded()
        let originY = (visibleFrame.minY + Self.verticalOffsetAboveDock).rounded()
        let frame = NSRect(x: originX, y: originY, width: width, height: height)

        panel.setFrame(frame, display: true)
        panel.alphaValue = 0.0
        panel.orderFrontRegardless()

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.14
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1.0
        }

        let workItem = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.dismiss()
            }
        }
        dismissWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.dismissDelay, execute: workItem)
    }

    private func dismiss() {
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.18
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0.0
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                guard let self, self.panel.alphaValue <= 0.01 else { return }
                self.panel.orderOut(nil)
            }
        })
    }

    private func activeScreen() -> NSScreen? {
        let mouseLocation = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouseLocation) }) {
            return screen
        }
        return NSScreen.main ?? NSScreen.screens.first
    }
}
