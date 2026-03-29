import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let detector = SlapDetector()
    private var settingsWindow: SettingsWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "✊"

        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Trigger Knock", action: #selector(triggerKnock), keyEquivalent: "k"))
        menu.addItem(NSMenuItem(title: "Settings", action: #selector(showSettings), keyEquivalent: "d"))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit RingMyMac", action: #selector(quit), keyEquivalent: "q"))
        statusItem.menu = menu

        let dw = SettingsWindow(detector: detector)
        dw.onCountdownUpdate = { [weak self] text in
            self?.statusItem.button?.title = text ?? "✊"
        }
        settingsWindow = dw

        showSettings()
        detector.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        detector.stop()
    }

    @objc private func showSettings() {
        settingsWindow?.showWindow(nil)
        settingsWindow?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func triggerKnock() {
        settingsWindow?.simulateKnock()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
