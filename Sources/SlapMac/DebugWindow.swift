import AppKit
import AVFoundation

final class SettingsWindow: NSWindowController {
    private let detector: SlapDetector

    // Status
    private let statusLabel = NSTextField(wrappingLabelWithString: "Starting...")
    private let slapCountLabel = NSTextField(labelWithString: "Knocks: 0")

    // Settings controls
    private let soundPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let callerRandomRadio = NSButton(radioButtonWithTitle: "Random", target: nil, action: nil)
    private let callerCustomRadio = NSButton(radioButtonWithTitle: "Custom:", target: nil, action: nil)
    private let callerTextField = NSTextField()
    private let thresholdSlider = NSSlider()
    private let thresholdValueLabel = NSTextField(labelWithString: "")
    private let cooldownSlider = NSSlider()
    private let cooldownValueLabel = NSTextField(labelWithString: "")
    private let delaySlider = NSSlider()
    private let delayValueLabel = NSTextField(labelWithString: "")
    private let ringDurationSlider = NSSlider()
    private let ringDurationValueLabel = NSTextField(labelWithString: "")

    // Countdown
    private let countdownLabel = NSTextField(labelWithString: "")
    private let cancelButton = NSButton(title: "Cancel", target: nil, action: nil)
    private let skipButton = NSButton(title: "Play Now", target: nil, action: nil)
    private var countdownTimer: Timer?
    private var countdownRemaining: Double = 0

    // Debug (hidden by default)
    private var debugViews: [NSView] = []
    private let xLabel = NSTextField(labelWithString: "X: --")
    private let yLabel = NSTextField(labelWithString: "Y: --")
    private let zLabel = NSTextField(labelWithString: "Z: --")
    private let magLabel = NSTextField(labelWithString: "Magnitude: --")
    private let deltaLabel = NSTextField(labelWithString: "Delta: --")
    private let peakLabel = NSTextField(labelWithString: "Peak delta: --")
    private let reportCountLabel = NSTextField(labelWithString: "Reports: 0")
    private let rawHexLabel = NSTextField(wrappingLabelWithString: "Raw: --")
    private let deltaBar = NSProgressIndicator()
    private let logView = NSTextView()
    private var debugVisible = false

    private var peakDelta: Double = 0
    private var logLines: [String] = []
    private var audioPlayer: AVAudioPlayer?
    private var callWindow: IncomingCallWindow?

    var onCountdownUpdate: ((String?) -> Void)?

    init(detector: SlapDetector) {
        self.detector = detector

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 440, height: 420),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered, defer: false
        )
        window.title = "RingMyMac Settings"
        window.center()
        window.isReleasedWhenClosed = false

        super.init(window: window)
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
        guard let contentView = window?.contentView else { return }

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.edgeInsets = NSEdgeInsets(top: 10, left: 12, bottom: 10, right: 12)

        let scroll = NSScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        contentView.addSubview(scroll)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: contentView.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
        ])
        let clip = NSClipView()
        clip.documentView = stack
        clip.drawsBackground = false
        scroll.contentView = clip
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: clip.topAnchor),
            stack.leadingAnchor.constraint(equalTo: clip.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: clip.trailingAnchor),
        ])

        // Status + knock count
        statusLabel.font = .boldSystemFont(ofSize: 13)
        statusLabel.preferredMaxLayoutWidth = 400
        stack.addArrangedSubview(statusLabel)
        slapCountLabel.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        stack.addArrangedSubview(slapCountLabel)
        stack.addArrangedSubview(makeSep())

        // === Sound ===
        addBold("Sound", to: stack)
        let savedSound = Settings.soundName
        for (i, sound) in Settings.availableSounds.enumerated() {
            soundPopup.addItem(withTitle: sound.label)
            if sound.name == savedSound { soundPopup.selectItem(at: i) }
        }
        soundPopup.target = self
        soundPopup.action = #selector(soundChanged)
        let previewBtn = NSButton(title: "Preview", target: self, action: #selector(previewSound))
        previewBtn.bezelStyle = .rounded
        stack.addArrangedSubview(NSStackView(views: [soundPopup, previewBtn]))
        stack.addArrangedSubview(makeSep())

        // === Caller Name ===
        addBold("Caller Name", to: stack)

        callerRandomRadio.target = self
        callerRandomRadio.action = #selector(callerModeChanged)
        callerCustomRadio.target = self
        callerCustomRadio.action = #selector(callerModeChanged)

        if Settings.useRandomCaller {
            callerRandomRadio.state = .on
            callerCustomRadio.state = .off
        } else {
            callerRandomRadio.state = .off
            callerCustomRadio.state = .on
        }

        stack.addArrangedSubview(callerRandomRadio)

        callerTextField.placeholderString = "Enter name..."
        callerTextField.stringValue = Settings.callerName
        callerTextField.isEnabled = !Settings.useRandomCaller
        callerTextField.translatesAutoresizingMaskIntoConstraints = false
        callerTextField.widthAnchor.constraint(equalToConstant: 200).isActive = true
        callerTextField.target = self
        callerTextField.action = #selector(callerTextChanged)

        let customRow = NSStackView(views: [callerCustomRadio, callerTextField])
        customRow.spacing = 8
        stack.addArrangedSubview(customRow)
        stack.addArrangedSubview(makeSep())

        // === Knock Threshold ===
        addBold("Knock Threshold (higher = less sensitive)", to: stack)
        thresholdSlider.minValue = 0.01; thresholdSlider.maxValue = 1.0
        thresholdSlider.doubleValue = Settings.threshold
        thresholdSlider.target = self; thresholdSlider.action = #selector(thresholdChanged)
        thresholdSlider.translatesAutoresizingMaskIntoConstraints = false
        thresholdSlider.widthAnchor.constraint(equalToConstant: 280).isActive = true
        thresholdValueLabel.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        thresholdValueLabel.stringValue = String(format: "%.2f", Settings.threshold)
        stack.addArrangedSubview(NSStackView(views: [thresholdSlider, thresholdValueLabel]))

        // === Cooldown ===
        addBold("Cooldown (seconds between knocks)", to: stack)
        cooldownSlider.minValue = 0.05; cooldownSlider.maxValue = 2.0
        cooldownSlider.doubleValue = Settings.cooldown
        cooldownSlider.target = self; cooldownSlider.action = #selector(cooldownChanged)
        cooldownSlider.translatesAutoresizingMaskIntoConstraints = false
        cooldownSlider.widthAnchor.constraint(equalToConstant: 280).isActive = true
        cooldownValueLabel.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        cooldownValueLabel.stringValue = String(format: "%.2f", Settings.cooldown)
        stack.addArrangedSubview(NSStackView(views: [cooldownSlider, cooldownValueLabel]))
        stack.addArrangedSubview(makeSep())

        // === Delay before ring ===
        addBold("Delay Before Ring (seconds)", to: stack)
        delaySlider.minValue = 1; delaySlider.maxValue = 30
        delaySlider.doubleValue = Settings.delay
        delaySlider.target = self; delaySlider.action = #selector(delayChanged)
        delaySlider.translatesAutoresizingMaskIntoConstraints = false
        delaySlider.widthAnchor.constraint(equalToConstant: 280).isActive = true
        delayValueLabel.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        delayValueLabel.stringValue = "\(Int(Settings.delay))s"
        stack.addArrangedSubview(NSStackView(views: [delaySlider, delayValueLabel]))

        // === Ring duration ===
        addBold("Ring For (seconds, unless accepted/declined)", to: stack)
        ringDurationSlider.minValue = 5; ringDurationSlider.maxValue = 120
        ringDurationSlider.doubleValue = Settings.ringDuration
        ringDurationSlider.target = self; ringDurationSlider.action = #selector(ringDurationChanged)
        ringDurationSlider.translatesAutoresizingMaskIntoConstraints = false
        ringDurationSlider.widthAnchor.constraint(equalToConstant: 280).isActive = true
        ringDurationValueLabel.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        ringDurationValueLabel.stringValue = "\(Int(Settings.ringDuration))s"
        stack.addArrangedSubview(NSStackView(views: [ringDurationSlider, ringDurationValueLabel]))
        stack.addArrangedSubview(makeSep())

        // === Countdown display ===
        countdownLabel.font = .monospacedSystemFont(ofSize: 18, weight: .bold)
        countdownLabel.textColor = .systemOrange
        stack.addArrangedSubview(countdownLabel)

        cancelButton.target = self; cancelButton.action = #selector(cancelCountdown)
        cancelButton.bezelStyle = .rounded; cancelButton.isHidden = true
        skipButton.target = self; skipButton.action = #selector(skipToPlay)
        skipButton.bezelStyle = .rounded; skipButton.isHidden = true
        stack.addArrangedSubview(NSStackView(views: [cancelButton, skipButton]))

        // === Debug toggle ===
        let debugToggle = NSButton(title: "Show Debug Info", target: self, action: #selector(toggleDebug))
        debugToggle.bezelStyle = .rounded
        debugToggle.setButtonType(.pushOnPushOff)
        stack.addArrangedSubview(debugToggle)

        // === Debug section (hidden) ===
        let debugSep = makeSep()
        stack.addArrangedSubview(debugSep)
        debugViews.append(debugSep)

        let debugTitle = NSTextField(labelWithString: "Accelerometer Debug")
        debugTitle.font = .boldSystemFont(ofSize: 12)
        stack.addArrangedSubview(debugTitle)
        debugViews.append(debugTitle)

        for label in [reportCountLabel, xLabel, yLabel, zLabel, magLabel, deltaLabel, peakLabel] {
            label.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
            stack.addArrangedSubview(label)
            debugViews.append(label)
        }

        deltaBar.isIndeterminate = false
        deltaBar.minValue = 0; deltaBar.maxValue = 1.0; deltaBar.doubleValue = 0
        deltaBar.translatesAutoresizingMaskIntoConstraints = false
        deltaBar.heightAnchor.constraint(equalToConstant: 8).isActive = true
        deltaBar.widthAnchor.constraint(equalToConstant: 380).isActive = true
        stack.addArrangedSubview(deltaBar)
        debugViews.append(deltaBar)

        let hexTitle = NSTextField(labelWithString: "Raw HID Report")
        hexTitle.font = .boldSystemFont(ofSize: 12)
        stack.addArrangedSubview(hexTitle)
        debugViews.append(hexTitle)

        rawHexLabel.font = .monospacedSystemFont(ofSize: 9, weight: .regular)
        rawHexLabel.preferredMaxLayoutWidth = 400
        rawHexLabel.maximumNumberOfLines = 0
        stack.addArrangedSubview(rawHexLabel)
        debugViews.append(rawHexLabel)

        let logTitle = NSTextField(labelWithString: "Event Log")
        logTitle.font = .boldSystemFont(ofSize: 12)
        stack.addArrangedSubview(logTitle)
        debugViews.append(logTitle)

        let logScroll = NSScrollView()
        logScroll.documentView = logView
        logScroll.hasVerticalScroller = true
        logScroll.translatesAutoresizingMaskIntoConstraints = false
        logScroll.heightAnchor.constraint(equalToConstant: 100).isActive = true
        logScroll.widthAnchor.constraint(equalToConstant: 400).isActive = true
        logView.isEditable = false
        logView.font = .monospacedSystemFont(ofSize: 10, weight: .regular)
        logView.backgroundColor = .textBackgroundColor
        stack.addArrangedSubview(logScroll)
        debugViews.append(logScroll)

        // Hide debug by default
        for v in debugViews { v.isHidden = true }
    }

    private func addBold(_ text: String, to stack: NSStackView) {
        let l = NSTextField(labelWithString: text)
        l.font = .boldSystemFont(ofSize: 12)
        stack.addArrangedSubview(l)
    }

    private func makeSep() -> NSView { let s = NSBox(); s.boxType = .separator; return s }

    // MARK: - Debug toggle

    @objc private func toggleDebug(_ sender: NSButton) {
        debugVisible = sender.state == .on
        sender.title = debugVisible ? "Hide Debug Info" : "Show Debug Info"
        for v in debugViews { v.isHidden = !debugVisible }
        // Resize window
        if debugVisible {
            window?.setContentSize(NSSize(width: 440, height: 780))
        } else {
            window?.setContentSize(NSSize(width: 440, height: 420))
        }
    }

    // MARK: - Sound

    private func selectedSoundName() -> String {
        let idx = soundPopup.indexOfSelectedItem
        guard idx >= 0, idx < Settings.availableSounds.count else { return "Tink" }
        return Settings.availableSounds[idx].name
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

    @objc private func callerTextChanged() {
        Settings.callerName = callerTextField.stringValue
    }

    private func currentCallerName() -> String {
        if Settings.useRandomCaller {
            return Settings.randomCallerName()
        }
        let name = callerTextField.stringValue.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "Unknown" : name
    }

    private func playSound() {
        let name = selectedSoundName()
        if name == "FaceTime" {
            let path = "/System/Library/PrivateFrameworks/ToneLibrary.framework/Versions/A/Resources/Ringtones/Opening.m4r"
            playFile(at: URL(fileURLWithPath: path), loop: true)
        } else if name == "TeamsRing" {
            if let url = teamsRingURL() {
                playFile(at: url, loop: true)
            } else {
                NSSound(named: "Tink")?.play()
                appendLog("WARNING: teams-ring.mp3 not found in bundle")
            }
        } else {
            NSSound(named: NSSound.Name(name))?.play()
        }
        appendLog("Sound: \(name)")
    }

    private func teamsRingURL() -> URL? {
        // SPM resource bundle: look for RingMyMac_RingMyMac.bundle inside app Resources
        let bundlePath = Bundle.main.bundlePath
        let candidates = [
            "\(bundlePath)/Contents/Resources/RingMyMac_RingMyMac.bundle/Resources/teams-ring.mp3",
            "\(bundlePath)/../Resources/RingMyMac_RingMyMac.bundle/Resources/teams-ring.mp3",
        ]
        for path in candidates {
            let url = URL(fileURLWithPath: path)
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }
        // Also check Bundle.module for swift run
        if let resBundle = Bundle(path: "\(bundlePath)/RingMyMac_RingMyMac.bundle") ?? Bundle(path: "\(Bundle.main.resourcePath ?? "")/RingMyMac_RingMyMac.bundle") {
            return resBundle.url(forResource: "teams-ring", withExtension: "mp3", subdirectory: "Resources")
        }
        return nil
    }

    private func playFile(at url: URL, loop: Bool) {
        do {
            audioPlayer = try AVAudioPlayer(contentsOf: url)
            audioPlayer?.numberOfLoops = loop ? -1 : 0
            audioPlayer?.play()
        } catch {
            NSSound(named: "Tink")?.play()
        }
    }

    private func showIncomingCall() {
        playSound()
        let soundName = selectedSoundName()
        let appLabel = soundName == "TeamsRing" ? "Microsoft Teams" : "FaceTime Audio"
        let cw = IncomingCallWindow(callerName: currentCallerName(), subtitle: appLabel)
        cw.onAccept = { [weak self] in
            self?.audioPlayer?.stop()
            self?.appendLog("Call accepted")
        }
        cw.onDecline = { [weak self] in
            self?.audioPlayer?.stop()
            self?.appendLog("Call declined")
        }
        cw.onTimeout = { [weak self] in
            self?.audioPlayer?.stop()
            self?.appendLog("Call timed out (no answer)")
        }
        cw.show(ringDuration: Settings.ringDuration)
        callWindow = cw
    }

    // MARK: - Countdown

    private func startCountdown() {
        countdownTimer?.invalidate()
        countdownRemaining = delaySlider.doubleValue
        cancelButton.isHidden = false
        skipButton.isHidden = false
        updateCountdownDisplay()

        countdownTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.countdownRemaining -= 0.1
            if self.countdownRemaining <= 0 {
                self.stopCountdown()
                self.showIncomingCall()
            } else {
                self.updateCountdownDisplay()
            }
        }
    }

    private func updateCountdownDisplay() {
        countdownLabel.stringValue = String(format: "Playing in %.1fs...", countdownRemaining)
        onCountdownUpdate?(String(format: "%.0fs", ceil(countdownRemaining)))
    }

    private func stopCountdown() {
        countdownTimer?.invalidate()
        countdownTimer = nil
        countdownLabel.stringValue = ""
        cancelButton.isHidden = true
        skipButton.isHidden = true
        onCountdownUpdate?(nil)
    }

    func simulateKnock() {
        detector.slapCount += 1
        slapCountLabel.stringValue = "Knocks: \(detector.slapCount)"
        appendLog(String(format: "KNOCK #%d (manual trigger)", detector.slapCount))
        startCountdown()
    }

    @objc private func cancelCountdown() {
        stopCountdown()
        appendLog("Countdown cancelled")
    }

    @objc private func skipToPlay() {
        countdownTimer?.invalidate()
        countdownTimer = nil
        stopCountdown()
        showIncomingCall()
    }

    // MARK: - Detector Binding

    private func bindDetector() {
        detector.onStatus = { [weak self] msg in
            self?.statusLabel.stringValue = msg
            self?.appendLog("STATUS: \(msg)")
        }

        detector.onReading = { [weak self] r in
            guard let self = self, self.debugVisible else { return }
            self.reportCountLabel.stringValue = "Reports: \(r.reportCount)"
            self.xLabel.stringValue = String(format: "X: %+.4f g", r.x)
            self.yLabel.stringValue = String(format: "Y: %+.4f g", r.y)
            self.zLabel.stringValue = String(format: "Z: %+.4f g", r.z)
            self.magLabel.stringValue = String(format: "Magnitude: %.4f g", r.magnitude)
            self.deltaLabel.stringValue = String(format: "Peak: %.4f g", r.delta)
            self.rawHexLabel.stringValue = r.rawHex

            if r.delta > self.peakDelta {
                self.peakDelta = r.delta
                self.peakLabel.stringValue = String(format: "Peak delta: %.4f g", self.peakDelta)
            }
            self.deltaBar.doubleValue = min(max(r.delta, 0) / self.detector.threshold, 1.0)
        }

        detector.onSlap = { [weak self] in
            guard let self = self else { return }
            self.slapCountLabel.stringValue = "Knocks: \(self.detector.slapCount)"
            self.appendLog(String(format: "KNOCK #%d (peak=%.4f)", self.detector.slapCount, self.peakDelta))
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

    // MARK: - Settings changes

    @objc private func thresholdChanged() {
        let val = thresholdSlider.doubleValue
        detector.threshold = val; Settings.threshold = val
        thresholdValueLabel.stringValue = String(format: "%.2f", val)
    }

    @objc private func cooldownChanged() {
        let val = cooldownSlider.doubleValue
        detector.cooldown = val; Settings.cooldown = val
        cooldownValueLabel.stringValue = String(format: "%.2f", val)
    }

    @objc private func ringDurationChanged() {
        let val = round(ringDurationSlider.doubleValue)
        ringDurationSlider.doubleValue = val; Settings.ringDuration = val
        ringDurationValueLabel.stringValue = "\(Int(val))s"
    }

    @objc private func delayChanged() {
        let val = round(delaySlider.doubleValue)
        delaySlider.doubleValue = val; Settings.delay = val
        delayValueLabel.stringValue = "\(Int(val))s"
    }
}
