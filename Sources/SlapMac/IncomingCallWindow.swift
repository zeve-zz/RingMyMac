import AppKit

final class IncomingCallWindow: NSWindowController {
    var onAccept: (() -> Void)?
    var onDecline: (() -> Void)?
    var onTimeout: (() -> Void)?

    private let callerLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private var ringTimer: Timer?

    init(callerName: String = "Mom", subtitle: String = "FaceTime Audio") {
        let window = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: 130),
            styleMask: [.nonactivatingPanel, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        window.isFloatingPanel = true
        window.level = .statusBar
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.isMovableByWindowBackground = true
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden

        super.init(window: window)
        callerLabel.stringValue = callerName
        subtitleLabel.stringValue = subtitle
        setupUI()
        positionTopRight()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func setupUI() {
        guard let contentView = window?.contentView else { return }

        // Dark blurred background
        let blur = NSVisualEffectView()
        blur.material = .hudWindow
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.wantsLayer = true
        blur.layer?.cornerRadius = 18
        blur.layer?.masksToBounds = true
        blur.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(blur)
        NSLayoutConstraint.activate([
            blur.topAnchor.constraint(equalTo: contentView.topAnchor),
            blur.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            blur.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            blur.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
        ])

        // Main horizontal stack: icon | text+buttons
        let mainStack = NSStackView()
        mainStack.orientation = .horizontal
        mainStack.alignment = .centerY
        mainStack.spacing = 12
        mainStack.translatesAutoresizingMaskIntoConstraints = false
        blur.addSubview(mainStack)
        NSLayoutConstraint.activate([
            mainStack.topAnchor.constraint(equalTo: blur.topAnchor, constant: 16),
            mainStack.leadingAnchor.constraint(equalTo: blur.leadingAnchor, constant: 16),
            mainStack.trailingAnchor.constraint(equalTo: blur.trailingAnchor, constant: -16),
            mainStack.bottomAnchor.constraint(equalTo: blur.bottomAnchor, constant: -16),
        ])

        // Caller avatar (circle with initials)
        let avatar = NSView()
        avatar.wantsLayer = true
        avatar.layer?.backgroundColor = NSColor.systemGray.cgColor
        avatar.layer?.cornerRadius = 24
        avatar.translatesAutoresizingMaskIntoConstraints = false
        avatar.widthAnchor.constraint(equalToConstant: 48).isActive = true
        avatar.heightAnchor.constraint(equalToConstant: 48).isActive = true

        let initialsLabel = NSTextField(labelWithString: String(callerLabel.stringValue.prefix(1)).uppercased())
        initialsLabel.font = .systemFont(ofSize: 22, weight: .medium)
        initialsLabel.textColor = .white
        initialsLabel.alignment = .center
        initialsLabel.translatesAutoresizingMaskIntoConstraints = false
        avatar.addSubview(initialsLabel)
        NSLayoutConstraint.activate([
            initialsLabel.centerXAnchor.constraint(equalTo: avatar.centerXAnchor),
            initialsLabel.centerYAnchor.constraint(equalTo: avatar.centerYAnchor),
        ])

        mainStack.addArrangedSubview(avatar)

        // Right side: text + buttons
        let rightStack = NSStackView()
        rightStack.orientation = .vertical
        rightStack.alignment = .leading
        rightStack.spacing = 4

        // Caller name
        callerLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        callerLabel.textColor = .white
        rightStack.addArrangedSubview(callerLabel)

        // Subtitle
        subtitleLabel.font = .systemFont(ofSize: 12, weight: .regular)
        subtitleLabel.textColor = NSColor.white.withAlphaComponent(0.7)
        rightStack.addArrangedSubview(subtitleLabel)

        // Spacer
        let spacer = NSView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.heightAnchor.constraint(equalToConstant: 6).isActive = true
        rightStack.addArrangedSubview(spacer)

        // Buttons
        let buttonStack = NSStackView()
        buttonStack.orientation = .horizontal
        buttonStack.spacing = 10

        let declineBtn = makeButton(title: "Decline", color: .systemRed, action: #selector(declinePressed))
        let acceptBtn = makeButton(title: "Accept", color: .systemGreen, action: #selector(acceptPressed))

        buttonStack.addArrangedSubview(declineBtn)
        buttonStack.addArrangedSubview(acceptBtn)
        rightStack.addArrangedSubview(buttonStack)

        mainStack.addArrangedSubview(rightStack)
    }

    private func makeButton(title: String, color: NSColor, action: Selector) -> NSButton {
        let btn = NSButton(title: title, target: self, action: action)
        btn.bezelStyle = .rounded
        btn.wantsLayer = true
        btn.layer?.cornerRadius = 12
        btn.layer?.masksToBounds = true
        btn.contentTintColor = .white
        btn.isBordered = false
        btn.layer?.backgroundColor = color.cgColor
        btn.font = .systemFont(ofSize: 13, weight: .medium)
        btn.translatesAutoresizingMaskIntoConstraints = false
        btn.widthAnchor.constraint(equalToConstant: 80).isActive = true
        btn.heightAnchor.constraint(equalToConstant: 28).isActive = true
        return btn
    }

    private func positionTopRight() {
        guard let screen = NSScreen.main else { return }
        let screenFrame = screen.visibleFrame
        let x = screenFrame.maxX - 340 - 16
        let y = screenFrame.maxY - 130 - 8
        window?.setFrameOrigin(NSPoint(x: x, y: y))
    }

    func show(ringDuration: Double = 30) {
        showWindow(nil)
        window?.orderFrontRegardless()

        // Slide in from right
        guard let window = window else { return }
        let finalFrame = window.frame
        var startFrame = finalFrame
        startFrame.origin.x += 350
        window.setFrame(startFrame, display: false)
        window.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.3
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            window.animator().setFrame(finalFrame, display: true)
        }

        // Auto-dismiss after ring duration
        ringTimer = Timer.scheduledTimer(withTimeInterval: ringDuration, repeats: false) { [weak self] _ in
            self?.onTimeout?()
            self?.dismiss()
        }
    }

    func dismiss() {
        ringTimer?.invalidate()
        ringTimer = nil
        guard let window = window else { return }
        var endFrame = window.frame
        endFrame.origin.x += 350
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.25
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            window.animator().setFrame(endFrame, display: true)
        }, completionHandler: { [weak self] in
            self?.close()
        })
    }

    @objc private func declinePressed() {
        onDecline?()
        dismiss()
    }

    @objc private func acceptPressed() {
        onAccept?()
        dismiss()
    }
}
