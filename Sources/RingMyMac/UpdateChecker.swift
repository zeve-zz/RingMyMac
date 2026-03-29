import AppKit
import Foundation

final class UpdateChecker {
    // TODO: Replace with actual repo when published
    static let repoOwner = "zeve-zz"
    static let repoName = "RingMyMac"

    static let lastCheckKey = "lastUpdateCheck"

    static func checkOnLaunch() {
        let lastCheck = UserDefaults.standard.object(forKey: lastCheckKey) as? Date ?? .distantPast
        // Check at most once per day on launch
        if Date().timeIntervalSince(lastCheck) > 86400 {
            check(silent: true)
        }
    }

    static func checkManually() {
        check(silent: false)
    }

    private static func check(silent: Bool) {
        UserDefaults.standard.set(Date(), forKey: lastCheckKey)

        let urlStr = "https://api.github.com/repos/\(repoOwner)/\(repoName)/releases/latest"
        guard let url = URL(string: urlStr) else { return }

        var req = URLRequest(url: url)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.timeoutInterval = 10

        URLSession.shared.dataTask(with: req) { data, response, error in
            guard let data = data, error == nil,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tagName = json["tag_name"] as? String,
                  let assets = json["assets"] as? [[String: Any]],
                  let firstAsset = assets.first,
                  let downloadURL = firstAsset["browser_download_url"] as? String
            else {
                if !silent {
                    DispatchQueue.main.async { showUpToDate() }
                }
                return
            }

            let remoteVersion = tagName.hasPrefix("v") ? String(tagName.dropFirst()) : tagName
            let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"

            DispatchQueue.main.async {
                if compareVersions(remoteVersion, isNewerThan: currentVersion) {
                    showUpdateAvailable(version: remoteVersion, downloadURL: downloadURL)
                } else if !silent {
                    showUpToDate()
                }
            }
        }.resume()
    }

    private static func showUpToDate() {
        let alert = NSAlert()
        alert.messageText = "You're up to date!"
        alert.informativeText = "RingMyMac is running the latest version."
        alert.alertStyle = .informational
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private static func showUpdateAvailable(version: String, downloadURL: String) {
        let alert = NSAlert()
        alert.messageText = "Update Available"
        alert.informativeText = "RingMyMac v\(version) is available. Update now?"
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Update Now")
        alert.addButton(withTitle: "Later")

        if alert.runModal() == .alertFirstButtonReturn {
            performUpdate(downloadURL: downloadURL)
        }
    }

    private static func performUpdate(downloadURL: String) {
        guard let url = URL(string: downloadURL) else { return }
        guard let appPath = Bundle.main.bundlePath as String? else { return }

        let tmpDir = NSTemporaryDirectory()
        let zipPath = tmpDir + "RingMyMac_update.zip"
        let extractDir = tmpDir + "RingMyMac_update/"

        // Show progress
        let alert = NSAlert()
        alert.messageText = "Downloading update..."
        alert.informativeText = "Please wait."
        alert.addButton(withTitle: "")  // hidden
        alert.buttons.first?.isHidden = true

        // Download in background
        URLSession.shared.downloadTask(with: url) { tempURL, response, error in
            guard let tempURL = tempURL, error == nil else {
                DispatchQueue.main.async {
                    let err = NSAlert()
                    err.messageText = "Update Failed"
                    err.informativeText = error?.localizedDescription ?? "Download failed."
                    err.runModal()
                }
                return
            }

            do {
                let fm = FileManager.default

                // Move downloaded file to known path
                if fm.fileExists(atPath: zipPath) { try fm.removeItem(atPath: zipPath) }
                try fm.moveItem(at: tempURL, to: URL(fileURLWithPath: zipPath))

                // Clean extract dir
                if fm.fileExists(atPath: extractDir) { try fm.removeItem(atPath: extractDir) }
                try fm.createDirectory(atPath: extractDir, withIntermediateDirectories: true)

                // Unzip
                let unzip = Process()
                unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
                unzip.arguments = ["-xk", zipPath, extractDir]
                try unzip.run()
                unzip.waitUntilExit()

                guard unzip.terminationStatus == 0 else {
                    throw NSError(domain: "UpdateChecker", code: 1,
                                  userInfo: [NSLocalizedDescriptionKey: "Failed to extract update."])
                }

                // Find the .app in extracted dir
                let contents = try fm.contentsOfDirectory(atPath: extractDir)
                guard let appName = contents.first(where: { $0.hasSuffix(".app") }) else {
                    throw NSError(domain: "UpdateChecker", code: 2,
                                  userInfo: [NSLocalizedDescriptionKey: "No .app found in update."])
                }
                let newAppPath = extractDir + appName

                // Write updater script
                let scriptPath = tmpDir + "ringmymac_updater.sh"
                let script = """
                #!/bin/bash
                sleep 1
                rm -rf "\(appPath)"
                mv "\(newAppPath)" "\(appPath)"
                open "\(appPath)"
                rm -f "\(zipPath)"
                rm -rf "\(extractDir)"
                rm -- "$0"
                """
                try script.write(toFile: scriptPath, atomically: true, encoding: .utf8)

                // Make executable
                let chmod = Process()
                chmod.executableURL = URL(fileURLWithPath: "/bin/chmod")
                chmod.arguments = ["+x", scriptPath]
                try chmod.run()
                chmod.waitUntilExit()

                // Launch script and quit
                let launcher = Process()
                launcher.executableURL = URL(fileURLWithPath: "/bin/bash")
                launcher.arguments = [scriptPath]
                try launcher.run()

                DispatchQueue.main.async {
                    NSApp.terminate(nil)
                }
            } catch {
                DispatchQueue.main.async {
                    let err = NSAlert()
                    err.messageText = "Update Failed"
                    err.informativeText = error.localizedDescription
                    err.runModal()
                }
            }
        }.resume()
    }

    // MARK: - Version Comparison

    private static func compareVersions(_ remote: String, isNewerThan local: String) -> Bool {
        let r = remote.split(separator: ".").compactMap { Int($0) }
        let l = local.split(separator: ".").compactMap { Int($0) }
        for i in 0..<max(r.count, l.count) {
            let rv = i < r.count ? r[i] : 0
            let lv = i < l.count ? l[i] : 0
            if rv > lv { return true }
            if rv < lv { return false }
        }
        return false
    }
}
