import AppKit
import AVFoundation
import SwiftUI

// MARK: - SwiftUI Settings View

struct SettingsView: View {
    @ObservedObject var vm: SettingsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Countdown (top, only when active)
            if !vm.countdownText.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(vm.countdownText)
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundColor(.orange)
                    HStack(spacing: 8) {
                        Button("Cancel") { vm.cancelCountdown() }
                            .controlSize(.small)
                        Button("Play Now") { vm.skipToPlay() }
                            .controlSize(.small)
                    }
                }
                .padding(.bottom, 8)
            }

            // Status
            if !vm.statusText.isEmpty {
                Text(vm.statusText)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 4)
            }

            if vm.knockingSupported {
                Text("Knocks: \(vm.knockCount)")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .padding(.bottom, 4)
            }

            Divider().padding(.vertical, 6)

            // Incoming Call Type
            Text("Incoming Call Type").font(.system(size: 12, weight: .semibold))
                .padding(.bottom, 4)
            HStack {
                Picker("", selection: $vm.selectedSound) {
                    ForEach(Settings.availableSounds, id: \.name) { s in
                        Text(s.label).tag(s.name)
                    }
                }
                .labelsHidden()
                .frame(width: 160)
                .onChange(of: vm.selectedSound) { Settings.soundName = $0 }

                Button("Preview") { vm.previewSound() }
                    .controlSize(.small)
            }
            .padding(.bottom, 2)

            Divider().padding(.vertical, 6)

            // Caller Name
            Text("Caller Name").font(.system(size: 12, weight: .semibold))
                .padding(.bottom, 4)

            Picker("", selection: $vm.useRandomCaller) {
                Text("Random").tag(true)
                Text("Custom").tag(false)
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            .onChange(of: vm.useRandomCaller) { Settings.useRandomCaller = $0 }

            if !vm.useRandomCaller {
                TextField("Enter name...", text: $vm.customName)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 200)
                    .onChange(of: vm.customName) { Settings.callerName = $0 }
                    .padding(.top, 2)
            }

            Divider().padding(.vertical, 6)

            // Detection (only if supported)
            if vm.knockingSupported {
                Text("Detection").font(.system(size: 12, weight: .semibold))
                    .padding(.bottom, 4)

                SliderRow(title: "Threshold", value: $vm.threshold, range: 0.01...1.0, format: "%.2f") {
                    Settings.threshold = vm.threshold
                    vm.applyThreshold()
                }
                SliderRow(title: "Cooldown", value: $vm.cooldown, range: 0.05...2.0, format: "%.2fs") {
                    Settings.cooldown = vm.cooldown
                    vm.applyCooldown()
                }

                HStack {
                    Text(vm.knockTestText)
                        .font(.system(size: 10))
                        .foregroundColor(vm.knockTestActive ? .green : .secondary)
                    Spacer()
                }
                .padding(.top, 2)

                ProgressView(value: vm.knockTestValue)
                    .progressViewStyle(.linear)
                    .padding(.top, 1)

                Divider().padding(.vertical, 6)
            }

            // Timing
            Text("Timing").font(.system(size: 12, weight: .semibold))
                .padding(.bottom, 4)

            SliderRow(title: "Delay before ring", value: $vm.delay, range: 1...30, format: "%.0fs", step: 1) {
                Settings.delay = vm.delay
            }
            SliderRow(title: "Ring duration", value: $vm.ringDuration, range: 5...120, format: "%.0fs", step: 1) {
                Settings.ringDuration = vm.ringDuration
            }

            Divider().padding(.vertical, 6)

            Button("Check for Updates") { UpdateChecker.checkManually() }
                .controlSize(.small)
        }
        .padding(16)
        .frame(width: 280)
    }
}

struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let format: String
    var step: Double? = nil
    var onChange: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 10)).foregroundColor(.secondary)
            HStack {
                if let step = step {
                    Slider(value: $value, in: range, step: step) { _ in onChange() }
                } else {
                    Slider(value: $value, in: range) { _ in onChange() }
                }
                Text(String(format: format, value))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(.secondary)
                    .frame(width: 40, alignment: .trailing)
            }
        }
        .padding(.bottom, 2)
    }
}

// MARK: - ViewModel

final class SettingsViewModel: ObservableObject {
    let detector: KnockDetector

    @Published var statusText = ""
    @Published var knockCount = 0
    @Published var knockingSupported = true
    @Published var selectedSound = Settings.soundName
    @Published var useRandomCaller = Settings.useRandomCaller
    @Published var customName = Settings.callerName
    @Published var threshold = Settings.threshold
    @Published var cooldown = Settings.cooldown
    @Published var delay = Settings.delay
    @Published var ringDuration = Settings.ringDuration
    @Published var countdownText = ""
    @Published var knockTestValue: Double = 0
    @Published var knockTestText = "Knock to test"
    @Published var knockTestActive = false

    var onCountdownUpdate: ((String?) -> Void)?
    private var countdownTimer: Timer?
    private var countdownRemaining: Double = 0
    private var audioPlayer: AVAudioPlayer?
    private var callWindow: IncomingCallWindow?
    @Published var isBusy = false  // true during countdown or active call

    init(detector: KnockDetector) {
        self.detector = detector
        detector.threshold = Settings.threshold
        detector.cooldown = Settings.cooldown
        bindDetector()
    }

    func applyThreshold() { detector.threshold = threshold }
    func applyCooldown() { detector.cooldown = cooldown }

    // MARK: - Sound

    func previewSound() { playSound() }

    private func playSound() {
        if selectedSound == "FaceTime" {
            let path = "/System/Library/PrivateFrameworks/ToneLibrary.framework/Versions/A/Resources/Ringtones/Opening.m4r"
            playFile(at: URL(fileURLWithPath: path), loop: true)
        } else if selectedSound == "TeamsRing" {
            if let url = teamsRingURL() { playFile(at: url, loop: true) }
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
        return nil
    }

    private func playFile(at url: URL, loop: Bool) {
        do {
            audioPlayer = try AVAudioPlayer(contentsOf: url)
            audioPlayer?.numberOfLoops = loop ? -1 : 0
            audioPlayer?.play()
        } catch {}
    }

    private func currentCallerName() -> String {
        if useRandomCaller { return Settings.randomCallerName() }
        let n = customName.trimmingCharacters(in: .whitespaces)
        return n.isEmpty ? "Unknown" : n
    }

    func showIncomingCall() {
        isBusy = true
        playSound()
        let callType: CallType = selectedSound == "TeamsRing" ? .teams : .facetime
        let cw = IncomingCallWindow(callerName: currentCallerName(), callType: callType)
        cw.onAccept = { [weak self] in self?.audioPlayer?.stop() }
        cw.onDecline = { [weak self] in self?.audioPlayer?.stop(); self?.isBusy = false }
        cw.onTimeout = { [weak self] in self?.audioPlayer?.stop(); self?.isBusy = false }
        cw.show(ringDuration: Settings.ringDuration)
        callWindow = cw
    }

    // MARK: - Countdown

    func startCountdown() {
        guard !isBusy else { return }
        isBusy = true
        countdownTimer?.invalidate()
        countdownRemaining = delay
        updateCountdownDisplay()
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.countdownRemaining -= 0.1
            if self.countdownRemaining <= 0 { self.stopCountdown(); self.showIncomingCall() }
            else { self.updateCountdownDisplay() }
        }
    }

    private func updateCountdownDisplay() {
        countdownText = String(format: "Ringing in %.1fs...", countdownRemaining)
        onCountdownUpdate?(String(format: "%.0fs", ceil(countdownRemaining)))
    }

    func stopCountdown() {
        countdownTimer?.invalidate(); countdownTimer = nil
        countdownText = ""
        onCountdownUpdate?(nil)
    }

    func cancelCountdown() { stopCountdown(); isBusy = false }
    func skipToPlay() { countdownTimer?.invalidate(); stopCountdown(); showIncomingCall() }

    func simulateKnock() {
        detector.knockCount += 1
        knockCount = detector.knockCount
        startCountdown()
    }

    // MARK: - Detector

    private func bindDetector() {
        detector.onStatus = { [weak self] msg in
            DispatchQueue.main.async {
                self?.statusText = msg
                if msg.contains("does not support") { self?.knockingSupported = false }
            }
        }
        detector.onReading = { [weak self] r in
            DispatchQueue.main.async {
                guard let self = self else { return }
                let ratio = min(r.magnitude / self.detector.threshold, 1.0)
                self.knockTestValue = ratio
                if r.magnitude > self.detector.threshold {
                    self.knockTestText = String(format: "Knock detected! (%.3fg)", r.magnitude)
                    self.knockTestActive = true
                } else {
                    self.knockTestText = String(format: "Knock to test (%.3fg)", r.magnitude)
                    self.knockTestActive = false
                }
            }
        }
        detector.onKnock = { [weak self] in
            DispatchQueue.main.async {
                guard let self = self, !self.isBusy else { return }
                self.knockCount = self.detector.knockCount
                self.startCountdown()
            }
        }
    }
}

// MARK: - NSWindow wrapper

final class SettingsWindow: NSWindowController {
    let vm: SettingsViewModel

    var onCountdownUpdate: ((String?) -> Void)? {
        get { vm.onCountdownUpdate }
        set { vm.onCountdownUpdate = newValue }
    }

    init(detector: KnockDetector) {
        vm = SettingsViewModel(detector: detector)

        let w = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 420),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered, defer: false
        )
        w.title = "RingMyMac"
        let hostingView = NSHostingView(rootView: SettingsView(vm: vm))
        w.contentView = hostingView
        w.center()
        w.isReleasedWhenClosed = false

        super.init(window: w)
    }

    required init?(coder: NSCoder) { fatalError() }

    func simulateKnock() { vm.simulateKnock() }
}
