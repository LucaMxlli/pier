import Foundation
import SwiftUI

enum WidgetKind: String, Codable, CaseIterable, Identifiable {
    case clock, weather, apps, nowPlaying, calendar, reminders, systemStats, battery
    case t3Agents
    case pomodoro, water, progress, notes, search, clipboard, toggles, shelf, colorPicker, screenshot

    var id: String { rawValue }

    var title: String {
        switch self {
        case .t3Agents: "T3 Agents"
        case .clock: "Uhr & Datum"
        case .weather: "Wetter"
        case .apps: "Apps & Ordner"
        case .nowPlaying: "Musik"
        case .calendar: "Termine"
        case .reminders: "Erinnerungen"
        case .systemStats: "System"
        case .battery: "Akku"
        case .pomodoro: "Pomodoro"
        case .water: "Wasser trinken"
        case .progress: "Fortschritt"
        case .notes: "Notiz"
        case .search: "Suche"
        case .clipboard: "Zwischenablage"
        case .toggles: "Schalter"
        case .shelf: "Datei-Ablage"
        case .colorPicker: "Farbpipette"
        case .screenshot: "Bildschirmfoto"
        }
    }

    var subtitle: String {
        switch self {
        case .t3Agents: "Welche T3-Code-Agents gerade arbeiten"
        case .clock: "Uhrzeit, Wochentag und Datum"
        case .weather: "Aktuelles Wetter und 3 Tage Vorschau (Open-Meteo)"
        case .apps: "Lieblings-Apps und Ordner, mit Laufanzeige"
        case .nowPlaying: "Steuert Musik und Spotify"
        case .calendar: "Die nächsten Termine aus Kalender"
        case .reminders: "Offene Erinnerungen abhaken"
        case .systemStats: "CPU, Arbeitsspeicher und Speicherplatz"
        case .battery: "Ladestand und Ladezustand"
        case .pomodoro: "25/5 Fokus-Timer"
        case .water: "Tägliches Trinkziel"
        case .progress: "Wie viel vom Tag, Monat und Jahr vorbei ist"
        case .notes: "Schnelle Notiz, wird gespeichert"
        case .search: "Apps starten oder im Web suchen"
        case .clipboard: "Verlauf der kopierten Texte"
        case .toggles: "Dunkelmodus, Ton, Schreibtisch, Display"
        case .shelf: "Dateien kurz ablegen und wieder rausziehen"
        case .colorPicker: "Farbe vom Bildschirm als Hex kopieren"
        case .screenshot: "Bereich aufnehmen"
        }
    }

    var symbol: String {
        switch self {
        case .t3Agents: "sparkles"
        case .clock: "clock"
        case .weather: "cloud.sun"
        case .apps: "square.grid.2x2"
        case .nowPlaying: "music.note"
        case .calendar: "calendar"
        case .reminders: "checklist"
        case .systemStats: "cpu"
        case .battery: "battery.75percent"
        case .pomodoro: "timer"
        case .water: "drop"
        case .progress: "chart.bar"
        case .notes: "note.text"
        case .search: "magnifyingglass"
        case .clipboard: "doc.on.clipboard"
        case .toggles: "switch.2"
        case .shelf: "tray"
        case .colorPicker: "eyedropper"
        case .screenshot: "camera.viewfinder"
        }
    }
}

struct WidgetConfig: Codable, Identifiable, Hashable {
    var id = UUID()
    var kind: WidgetKind
    var enabled: Bool = true
}

enum DockStyle: String, Codable, CaseIterable, Identifiable {
    case glass, clearGlass, dark, light, tinted
    var id: String { rawValue }
    var isGlass: Bool { self == .glass || self == .clearGlass }
    var title: String {
        switch self {
        case .glass: "Glas"
        case .clearGlass: "Glas klar"
        case .dark: "Dunkel"
        case .light: "Hell"
        case .tinted: "Farbig"
        }
    }
}

enum DockPosition: String, Codable, CaseIterable, Identifiable {
    case bottom, top, floating
    var id: String { rawValue }
    var title: String {
        switch self {
        case .bottom: "Unten (über dem Dock)"
        case .top: "Oben (unter der Menüleiste)"
        case .floating: "Frei schwebend"
        }
    }
}

enum DockAlignment: String, Codable, CaseIterable, Identifiable {
    case leading, center, trailing
    var id: String { rawValue }
    var title: String {
        switch self {
        case .leading: "Links"
        case .center: "Mitte"
        case .trailing: "Rechts"
        }
    }
}

struct Appearance: Codable, Equatable {
    var style: DockStyle = .glass
    var tileSize: Double = 56
    var cornerRadius: Double = 34
    var spacing: Double = 8
    var accentHue: Double = 0.58
    var position: DockPosition = .bottom
    var alignment: DockAlignment = .center
    var offset: Double = 4
    var screenIndex: Int = 0
    var floatingX: Double?
    var floatingY: Double?
    var autoHide: Bool = true

    var accent: Color { Color(hue: accentHue, saturation: 0.72, brightness: 0.98) }

    init() {}

    // Tolerant decoding so settings survive when new fields are added.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Appearance()
        style = (try? c.decodeIfPresent(DockStyle.self, forKey: .style)) ?? nil ?? d.style
        tileSize = (try? c.decodeIfPresent(Double.self, forKey: .tileSize)) ?? nil ?? d.tileSize
        cornerRadius = (try? c.decodeIfPresent(Double.self, forKey: .cornerRadius)) ?? nil ?? d.cornerRadius
        spacing = (try? c.decodeIfPresent(Double.self, forKey: .spacing)) ?? nil ?? d.spacing
        accentHue = (try? c.decodeIfPresent(Double.self, forKey: .accentHue)) ?? nil ?? d.accentHue
        position = (try? c.decodeIfPresent(DockPosition.self, forKey: .position)) ?? nil ?? d.position
        alignment = (try? c.decodeIfPresent(DockAlignment.self, forKey: .alignment)) ?? nil ?? d.alignment
        offset = (try? c.decodeIfPresent(Double.self, forKey: .offset)) ?? nil ?? d.offset
        screenIndex = (try? c.decodeIfPresent(Int.self, forKey: .screenIndex)) ?? nil ?? d.screenIndex
        floatingX = (try? c.decodeIfPresent(Double.self, forKey: .floatingX)) ?? nil
        floatingY = (try? c.decodeIfPresent(Double.self, forKey: .floatingY)) ?? nil
        autoHide = (try? c.decodeIfPresent(Bool.self, forKey: .autoHide)) ?? nil ?? d.autoHide
    }
}

struct Profile: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var widgets: [WidgetConfig]
    var appearance = Appearance()
    var pinned: [String] = []

    static func make(name: String, enabled: [WidgetKind], pinned: [String]) -> Profile {
        var list = enabled.map { WidgetConfig(kind: $0, enabled: true) }
        for k in WidgetKind.allCases where !enabled.contains(k) {
            list.append(WidgetConfig(kind: k, enabled: false))
        }
        return Profile(name: name, widgets: list, pinned: pinned)
    }
}
