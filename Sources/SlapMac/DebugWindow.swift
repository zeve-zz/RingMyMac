import AppKit
import AVFoundation

final class SettingsWindow: NSWindowController {
    private let detector: SlapDetector

    private let statusLabel = NSTextField(labelWithString: "")
    private let slapCountLabel = NSTextField(labelWithString: "Knocks: 0")
    private let soundPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let callerRandomRadio = NSButton(radioButtonWithTitle: "Random", target: nil, action: nil)
    private let callerCustomRadio = NSButton(radioButtonWithTitle: "Custom", target: nil, action: nil)
    private let callerTextField = NSTextField()
    private let thresholdSlider = NSSlider()
    private let thresholdValueLabel = NSTextField(labelWithString: "")
    private let knockTestBar = NSProgressIndicator()
    private let knockTestLabel = NSTextField(labelWithString: "Knock to test")
    private let cooldownSlider = NSSlider()
    private let cooldownValueLabel = NSTextField(labelWithString: "")
    private let delaySlider = NSSlider()
    private let delayValueLabel = NSTextField(labelWithString: "")
    private let ringDurationSlider = NSSlider()
    private let ringDurationValueLabel = NSTextField(labelWithString: "")
    private let countdownLabel = NSTextField(labelWithString: "")
    private let cancelButton = NSButton(title: "Cancel", target: nil, action: nil)
    private let skipButton = NSButton(title: "Play Now", target: nil, action: nil)
    private var countdownTimer: Timer?
    private var countdownRemaining: Double = 0

    // Detection views (hidden when no accelerometer)
    private var detectionViews: [NSView] = []

    // Debug
    private var debugViews: [NSView] = []
    private let xLabel = NSTextField(labelWithString: "X: --")
    private let yLabel = NSTextField(labelWithString: "Y: --")
    private let zLabel = NSTextField(labelWithString: "Z: --")
    private let magLabel = NSTextField(labelWithString: "Magnitude: --")
    private let deltaLabel = NSTextField(labelWithString: "Peak: --")
    private let reportCountLabel = NSTextField(labelWithString: "Reports: 0")
    private let rawHexLabel = NSTextField(wrappingLabelWithString: "Raw: --")
    private let logView = NSTextView()
    private var debugVisible = false

    private var peakDelta: Double = 0
    private var logLines: [String] = []
    private var audioPlayer: AVAudioPlayer?
    private var callWindow: IncomingCallWindow?

    var onCountdownUpdate: ((String?) -> Void)?

    init(detector: SlapDetector) {
        self.detector = detector
        let w = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: 520),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered, defer: false
        )
        w.title = "RingMyMac Settings"
        w.center()
        w.isReleasedWhenClosed = false
        super.init(window: w)
        loadSettings()
        setupUI()
        bindDetector()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func loadSettings() {
        detector.threshold = Settings.threshold
        detector.cooldown = Settings.cooldown
    }

    private func setupUI() {
        guard let cv = window?.contentView else { return }
        cv.wantsLayer = true

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        cv.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: cv.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: cv.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: cv.trailingAnchor, constant: -20),
        ])

        // Status
        statusLabel.font = .systemFont(ofSize: 12, weight: .medium)
        statusLabel.textColor = .labelColor
        statusLabel.preferredMaxLayoutWidth = 300
        statusLabel.lineBreakMode = .byWordWrapping
        statusLabel.maximumNumberOfLines = 0
        stack.addArrangedSubview(statusLabel)
        addSpacer(4, to: stack)
        slapCountLabel.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        slapCountLabel.textColor = .secondaryLabelColor
        stack.addArrangedSubview(slapCountLabel)
        detectionViews.append(slapCountLabel)
        addSpacer(12, to: stack)
        stack.addArrangedSubview(makeSep())
        addSpacer(12, to: stack)

        // Sound
        addSection("Incoming Call Type", to: stack)
        let savedSound = Settings.soundName
        for (i, s) in Settings.availableSounds.enumerated() {
            soundPopup.addItem(withTitle: s.label)
            if s.name == savedSound { soundPopup.selectItem(at: i) }
        }
        soundPopup.target = self; soundPopup.action = #selector(soundChanged)
        let previewBtn = NSButton(title: "Preview", target: self, action: #selector(previewSound))
        previewBtn.bezelStyle = .rounded; previewBtn.controlSize = .small
        let soundRow = NSStackView(views: [soundPopup, previewBtn])
        soundRow.spacing = 8
        stack.addArrangedSubview(soundRow)
        addSpacer(12, to: stack)

        // Caller
        addSection("Caller Name", to: stack)
        callerRandomRadio.target = self; callerRandomRadio.action = #selector(callerModeChanged)
        callerCustomRadio.target = self; callerCustomRadio.action = #selector(callerModeChanged)
        callerRandomRadio.controlSize = .small; callerCustomRadio.controlSize = .small
        callerRandomRadio.state = Settings.useRandomCaller ? .on : .off
        callerCustomRadio.state = Settings.useRandomCaller ? .off : .on
        stack.addArrangedSubview(callerRandomRadio)
        addSpacer(4, to: stack)

        callerTextField.placeholderString = "Enter name..."
        callerTextField.stringValue = Settings.callerName
        callerTextField.isEnabled = !Settings.useRandomCaller
        callerTextField.controlSize = .small
        callerTextField.font = .systemFont(ofSize: 12)
        callerTextField.translatesAutoresizingMaskIntoConstraints = false
        callerTextField.widthAnchor.constraint(equalToConstant: 180).isActive = true
        callerTextField.target = self; callerTextField.action = #selector(callerTextChanged)
        let customRow = NSStackView(views: [callerCustomRadio, callerTextField])
        customRow.spacing = 6
        stack.addArrangedSubview(customRow)
        addSpacer(12, to: stack)
        stack.addArrangedSubview(makeSep())
        addSpacer(12, to: stack)

        // Sensitivity (hidden when no accelerometer)
        let detStartIdx = stack.arrangedSubviews.count
        addSection("Detection", to: stack)
        addSliderRow("Threshold", slider: thresholdSlider, label: thresholdValueLabel,
                     min: 0.01, max: 1.0, value: Settings.threshold,
                     format: "%.2f", action: #selector(thresholdChanged), to: stack)
        addSpacer(6, to: stack)
        addSliderRow("Cooldown", slider: cooldownSlider, label: cooldownValueLabel,
                     min: 0.05, max: 2.0, value: Settings.cooldown,
                     format: "%.2fs", action: #selector(cooldownChanged), to: stack)
        addSpacer(8, to: stack)

        // Knock test
        knockTestLabel.font = .systemFont(ofSize: 11)
        knockTestLabel.textColor = .secondaryLabelColor
        stack.addArrangedSubview(knockTestLabel)
        addSpacer(2, to: stack)
        knockTestBar.isIndeterminate = false
        knockTestBar.minValue = 0; knockTestBar.maxValue = 1.0; knockTestBar.doubleValue = 0
        knockTestBar.controlSize = .small
        knockTestBar.translatesAutoresizingMaskIntoConstraints = false
        knockTestBar.widthAnchor.constraint(equalToConstant: 300).isActive = true
        stack.addArrangedSubview(knockTestBar)

        addSpacer(12, to: stack)
        stack.addArrangedSubview(makeSep())
        addSpacer(12, to: stack)

        // Track all detection views so we can hide them
        for i in detStartIdx..<stack.arrangedSubviews.count {
            detectionViews.append(stack.arrangedSubviews[i])
        }

        // Timing
        addSection("Timing", to: stack)
        addSliderRow("Delay before ring", slider: delaySlider, label: delayValueLabel,
                     min: 1, max: 30, value: Settings.delay,
                     format: "%.0fs", action: #selector(delayChanged), to: stack)
        addSpacer(6, to: stack)
        addSliderRow("Ring duration", slider: ringDurationSlider, label: ringDurationValueLabel,
                     min: 5, max: 120, value: Settings.ringDuration,
                     format: "%.0fs", action: #selector(ringDurationChanged), to: stack)
        addSpacer(12, to: stack)
        stack.addArrangedSubview(makeSep())
        addSpacer(10, to: stack)

        // Countdown
        countdownLabel.font = .monospacedSystemFont(ofSize: 16, weight: .bold)
        countdownLabel.textColor = .systemOrange
        stack.addArrangedSubview(countdownLabel)

        cancelButton.target = self; cancelButton.action = #selector(cancelCountdown)
        cancelButton.bezelStyle = .rounded; cancelButton.controlSize = .small; cancelButton.isHidden = true
        skipButton.target = self; skipButton.action = #selector(skipToPlay)
        skipButton.bezelStyle = .rounded; skipButton.controlSize = .small; skipButton.isHidden = true
        let countdownRow = NSStackView(views: [cancelButton, skipButton])
        countdownRow.spacing = 8
        stack.addArrangedSubview(countdownRow)
        addSpacer(8, to: stack)

        // Debug toggle
        let debugToggle = NSButton(title: "Show Debug", target: self, action: #selector(toggleDebug))
        debugToggle.bezelStyle = .rounded; debugToggle.controlSize = .small
        debugToggle.setButtonType(.pushOnPushOff)
        stack.addArrangedSubview(debugToggle)
        addSpacer(8, to: stack)

        // Debug section
        let debugSep = makeSep()
        stack.addArrangedSubview(debugSep); debugViews.append(debugSep)

        let sp = NSView(); sp.translatesAutoresizingMaskIntoConstraints = false
        sp.heightAnchor.constraint(equalToConstant: 8).isActive = true
        stack.addArrangedSubview(sp); debugViews.append(sp)

        for lbl in [reportCountLabel, xLabel, yLabel, zLabel, magLabel, deltaLabel] {
            lbl.font = .monospacedSystemFont(ofSize: 10, weight: .regular)
            lbl.textColor = .secondaryLabelColor
            stack.addArrangedSubview(lbl); debugViews.append(lbl)
        }

        rawHexLabel.font = .monospacedSystemFont(ofSize: 8, weight: .regular)
        rawHexLabel.textColor = .tertiaryLabelColor
        rawHexLabel.preferredMaxLayoutWidth = 340
        rawHexLabel.maximumNumberOfLines = 2
        stack.addArrangedSubview(rawHexLabel); debugViews.append(rawHexLabel)

        let logScroll = NSScrollView()
        logScroll.documentView = logView
        logScroll.hasVerticalScroller = true
        logScroll.translatesAutoresizingMaskIntoConstraints = false
        logScroll.heightAnchor.constraint(equalToConstant: 80).isActive = true
        logScroll.widthAnchor.constraint(equalToConstant: 300).isActive = true
        logView.isEditable = false
        logView.font = .monospacedSystemFont(ofSize: 9, weight: .regular)
        logView.backgroundColor = .textBackgroundColor
        stack.addArrangedSubview(logScroll); debugViews.append(logScroll)

        for v in debugViews { v.isHidden = true }
    }

    // MARK: - UI Helpers

    private func addSection(_ title: String, to stack: NSStackView) {
        let l = NSTextField(labelWithString: title)
        l.font = .systemFont(ofSize: 12, weight: .semibold)
        l.textColor = .labelColor
        stack.addArrangedSubview(l)
        addSpacer(4, to: stack)
    }

    private func addSliderRow(_ title: String, slider: NSSlider, label: NSTextField,
                              min: Double, max: Double, value: Double,
                              format: String, action: Selector, to stack: NSStackView) {
        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .systemFont(ofSize: 11); titleLabel.textColor = .secondaryLabelColor
        stack.addArrangedSubview(titleLabel)
        addSpacer(2, to: stack)

        slider.minValue = min; slider.maxValue = max; slider.doubleValue = value
        slider.target = self; slider.action = action; slider.controlSize = .small
        slider.translatesAutoresizingMaskIntoConstraints = false
        slider.widthAnchor.constraint(equalToConstant: 210).isActive = true
        label.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        label.textColor = .secondaryLabelColor
        label.stringValue = String(format: format, value)
        let row = NSStackView(views: [slider, label]); row.spacing = 8
        stack.addArrangedSubview(row)
    }

    private func addSpacer(_ height: CGFloat, to stack: NSStackView) {
        let v = NSView(); v.translatesAutoresizingMaskIntoConstraints = false
        v.heightAnchor.constraint(equalToConstant: height).isActive = true
        stack.addArrangedSubview(v)
    }

    private func makeSep() -> NSView { let s = NSBox(); s.boxType = .separator; return s }

    @objc private func toggleDebug(_ sender: NSButton) {
        debugVisible = sender.state == .on
        sender.title = debugVisible ? "Hide Debug" : "Show Debug"
        for v in debugViews { v.isHidden = !debugVisible }
        window?.setContentSize(NSSize(width: 340, height: debugVisible ? 700 : 520))
    }

    // MARK: - Sound

    private func selectedSoundName() -> String {
        let i = soundPopup.indexOfSelectedItem
        guard i >= 0, i < Settings.availableSounds.count else { return "FaceTime" }
        return Settings.availableSounds[i].name
    }

    @objc private func soundChanged() { Settings.soundName = selectedSoundName() }
    @objc private func previewSound() { playSound() }

    @objc private func callerModeChanged(_ sender: NSButton) {
        let isRandom = sender == callerRandomRadio
        callerRandomRadio.state = isRandom ? .on : .off
        callerCustomRadio.state = isRandom ? .off : .on
        callerTextField.isEnabled = !isRandom
        Settings.useRandomCaller = isRandom
    }

    @objc private func callerTextChanged() { Settings.callerName = callerTextField.stringValue }

    private func currentCallerName() -> String {
        if Settings.useRandomCaller { return Settings.randomCallerName() }
        let n = callerTextField.stringValue.trimmingCharacters(in: .whitespaces)
        return n.isEmpty ? "Unknown" : n
    }

    private func playSound() {
        let name = selectedSoundName()
        if name == "FaceTime" {
            let path = "/System/Library/PrivateFrameworks/ToneLibrary.framework/Versions/A/Resources/Ringtones/Opening.m4r"
            playFile(at: URL(fileURLWithPath: path), loop: true)
        } else if name == "TeamsRing" {
            if let url = teamsRingURL() { playFile(at: url, loop: true) }
            else { NSSound(named: "Tink")?.play() }
        } else {
            NSSound(named: NSSound.Name(name))?.play()
        }
    }

    private func teamsRingURL() -> URL? {
        let bp = Bundle.main.bundlePath
        for p in [
            "\(bp)/Contents/Resources/RingMyMac_RingMyMac.bundle/Resources/teams-ring.mp3",
            "\(bp)/../Resources/RingMyMac_RingMyMac.bundle/Resources/teams-ring.mp3",
        ] {
            if FileManager.default.fileExists(atPath: p) { return URL(fileURLWithPath: p) }
        }
        if let rb = Bundle(path: "\(Bundle.main.resourcePath ?? "")/RingMyMac_RingMyMac.bundle") {
            return rb.url(forResource: "teams-ring", withExtension: "mp3", subdirectory: "Resources")
        }
        return nil
    }

    private func playFile(at url: URL, loop: Bool) {
        do {
            audioPlayer = try AVAudioPlayer(contentsOf: url)
            audioPlayer?.numberOfLoops = loop ? -1 : 0
            audioPlayer?.play()
        } catch { NSSound(named: "Tink")?.play() }
    }

    private func showIncomingCall() {
        playSound()
        let soundName = selectedSoundName()
        let callType: CallType = soundName == "TeamsRing" ? .teams : .facetime
        let cw = IncomingCallWindow(callerName: currentCallerName(), callType: callType)
        cw.onAccept = { [weak self] in self?.audioPlayer?.stop(); self?.appendLog("Call accepted") }
        cw.onDecline = { [weak self] in self?.audioPlayer?.stop(); self?.appendLog("Call declined") }
        cw.onTimeout = { [weak self] in self?.audioPlayer?.stop(); self?.appendLog("Call timed out") }
        cw.show(ringDuration: Settings.ringDuration)
        callWindow = cw
    }

    // MARK: - Countdown

    private func startCountdown() {
        countdownTimer?.invalidate()
        countdownRemaining = delaySlider.doubleValue
        cancelButton.isHidden = false; skipButton.isHidden = false
        updateCountdownDisplay()
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.countdownRemaining -= 0.1
            if self.countdownRemaining <= 0 { self.stopCountdown(); self.showIncomingCall() }
            else { self.updateCountdownDisplay() }
        }
    }

    private func updateCountdownDisplay() {
        countdownLabel.stringValue = String(format: "Ringing in %.1fs...", countdownRemaining)
        onCountdownUpdate?(String(format: "%.0fs", ceil(countdownRemaining)))
    }

    private func stopCountdown() {
        countdownTimer?.invalidate(); countdownTimer = nil
        countdownLabel.stringValue = ""
        cancelButton.isHidden = true; skipButton.isHidden = true
        onCountdownUpdate?(nil)
    }

    func simulateKnock() {
        detector.slapCount += 1
        slapCountLabel.stringValue = "Knocks: \(detector.slapCount)"
        appendLog("KNOCK #\(detector.slapCount) (manual)")
        startCountdown()
    }

    @objc private func cancelCountdown() { stopCountdown(); appendLog("Cancelled") }
    @objc private func skipToPlay() { countdownTimer?.invalidate(); stopCountdown(); showIncomingCall() }

    // MARK: - Detector

    private func bindDetector() {
        detector.onStatus = { [weak self] msg in
            guard let self = self else { return }
            self.statusLabel.stringValue = msg
            self.appendLog(msg)
            if msg.contains("does not support") {
                for v in self.detectionViews { v.isHidden = true }
                self.window?.setContentSize(NSSize(width: 340, height: 360))
            }
        }
        detector.onReading = { [weak self] r in
            guard let self = self else { return }

            // Always update knock test bar
            let ratio = min(r.magnitude / self.detector.threshold, 1.0)
            self.knockTestBar.doubleValue = ratio
            if r.magnitude > self.detector.threshold {
                self.knockTestLabel.stringValue = String(format: "Knock detected! (%.3fg)", r.magnitude)
                self.knockTestLabel.textColor = .systemGreen
            } else {
                self.knockTestLabel.stringValue = String(format: "Knock to test (%.3fg / %.2f)", r.magnitude, self.detector.threshold)
                self.knockTestLabel.textColor = .secondaryLabelColor
            }

            guard self.debugVisible else { return }
            self.reportCountLabel.stringValue = "Reports: \(r.reportCount)"
            self.xLabel.stringValue = String(format: "X: %+.4f g", r.x)
            self.yLabel.stringValue = String(format: "Y: %+.4f g", r.y)
            self.zLabel.stringValue = String(format: "Z: %+.4f g", r.z)
            self.magLabel.stringValue = String(format: "Mag: %.4f g", r.magnitude)
            self.deltaLabel.stringValue = String(format: "Peak: %.4f g", r.delta)
            self.rawHexLabel.stringValue = r.rawHex
        }
        detector.onSlap = { [weak self] in
            guard let self = self else { return }
            self.slapCountLabel.stringValue = "Knocks: \(self.detector.slapCount)"
            self.appendLog("KNOCK #\(self.detector.slapCount)")
            self.startCountdown()
        }
    }

    private func appendLog(_ msg: String) {
        let ts = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
        logLines.append("[\(ts)] \(msg)")
        if logLines.count > 200 { logLines.removeFirst(logLines.count - 200) }
        logView.string = logLines.joined(separator: "\n")
        logView.scrollToEndOfDocument(nil)
    }

    // MARK: - Settings

    @objc private func thresholdChanged() {
        let v = thresholdSlider.doubleValue
        detector.threshold = v; Settings.threshold = v
        thresholdValueLabel.stringValue = String(format: "%.2f", v)
    }
    @objc private func cooldownChanged() {
        let v = cooldownSlider.doubleValue
        detector.cooldown = v; Settings.cooldown = v
        cooldownValueLabel.stringValue = String(format: "%.2fs", v)
    }
    @objc private func ringDurationChanged() {
        let v = round(ringDurationSlider.doubleValue)
        ringDurationSlider.doubleValue = v; Settings.ringDuration = v
        ringDurationValueLabel.stringValue = "\(Int(v))s"
    }
    @objc private func delayChanged() {
        let v = round(delaySlider.doubleValue)
        delaySlider.doubleValue = v; Settings.delay = v
        delayValueLabel.stringValue = "\(Int(v))s"
    }
}
