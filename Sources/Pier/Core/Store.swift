import Foundation
import SwiftUI
import Combine

@MainActor
final class Store: ObservableObject {
    static let shared = Store()

    @Published var profiles: [Profile] { didSet { save() } }
    @Published var activeID: UUID { didSet { save() } }
    @Published var weatherCity: String { didSet { save() } }
    @Published var note: String { didSet { save() } }
    @Published var waterGoal: Int { didSet { save() } }
    @Published var focusMinutes: Int { didSet { save() } }
    @Published var breakMinutes: Int { didSet { save() } }
    @Published var showRunning: Bool { didSet { defaults.set(showRunning, forKey: "pier.showRunning") } }
    @Published var showTrash: Bool { didSet { defaults.set(showTrash, forKey: "pier.showTrash") } }
    @Published var visible: Bool = true

    private let defaults = UserDefaults.standard
    private var loading = true

    private struct Saved: Codable {
        var profiles: [Profile]
        var activeID: UUID
        var weatherCity: String
        var note: String
        var waterGoal: Int
        var focusMinutes: Int
        var breakMinutes: Int
    }

    private init() {
        showRunning = UserDefaults.standard.object(forKey: "pier.showRunning") as? Bool ?? true
        showTrash = UserDefaults.standard.object(forKey: "pier.showTrash") as? Bool ?? true
        if let data = defaults.data(forKey: "pier.state"),
           let s = try? JSONDecoder().decode(Saved.self, from: data), !s.profiles.isEmpty {
            profiles = s.profiles.map(Store.migrate)
            activeID = s.profiles.contains { $0.id == s.activeID } ? s.activeID : s.profiles[0].id
            weatherCity = s.weatherCity
            note = s.note
            waterGoal = s.waterGoal
            focusMinutes = s.focusMinutes
            breakMinutes = s.breakMinutes
        } else {
            let apps = Store.defaultPinned()
            let main = Profile.make(name: "Standard",
                                    enabled: [.clock, .weather, .apps, .t3Agents, .nowPlaying, .calendar, .systemStats, .pomodoro],
                                    pinned: apps)
            var focus = Profile.make(name: "Fokus",
                                     enabled: [.clock, .pomodoro, .reminders, .water, .notes, .progress],
                                     pinned: [])
            focus.appearance.style = .tinted
            focus.appearance.accentHue = 0.36
            profiles = [main, focus]
            activeID = main.id
            weatherCity = "Wien"
            note = ""
            waterGoal = 8
            focusMinutes = 25
            breakMinutes = 5
        }
        loading = false
    }

    var active: Profile {
        get { profiles.first { $0.id == activeID } ?? profiles[0] }
        set {
            if let i = profiles.firstIndex(where: { $0.id == newValue.id }) { profiles[i] = newValue }
        }
    }

    var enabledWidgets: [WidgetConfig] { active.widgets.filter(\.enabled) }

    func activate(_ id: UUID) { activeID = id }

    func addProfile() {
        var copy = active
        copy.id = UUID()
        copy.name = "Profil \(profiles.count + 1)"
        copy.widgets = copy.widgets.map { var w = $0; w.id = UUID(); return w }
        profiles.append(copy)
        activeID = copy.id
    }

    func deleteProfile(_ id: UUID) {
        guard profiles.count > 1 else { return }
        profiles.removeAll { $0.id == id }
        if activeID == id { activeID = profiles[0].id }
    }

    func setWidget(_ kind: WidgetKind, enabled: Bool) {
        var p = active
        guard let i = p.widgets.firstIndex(where: { $0.kind == kind }) else { return }
        p.widgets[i].enabled = enabled
        // Re-added widgets go to the end so they show up where you expect them.
        if enabled { p.widgets.append(p.widgets.remove(at: i)) }
        active = p
    }

    func pin(_ url: URL) {
        var p = active
        guard !p.pinned.contains(url.path) else { return }
        p.pinned.append(url.path)
        active = p
    }

    func unpin(_ path: String) {
        var p = active
        p.pinned.removeAll { $0 == path }
        active = p
    }

    func setFloatingOrigin(_ point: CGPoint) {
        var p = active
        p.appearance.floatingX = point.x
        p.appearance.floatingY = point.y
        active = p
    }

    private func save() {
        guard !loading else { return }
        let s = Saved(profiles: profiles, activeID: activeID, weatherCity: weatherCity, note: note,
                      waterGoal: waterGoal, focusMinutes: focusMinutes, breakMinutes: breakMinutes)
        if let data = try? JSONEncoder().encode(s) { defaults.set(data, forKey: "pier.state") }
    }

    /// Adds widget kinds introduced after the profile was saved.
    private static func migrate(_ p: Profile) -> Profile {
        var p = p
        // T3 Agents arrived later: put it right after the apps in the main profile.
        if !p.widgets.contains(where: { $0.kind == .t3Agents }) && p.name == "Standard",
           let i = p.widgets.firstIndex(where: { $0.kind == .apps }) {
            p.widgets.insert(WidgetConfig(kind: .t3Agents, enabled: true), at: i + 1)
        }
        for k in WidgetKind.allCases where !p.widgets.contains(where: { $0.kind == k }) {
            p.widgets.append(WidgetConfig(kind: k, enabled: false))
        }
        return p
    }

    private static func defaultPinned() -> [String] {
        let fromDock = SystemDock.importItems()
        if !fromDock.isEmpty { return fromDock }
        return ["/System/Library/CoreServices/Finder.app", "/System/Applications/Mail.app"]
            .filter { FileManager.default.fileExists(atPath: $0) }
    }

    func importFromSystemDock() {
        let items = SystemDock.importItems()
        guard !items.isEmpty else { return }
        var p = active
        p.pinned = items
        active = p
    }
}
