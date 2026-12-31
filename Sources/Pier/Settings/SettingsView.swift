import SwiftUI
import AppKit
import ServiceManagement
import UniformTypeIdentifiers

struct SettingsView: View {
    var body: some View {
        TabView {
            WidgetsSettings().tabItem { Label("Widgets", systemImage: "square.grid.2x2") }
            AppsSettings().tabItem { Label("Apps", systemImage: "app.badge") }
            AppearanceSettings().tabItem { Label("Darstellung", systemImage: "paintbrush") }
            ProfilesSettings().tabItem { Label("Profile", systemImage: "person.2") }
            GeneralSettings().tabItem { Label("Allgemein", systemImage: "gearshape") }
        }
        .frame(minWidth: 620, minHeight: 500)
    }
}

struct WidgetsSettings: View {
    @ObservedObject var store = Store.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Ein- und ausschalten, per Ziehen sortieren. Gilt für das Profil „\(store.active.name)“.")
                .foregroundStyle(.secondary)
                .padding(.horizontal)
                .padding(.top, 12)
            List {
                ForEach($store.active.widgets) { $w in
                    HStack(spacing: 12) {
                        Image(systemName: w.kind.symbol)
                            .font(.system(size: 16))
                            .frame(width: 28, height: 28)
                            .background(RoundedRectangle(cornerRadius: 7).fill(Color.accentColor.opacity(w.enabled ? 0.2 : 0.06)))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(w.kind.title).font(.body.weight(.medium))
                            Text(w.kind.subtitle).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle("", isOn: $w.enabled).toggleStyle(.switch).labelsHidden()
                    }
                    .padding(.vertical, 3)
                }
                .onMove { from, to in store.active.widgets.move(fromOffsets: from, toOffset: to) }
            }
        }
    }
}

struct AppsSettings: View {
    @ObservedObject var store = Store.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Angeheftete Apps und Ordner. Du kannst sie auch direkt aufs Dock ziehen.")
                .foregroundStyle(.secondary)
            List {
                ForEach(store.active.pinned, id: \.self) { path in
                    HStack {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().frame(width: 26, height: 26)
                        Text(URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent)
                        Spacer()
                        Button { store.unpin(path) } label: { Image(systemName: "minus.circle.fill") }
                            .buttonStyle(.plain)
                            .foregroundStyle(.red)
                    }
                }
                .onMove { from, to in store.active.pinned.move(fromOffsets: from, toOffset: to) }
            }
            HStack {
                Button("App oder Ordner hinzufügen…", action: add)
                Button("Aus macOS-Dock übernehmen") { store.importFromSystemDock() }
                Spacer()
                Toggle("Laufende Apps anzeigen", isOn: $store.showRunning)
                Toggle("Papierkorb", isOn: $store.showTrash)
            }
        }
        .padding()
    }

    private func add() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application, .folder]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        if panel.runModal() == .OK { panel.urls.forEach { store.pin($0) } }
    }
}

struct AppearanceSettings: View {
    @ObservedObject var store = Store.shared

    var body: some View {
        Form {
            Section("Stil") {
                Picker("Hintergrund", selection: $store.active.appearance.style) {
                    ForEach(DockStyle.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                HStack {
                    Text("Akzentfarbe")
                    Slider(value: $store.active.appearance.accentHue, in: 0...1)
                    Circle().fill(store.active.appearance.accent).frame(width: 18, height: 18)
                }
                slider("Größe", $store.active.appearance.tileSize, 44...130)
                slider("Eckenradius", $store.active.appearance.cornerRadius, 6...40)
                slider("Abstand", $store.active.appearance.spacing, 2...18)
            }
            Section("Position") {
                Toggle("Automatisch ausblenden (wie das macOS-Dock)", isOn: $store.active.appearance.autoHide)
                Picker("Lage", selection: $store.active.appearance.position) {
                    ForEach(DockPosition.allCases) { Text($0.title).tag($0) }
                }
                if store.active.appearance.position != .floating {
                    Picker("Ausrichtung", selection: $store.active.appearance.alignment) {
                        ForEach(DockAlignment.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    slider("Abstand zum Rand", $store.active.appearance.offset, 0...80)
                } else {
                    Text("Am Griff links am Dock ziehen, um es zu verschieben.").foregroundStyle(.secondary)
                }
                Picker("Bildschirm", selection: $store.active.appearance.screenIndex) {
                    ForEach(Array(NSScreen.screens.enumerated()), id: \.offset) { i, screen in
                        Text(i == 0 ? "\(screen.localizedName) (Haupt)" : screen.localizedName).tag(i)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private func slider(_ label: String, _ v: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        HStack {
            Text(label)
            Slider(value: v, in: range)
            Text("\(Int(v.wrappedValue))").monospacedDigit().frame(width: 32, alignment: .trailing)
        }
    }
}

struct ProfilesSettings: View {
    @ObservedObject var store = Store.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Jedes Profil hat eigene Widgets, Apps und Darstellung. Umschalten auch übers Menüleisten-Symbol oder Rechtsklick aufs Dock.")
                .foregroundStyle(.secondary)
            List {
                ForEach($store.profiles) { $p in
                    HStack {
                        Image(systemName: p.id == store.activeID ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(p.id == store.activeID ? Color.accentColor : .secondary)
                            .onTapGesture { store.activate(p.id) }
                        TextField("Name", text: $p.name).textFieldStyle(.plain)
                        Spacer()
                        if p.id != store.activeID {
                            Button("Aktivieren") { store.activate(p.id) }
                        }
                        Button { store.deleteProfile(p.id) } label: { Image(systemName: "trash") }
                            .buttonStyle(.plain)
                            .disabled(store.profiles.count < 2)
                    }
                    .padding(.vertical, 3)
                }
            }
            Button("Neues Profil (Kopie vom aktuellen)") { store.addProfile() }
        }
        .padding()
    }
}

struct GeneralSettings: View {
    @ObservedObject var store = Store.shared
    @ObservedObject var events = EventsService.shared
    @State private var city = Store.shared.weatherCity
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var replaceDock = SystemDock.isReplaced
    @AppStorage("pier.showMenuBarIcon") private var menuBarIcon = false

    var body: some View {
        Form {
            Section("Systemdock") {
                Toggle("macOS-Dock ersetzen (dauerhaft ausblenden)", isOn: $replaceDock)
                    .onChange(of: replaceDock) { _, on in SystemDock.setReplaced(on) }
                Text("Blendet das normale Dock aus, Pier sitzt dann ganz unten. Ausschalten holt es zurück. Beim Beenden von Pier kommt das Dock automatisch wieder.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Wetter") {
                HStack {
                    TextField("Ort", text: $city).onSubmit(applyCity)
                    Button("Übernehmen", action: applyCity)
                }
            }
            Section("Fokus & Gesundheit") {
                Stepper("Fokus: \(store.focusMinutes) min", value: $store.focusMinutes, in: 5...90, step: 5)
                Stepper("Pause: \(store.breakMinutes) min", value: $store.breakMinutes, in: 1...30)
                Stepper("Trinkziel: \(store.waterGoal) Gläser", value: $store.waterGoal, in: 1...20)
            }
            Section("Zugriffe") {
                HStack {
                    Text("Kalender")
                    Spacer()
                    if events.calendarAccess { Text("erlaubt").foregroundStyle(.green) }
                    else { Button("Erlauben") { events.requestCalendar() } }
                }
                HStack {
                    Text("Erinnerungen")
                    Spacer()
                    if events.reminderAccess { Text("erlaubt").foregroundStyle(.green) }
                    else { Button("Erlauben") { events.requestReminders() } }
                }
                Text("Musik, Dunkelmodus und Ton fragen beim ersten Klick nach Automations-Zugriff.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Menüleiste") {
                Toggle("Symbol in der Menüleiste anzeigen", isOn: $menuBarIcon)
                Text("Einstellungen und Beenden gibt's auch per Rechtsklick aufs Dock. Ausgeblendetes Dock: Pier einfach nochmal starten.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Start") {
                Toggle("Bei der Anmeldung starten", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in
                        UserDefaults.standard.set(true, forKey: "pier.autostartDecided")
                        do { on ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister() }
                        catch { launchAtLogin = SMAppService.mainApp.status == .enabled }
                    }
            }
        }
        .formStyle(.grouped)
    }

    private func applyCity() {
        store.weatherCity = city
        Task { await WeatherService.shared.refresh() }
    }
}

/// Hides the macOS Dock by turning on auto-hide with a huge delay, the usual trick for Dock replacements.
enum SystemDock {
    private static let key = "pier.replacedDock"

    /// Paths of the apps and folders currently kept in the macOS Dock.
    static func importItems() -> [String] {
        guard let d = UserDefaults(suiteName: "com.apple.dock") else { return [] }
        let tiles = (d.array(forKey: "persistent-apps") ?? []) + (d.array(forKey: "persistent-others") ?? [])
        // Finder is always first in the macOS Dock but not stored in its prefs.
        let finder = "/System/Library/CoreServices/Finder.app"
        return [finder] + tiles.compactMap { tile in
            guard let t = tile as? [String: Any],
                  let data = t["tile-data"] as? [String: Any],
                  let file = data["file-data"] as? [String: Any],
                  let str = file["_CFURLString"] as? String,
                  let url = URL(string: str), url.isFileURL else { return nil }
            let path = url.path
            return FileManager.default.fileExists(atPath: path) ? path : nil
        }
    }

    static var isReplaced: Bool { UserDefaults.standard.bool(forKey: key) }

    static func setReplaced(_ on: Bool) {
        let d = UserDefaults.standard
        if on && !isReplaced {
            let prev = Shell.output("/usr/bin/defaults", ["read", "com.apple.dock", "autohide"])
            d.set(prev == "1", forKey: "pier.prevAutohide")
        }
        d.set(on, forKey: key)
        apply(on)
    }

    static func apply(_ on: Bool) {
        let prevAutohide = UserDefaults.standard.bool(forKey: "pier.prevAutohide")
        DispatchQueue.global().async {
            if on {
                _ = Shell.output("/usr/bin/defaults", ["write", "com.apple.dock", "autohide", "-bool", "true"])
                _ = Shell.output("/usr/bin/defaults", ["write", "com.apple.dock", "autohide-delay", "-float", "1000"])
                _ = Shell.output("/usr/bin/defaults", ["write", "com.apple.dock", "no-bouncing", "-bool", "true"])
            } else {
                _ = Shell.output("/usr/bin/defaults", ["delete", "com.apple.dock", "autohide-delay"])
                _ = Shell.output("/usr/bin/defaults", ["delete", "com.apple.dock", "no-bouncing"])
                _ = Shell.output("/usr/bin/defaults", ["write", "com.apple.dock", "autohide", "-bool", prevAutohide ? "true" : "false"])
            }
            _ = Shell.output("/usr/bin/killall", ["Dock"])
        }
    }

    /// Synchronous restore used when Pier quits.
    static func restoreForQuit() {
        guard isReplaced else { return }
        let prevAutohide = UserDefaults.standard.bool(forKey: "pier.prevAutohide")
        _ = Shell.output("/usr/bin/defaults", ["delete", "com.apple.dock", "autohide-delay"])
        _ = Shell.output("/usr/bin/defaults", ["delete", "com.apple.dock", "no-bouncing"])
        _ = Shell.output("/usr/bin/defaults", ["write", "com.apple.dock", "autohide", "-bool", prevAutohide ? "true" : "false"])
        _ = Shell.output("/usr/bin/killall", ["Dock"])
    }
}
