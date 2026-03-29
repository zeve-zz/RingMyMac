import AppKit
import QuartzCore

enum CallType {
    case phone, facetime, teams
    var subtitle: String {
        switch self {
        case .phone: return "From Your iPhone"
        case .facetime: return "FaceTime Audio"
        case .teams: return "Microsoft Teams"
        }
    }
}

final class IncomingCallWindow: NSWindowController {
    var onAccept: (() -> Void)?
    var onDecline: (() -> Void)?
    var onTimeout: (() -> Void)?

    private let callerName: String
    private let callType: CallType
    private var ringTimer: Timer?
    private var callTimer: Timer?
    private var callSeconds = 0
    private var subtitleLabel: NSTextField!

    // All in POINTS (retina pixels ÷ 2)
    private static let W: CGFloat = 349
    private static let H: CGFloat = 105
    private static let WActive: CGFloat = 390
    private static let R: CGFloat = 16
    private static let pad: CGFloat = 12
    private static let padTop: CGFloat = 12
    private static let padBot: CGFloat = 10
    private static let btnDia: CGFloat = 36
    private static let avatarDia: CGFloat = 38
    private static let badgeSz: CGFloat = 16
    private static let bgColor = NSColor(white: 0.18, alpha: 0.92)
    private static let grayC = NSColor(white: 0.32, alpha: 1.0)
    private static let redC = NSColor(red: 0.98, green: 0.23, blue: 0.19, alpha: 1.0)
    private static let greenC = NSColor(red: 0.20, green: 0.78, blue: 0.35, alpha: 1.0)

    init(callerName: String, callType: CallType) {
        self.callerName = callerName
        self.callType = callType
        let w = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: Self.W, height: Self.H),
            styleMask: [.nonactivatingPanel, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        w.isFloatingPanel = true
        w.level = .statusBar
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = true
        w.isMovableByWindowBackground = true
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        super.init(window: w)
        buildIncoming()
        positionTopRight()
    }

    required init?(coder: NSCoder) { fatalError() }

    // MARK: - Incoming

    private func buildIncoming() {
        guard let cv = window?.contentView else { return }
        cv.subviews.forEach { $0.removeFromSuperview() }

        let bg = makeBG(in: cv, width: Self.W, height: Self.H)

        // Row 1: avatar + text
        let avY = Self.H - Self.padTop - Self.avatarDia
        addAvatar(to: bg, x: Self.pad, y: avY)

        let textX = Self.pad + Self.avatarDia + 10
        let nameY = avY + Self.avatarDia - 4 - 16  // near top of avatar
        addLabel(to: bg, text: callerName, x: textX, y: nameY,
                 font: .systemFont(ofSize: 14, weight: .bold), color: .white)

        subtitleLabel = addLabel(to: bg, text: callType.subtitle, x: textX, y: nameY - 15,
                                font: .systemFont(ofSize: 11, weight: .regular),
                                color: NSColor(white: 1.0, alpha: 0.55))

        // Row 2: 4 buttons evenly spaced across full width
        let btnY = Self.padBot
        let icons: [(String, NSColor, Selector?)] = incomingButtonDefs()
        let usableW = Self.W - Self.pad * 2
        let totalBtnW = Self.btnDia * CGFloat(icons.count)
        let gapCount = CGFloat(icons.count - 1)
        let gap = (usableW - totalBtnW) / gapCount

        for (i, def) in icons.enumerated() {
            let x = Self.pad + CGFloat(i) * (Self.btnDia + gap)
            addCircleBtn(to: bg, symbol: def.0, color: def.1, x: x, y: btnY, action: def.2)
        }
    }

    // MARK: - Active

    private func buildActive() {
        guard let cv = window?.contentView else { return }
        cv.subviews.forEach { $0.removeFromSuperview() }

        guard let win = window else { return }
        var f = win.frame
        let dw = Self.WActive - f.width
        f.size.width = Self.WActive
        f.origin.x -= dw
        win.setFrame(f, display: true, animate: true)

        let bg = makeBG(in: cv, width: Self.WActive, height: Self.H)

        let avY = Self.H - Self.padTop - Self.avatarDia
        addAvatar(to: bg, x: Self.pad, y: avY)

        let textX = Self.pad + Self.avatarDia + 10
        let nameY = avY + Self.avatarDia - 4 - 16
        addLabel(to: bg, text: callerName, x: textX, y: nameY,
                 font: .systemFont(ofSize: 14, weight: .bold), color: .white)

        subtitleLabel = addLabel(to: bg, text: "\(callType.subtitle)  -  0:00", x: textX, y: nameY - 15,
                                font: .systemFont(ofSize: 11, weight: .regular),
                                color: NSColor(white: 1.0, alpha: 0.55))

        // Waveform
        let wv = WaveformView(frame: NSRect(x: Self.WActive - Self.pad - 80, y: avY + 8, width: 80, height: 20))
        bg.addSubview(wv)

        // 5 buttons evenly spaced
        let btnY = Self.padBot
        let activeIcons: [(String, NSColor, Selector?)] = [
            ("circle.grid.3x3.fill", Self.grayC, nil),
            ("video.fill", Self.grayC, nil),
            ("mic.slash.fill", Self.grayC, nil),
            ("ellipsis", Self.grayC, nil),
            ("phone.down.fill", Self.redC, #selector(hangupPressed)),
        ]
        let usableW = Self.WActive - Self.pad * 2
        let totalBtnW = Self.btnDia * CGFloat(activeIcons.count)
        let gap = (usableW - totalBtnW) / CGFloat(activeIcons.count - 1)

        for (i, def) in activeIcons.enumerated() {
            let x = Self.pad + CGFloat(i) * (Self.btnDia + gap)
            addCircleBtn(to: bg, symbol: def.0, color: def.1, x: x, y: btnY, action: def.2)
        }

        callSeconds = 0
        callTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.callSeconds += 1
            self.subtitleLabel.stringValue = String(format: "%@  -  %d:%02d",
                self.callType.subtitle, self.callSeconds / 60, self.callSeconds % 60)
        }
    }

    private func incomingButtonDefs() -> [(String, NSColor, Selector?)] {
        let left: [(String, NSColor, Selector?)]
        switch callType {
        case .phone:    left = [("arrowshape.turn.up.left.fill", Self.grayC, nil), ("ellipsis", Self.grayC, nil)]
        case .facetime: left = [("infinity", Self.grayC, nil), ("message.fill", Self.grayC, nil)]
        case .teams:    left = [("ellipsis", Self.grayC, nil), ("message.fill", Self.grayC, nil)]
        }
        return left + [
            ("phone.down.fill", Self.redC, #selector(declinePressed)),
            ("phone.fill", Self.greenC, #selector(acceptPressed)),
        ]
    }

    // MARK: - Background

    private func makeBG(in parent: NSView, width: CGFloat, height: CGFloat) -> NSView {
        let bg = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        bg.wantsLayer = true
        bg.layer?.backgroundColor = Self.bgColor.cgColor
        bg.layer?.cornerRadius = Self.R
        bg.layer?.masksToBounds = true
        bg.autoresizingMask = [.width, .height]
        parent.addSubview(bg)
        return bg
    }

    // MARK: - Avatar

    private func addAvatar(to parent: NSView, x: CGFloat, y: CGFloat) {
        let d = Self.avatarDia
        let circle = NSView(frame: NSRect(x: x, y: y, width: d, height: d))
        circle.wantsLayer = true
        circle.layer?.backgroundColor = NSColor(white: 0.55, alpha: 1.0).cgColor
        circle.layer?.cornerRadius = d / 2
        parent.addSubview(circle)

        let parts = callerName.split(separator: " ")
        let initials = parts.count >= 2
            ? String(parts[0].prefix(1) + parts[1].prefix(1)).uppercased()
            : String(callerName.prefix(1)).uppercased()

        let il = NSTextField(labelWithString: initials)
        il.font = .systemFont(ofSize: 16, weight: .medium)
        il.textColor = .white
        il.alignment = .center
        il.sizeToFit()
        il.frame.origin = NSPoint(x: (d - il.frame.width) / 2, y: (d - il.frame.height) / 2)
        circle.addSubview(il)

        // Badge
        let bs = Self.badgeSz
        let bdg = NSView(frame: NSRect(x: x + d - bs + 3, y: y - 3, width: bs, height: bs))
        bdg.wantsLayer = true
        bdg.layer?.cornerRadius = 4
        parent.addSubview(bdg)

        let iconName: String; let iconSz: CGFloat
        switch callType {
        case .facetime:
            bdg.layer?.backgroundColor = NSColor.systemGreen.cgColor
            iconName = "video.fill"; iconSz = 8
        case .phone:
            bdg.layer?.backgroundColor = NSColor(white: 0.15, alpha: 1.0).cgColor
            iconName = "iphone"; iconSz = 8
        case .teams:
            bdg.layer?.backgroundColor = NSColor(red: 0.4, green: 0.4, blue: 0.85, alpha: 1.0).cgColor
            iconName = "person.2.fill"; iconSz = 7
        }

        let cfg = NSImage.SymbolConfiguration(pointSize: iconSz, weight: .medium)
        if let img = NSImage(systemSymbolName: iconName, accessibilityDescription: nil)?.withSymbolConfiguration(cfg) {
            let iv = NSImageView(image: img)
            iv.contentTintColor = .white
            iv.frame.size = NSSize(width: iconSz + 4, height: iconSz + 4)
            iv.frame.origin = NSPoint(x: (bs - iv.frame.width) / 2, y: (bs - iv.frame.height) / 2)
            bdg.addSubview(iv)
        }
    }

    // MARK: - Helpers

    @discardableResult
    private func addLabel(to parent: NSView, text: String, x: CGFloat, y: CGFloat,
                          font: NSFont, color: NSColor) -> NSTextField {
        let l = NSTextField(labelWithString: text)
        l.font = font
        l.textColor = color
        l.sizeToFit()
        l.frame.origin = NSPoint(x: x, y: y)
        parent.addSubview(l)
        return l
    }

    private func addCircleBtn(to parent: NSView, symbol: String, color: NSColor,
                              x: CGFloat, y: CGFloat, action: Selector?) {
        let s = Self.btnDia
        let v = NSView(frame: NSRect(x: x, y: y, width: s, height: s))
        v.wantsLayer = true
        v.layer?.backgroundColor = color.cgColor
        v.layer?.cornerRadius = s / 2
        parent.addSubview(v)

        let cfg = NSImage.SymbolConfiguration(pointSize: 15, weight: .medium)
        if let img = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(cfg) {
            let iv = NSImageView(image: img)
            iv.contentTintColor = .white
            iv.frame.size = NSSize(width: 20, height: 20)
            iv.frame.origin = NSPoint(x: (s - 20) / 2, y: (s - 20) / 2)
            v.addSubview(iv)
        }

        if let action = action {
            let btn = NSButton(frame: NSRect(x: 0, y: 0, width: s, height: s))
            btn.isBordered = false; btn.isTransparent = true
            btn.target = self; btn.action = action
            v.addSubview(btn)
        }
    }

    // MARK: - Position

    private func positionTopRight() {
        guard let s = NSScreen.main, let w = window else { return }
        let sf = s.visibleFrame
        w.setFrameOrigin(NSPoint(x: sf.maxX - w.frame.width - 8, y: sf.maxY - Self.H - 4))
    }

    // MARK: - Show / Dismiss

    func show(ringDuration: Double = 30) {
        showWindow(nil); window?.orderFrontRegardless()
        guard let w = window else { return }
        let f = w.frame
        var start = f; start.origin.x += f.width + 20
        w.setFrame(start, display: false); w.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { c in
            c.duration = 0.3; c.timingFunction = CAMediaTimingFunction(name: .easeOut)
            w.animator().setFrame(f, display: true)
        }
        ringTimer = Timer.scheduledTimer(withTimeInterval: ringDuration, repeats: false) { [weak self] _ in
            self?.onTimeout?(); self?.dismiss()
        }
    }

    func dismiss() {
        ringTimer?.invalidate(); ringTimer = nil
        callTimer?.invalidate(); callTimer = nil
        guard let w = window else { return }
        var end = w.frame; end.origin.x += end.width + 20
        NSAnimationContext.runAnimationGroup({ c in
            c.duration = 0.25; c.timingFunction = CAMediaTimingFunction(name: .easeIn)
            w.animator().setFrame(end, display: true)
        }, completionHandler: { [weak self] in self?.close() })
    }

    @objc private func declinePressed() { onDecline?(); dismiss() }
    @objc private func acceptPressed() { ringTimer?.invalidate(); ringTimer = nil; onAccept?(); buildActive() }
    @objc private func hangupPressed() { onDecline?(); dismiss() }
}

// MARK: - Waveform

final class WaveformView: NSView {
    private var timer: Timer?
    private var bars: [CGFloat] = (0..<18).map { _ in CGFloat.random(in: 0.15...0.85) }
    override init(frame: NSRect) {
        super.init(frame: frame); wantsLayer = true
        timer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] _ in
            guard let s = self else { return }
            for i in 0..<s.bars.count { s.bars[i] = .random(in: 0.1...0.9) }; s.needsDisplay = true
        }
    }
    required init?(coder: NSCoder) { fatalError() }
    deinit { timer?.invalidate() }
    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let bw: CGFloat = 2, gap: CGFloat = 2
        let tw = CGFloat(bars.count) * (bw + gap) - gap
        let sx = (bounds.width - tw) / 2
        let cx = sx + CGFloat(Int.random(in: 1...4)) * (bw + gap)
        ctx.setFillColor(NSColor.systemGreen.cgColor)
        ctx.fill(CGRect(x: cx, y: 1, width: 1.5, height: bounds.height - 2))
        ctx.setFillColor(NSColor.systemOrange.cgColor)
        for (i, h) in bars.enumerated() {
            let x = sx + CGFloat(i) * (bw + gap)
            let bh = max(2, h * (bounds.height - 2))
            let y = (bounds.height - bh) / 2
            ctx.addPath(CGPath(roundedRect: CGRect(x: x, y: y, width: bw, height: bh),
                               cornerWidth: 1, cornerHeight: 1, transform: nil))
            ctx.fillPath()
        }
    }
}
