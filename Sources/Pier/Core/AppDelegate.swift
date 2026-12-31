import AppKit
import ServiceManagement
import SwiftUI

// Private CoreGraphics call: lets a background app (Pier is never active) change the cursor.
@_silgen_name("_CGSDefaultConnection") private func _CGSDefaultConnection() -> Int32
@_silgen_name("CGSSetConnectionProperty")
private func CGSSetConnectionProperty(_ cid: Int32, _ target: Int32, _ key: CFString, _ value: CFTypeRef) -> Int32

/// Appends a line to ~/Library/Logs/Pier.log (start, quit reasons, signals) to diagnose disappearances.
enum PierLog {
    static let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Pier.log")
    static func write(_ msg: String) {
        let line = "\(ISO8601DateFormatter().string(from: Date())) [\(getpid())] \(msg)\n"
        guard let data = line.data(using: .utf8) else { return }
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile(); h.write(data); try? h.close()
        } else {
            try? data.write(to: url)
        }
    }
}

private var signalSources: [DispatchSourceSignal] = []

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        PierLog.write("start \(Bundle.main.bundlePath) parent=\(getppid())")
        if handOffToLaunchd() { return }
        for sig in [SIGTERM, SIGHUP, SIGINT] {
            signal(sig, SIG_IGN)
            let src = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            src.setEventHandler {
                PierLog.write("received signal \(sig), quitting")
                NSApp.terminate(nil)
            }
            src.resume()
            signalSources.append(src)
        }
        NSApp.setActivationPolicy(.accessory)
        let cid = _CGSDefaultConnection()
        _ = CGSSetConnectionProperty(cid, cid, "SetsCursorInBackground" as CFString, kCFBooleanTrue)
        MainActor.assumeIsolated {
            DockController.shared.start()
            ClipboardService.shared.start()
            RunningApps.shared.start()
            NowPlayingService.shared.start()
            T3AgentsService.shared.start()
        }
        updateStatusItem()
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.updateStatusItem()
        }
        if SystemDock.isReplaced { SystemDock.apply(true) }
        enableAutostartOnFirstInstall()
    }

    /// A dock should start with the Mac and must not stay gone: Pier runs as a launchd agent with
    /// KeepAlive, so launchd starts it at login and brings it back if it ever dies (a clean quit from
    /// the menu exits 0 and stays quit). Turning autostart off in Settings is remembered.
    private func enableAutostartOnFirstInstall() {
        guard Bundle.main.bundlePath.hasPrefix("/Applications/") else { return }
        if SMAppService.mainApp.status == .enabled { try? SMAppService.mainApp.unregister() }
        let old = SMAppService.agent(plistName: "app.pier.dock.agent.plist")
        if old.status != .notRegistered { try? old.unregister() }
        if !UserDefaults.standard.bool(forKey: "pier.autostartOff") && !Autostart.isOn { Autostart.set(true) }
    }

    /// Only the launchd-managed instance runs (it is the one that comes back after a crash). Opening
    /// Pier by hand just kicks that agent and exits; a second copy never runs alongside it.
    private func handOffToLaunchd() -> Bool {
        let label = "app.pier.dock.agent"
        let isAgent = ProcessInfo.processInfo.environment["XPC_SERVICE_NAME"] == label
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: "app.pier.dock")
            .filter { $0.processIdentifier != getpid() }
        if isAgent || !Autostart.isOn || !Bundle.main.bundlePath.hasPrefix("/Applications/") {
            if isAgent { others.forEach { $0.terminate() } }
            else if !others.isEmpty { PierLog.write("already running, exiting"); exit(0) }
            return false
        }
        if others.isEmpty {
            Autostart.kick()
        }
        PierLog.write("handed off to launchd agent")
        exit(0)
    }

    /// Launching Pier again (Spotlight, Finder) brings a hidden dock back.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        MainActor.assumeIsolated { Store.shared.visible = true }
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        PierLog.write("terminate")
        SystemDock.restoreForQuit()
    }

    /// The menu bar icon is optional (off by default); the dock's right-click menu covers everything.
    private func updateStatusItem() {
        let want = UserDefaults.standard.bool(forKey: "pier.showMenuBarIcon")
        if want, statusItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            item.button?.image = NSImage(systemSymbolName: "dock.rectangle", accessibilityDescription: "Pier")
            let menu = NSMenu()
            menu.delegate = self
            item.menu = menu
            statusItem = item
        } else if !want, let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        MainActor.assumeIsolated { rebuild(menu) }
    }

    @MainActor
    private func rebuild(_ menu: NSMenu) {
        menu.removeAllItems()
        let store = Store.shared
        let toggle = NSMenuItem(title: store.visible ? "Pier ausblenden" : "Pier einblenden",
                                action: #selector(toggleDock), keyEquivalent: "")
        toggle.target = self
        menu.addItem(toggle)
        menu.addItem(.separator())

        let header = NSMenuItem(title: "Profile", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        for p in store.profiles {
            let item = NSMenuItem(title: p.name, action: #selector(selectProfile(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = p.id
            item.state = p.id == store.activeID ? .on : .off
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let settings = NSMenuItem(title: "Einstellungen…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(NSMenuItem(title: "Pier beenden", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc private func toggleDock() {
        MainActor.assumeIsolated { Store.shared.visible.toggle() }
    }

    @objc private func selectProfile(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID else { return }
        MainActor.assumeIsolated { Store.shared.activate(id) }
    }

    @objc private func openSettings() {
        MainActor.assumeIsolated { SettingsWindow.shared.show() }
    }
}

@MainActor
final class SettingsWindow {
    static let shared = SettingsWindow()
    private var window: NSWindow?

    func show() {
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView()))
            w.title = "Pier"
            w.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            w.setContentSize(NSSize(width: 700, height: 560))
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

/// Autostart as a plain user LaunchAgent with KeepAlive: launchd starts Pier at login and brings it
/// back if it ever dies; a clean quit from the menu exits 0 and stays quit. (An SMAppService agent
/// would pin the launch constraint to one build's code hash, so every rebuild failed to start.)
enum Autostart {
    static let label = "app.pier.dock.agent"
    static var plistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }
    static var domain: String { "gui/\(getuid())" }
    static var isOn: Bool { FileManager.default.fileExists(atPath: plistURL.path) }

    @discardableResult static func set(_ on: Bool) -> Bool {
        UserDefaults.standard.set(!on, forKey: "pier.autostartOff")
        _ = Shell.output("/bin/launchctl", ["bootout", "\(domain)/\(label)"])
        if on {
            let plist: [String: Any] = [
                "Label": label,
                "ProgramArguments": ["/Applications/Pier.app/Contents/MacOS/Pier"],
                "RunAtLoad": true,
                "KeepAlive": ["SuccessfulExit": false],
                "ThrottleInterval": 5,
                "ProcessType": "Interactive",
                "LimitLoadToSessionType": "Aqua",
            ]
            try? FileManager.default.createDirectory(at: plistURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            (plist as NSDictionary).write(to: plistURL, atomically: true)
            _ = Shell.output("/bin/launchctl", ["bootstrap", domain, plistURL.path])
        } else {
            try? FileManager.default.removeItem(at: plistURL)
        }
        return isOn
    }

    /// Starts the agent (loading it first if launchd forgot it).
    static func kick() {
        if Shell.output("/bin/launchctl", ["print", "\(domain)/\(label)"]).isEmpty {
            _ = Shell.output("/bin/launchctl", ["bootstrap", domain, plistURL.path])
        }
        _ = Shell.output("/bin/launchctl", ["kickstart", "\(domain)/\(label)"])
    }
}
