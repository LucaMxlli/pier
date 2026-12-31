import Foundation
import SwiftUI

enum WidgetKind: String, Codable, CaseIterable, Identifiable {
    case clock, weather, apps, nowPlaying, calendar, reminders, systemStats, battery
    case pomodoro, water, progress, notes, search, clipboard, toggles, shelf, colorPicker, screenshot

    var id: String { rawValue }

    var title: String {
        switch self {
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
    case glass, dark, light, tinted
    var id: String { rawValue }
    var title: String {
        switch self {
        case .glass: "Glas"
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
    var tileSize: Double = 74
    var cornerRadius: Double = 26
    var spacing: Double = 8
    var accentHue: Double = 0.58
    var position: DockPosition = .bottom
    var alignment: DockAlignment = .center
    var offset: Double = 6
    var screenIndex: Int = 0
    var floatingX: Double?
    var floatingY: Double?

    var accent: Color { Color(hue: accentHue, saturation: 0.72, brightness: 0.98) }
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
