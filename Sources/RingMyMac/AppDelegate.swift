import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let detector = KnockDetector()
    private var settingsWindow: SettingsWindow?
    private var isCountingDown = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "✊"

        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        let triggerItem = NSMenuItem(title: "Trigger Ring", action: #selector(triggerOrCancel), keyEquivalent: "k")
        triggerItem.tag = 1
        menu.addItem(triggerItem)
        menu.addItem(NSMenuItem(title: "Settings", action: #selector(showSettings), keyEquivalent: ","))
        menu.addItem(NSMenuItem(title: "Check for Updates", action: #selector(checkForUpdates), keyEquivalent: "u"))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit RingMyMac", action: #selector(quit), keyEquivalent: "q"))
        statusItem.menu = menu

        let dw = SettingsWindow(detector: detector)
        dw.onCountdownUpdate = { [weak self] text in
            self?.statusItem.button?.title = text ?? "✊"
            self?.isCountingDown = text != nil
        }
        settingsWindow = dw

        showSettings()
        detector.start()
        UpdateChecker.checkOnLaunch()
    }

    func applicationWillTerminate(_ notification: Notification) {
        detector.stop()
    }

    @objc private func showSettings() {
        settingsWindow?.showWindow(nil)
        settingsWindow?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func triggerOrCancel() {
        if isCountingDown {
            settingsWindow?.vm.cancelCountdown()
        } else {
            settingsWindow?.simulateKnock()
        }
    }

    @objc private func checkForUpdates() {
        UpdateChecker.checkManually()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

extension AppDelegate: NSMenuDelegate {
    func menuWillOpen(_ menu: NSMenu) {
        if let item = menu.item(withTag: 1) {
            let busy = settingsWindow?.vm.isBusy ?? false
            if isCountingDown {
                item.title = "Cancel Ring"
                item.isEnabled = true
            } else if busy {
                item.title = "Trigger Ring"
                item.isEnabled = false
            } else {
                item.title = "Trigger Ring"
                item.isEnabled = true
            }
        }
    }
}
