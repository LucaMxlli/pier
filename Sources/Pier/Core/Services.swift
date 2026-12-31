import AppKit
import SwiftUI
import EventKit
import IOKit.ps
import Darwin

// MARK: - Weather (Open-Meteo, no API key)

struct DayForecast: Identifiable {
    let id = UUID()
    let date: Date
    let code: Int
    let max: Double
    let min: Double
}

@MainActor
final class WeatherService: ObservableObject {
    static let shared = WeatherService()
    @Published var place = ""
    @Published var temperature: Double?
    @Published var code = 0
    @Published var isDay = true
    @Published var days: [DayForecast] = []
    @Published var failed = false
    private var task: Task<Void, Never>?
    private var loadedCity = ""

    func start() {
        guard task == nil else { return }
        task = Task {
            while !Task.isCancelled {
                await refresh()
                try? await Task.sleep(for: .seconds(900))
            }
        }
    }

    func refreshIfCityChanged() {
        if Store.shared.weatherCity != loadedCity { Task { await refresh() } }
    }

    private struct GeoResponse: Decodable {
        struct R: Decodable { let name: String; let latitude: Double; let longitude: Double }
        let results: [R]?
    }

    private struct ForecastResponse: Decodable {
        struct Current: Decodable { let temperature_2m: Double; let weather_code: Int; let is_day: Int }
        struct Daily: Decodable {
            let time: [String]; let weather_code: [Int]
            let temperature_2m_max: [Double]; let temperature_2m_min: [Double]
        }
        let current: Current
        let daily: Daily
    }

    func refresh() async {
        let city = Store.shared.weatherCity.trimmingCharacters(in: .whitespaces)
        guard !city.isEmpty else { return }
        do {
            var geo = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
            geo.queryItems = [.init(name: "name", value: city), .init(name: "count", value: "1"),
                              .init(name: "language", value: "de")]
            let (gd, _) = try await URLSession.shared.data(from: geo.url!)
            guard let r = try JSONDecoder().decode(GeoResponse.self, from: gd).results?.first else {
                failed = true; return
            }
            var fc = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
            fc.queryItems = [
                .init(name: "latitude", value: String(r.latitude)),
                .init(name: "longitude", value: String(r.longitude)),
                .init(name: "current", value: "temperature_2m,weather_code,is_day"),
                .init(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min"),
                .init(name: "timezone", value: "auto"),
                .init(name: "forecast_days", value: "4"),
            ]
            let (fd, _) = try await URLSession.shared.data(from: fc.url!)
            let f = try JSONDecoder().decode(ForecastResponse.self, from: fd)
            let df = DateFormatter()
            df.dateFormat = "yyyy-MM-dd"
            place = r.name
            temperature = f.current.temperature_2m
            code = f.current.weather_code
            isDay = f.current.is_day == 1
            days = f.daily.time.indices.dropFirst().compactMap { i in
                guard let d = df.date(from: f.daily.time[i]) else { return nil }
                return DayForecast(date: d, code: f.daily.weather_code[i],
                                   max: f.daily.temperature_2m_max[i], min: f.daily.temperature_2m_min[i])
            }
            loadedCity = city
            failed = false
        } catch {
            failed = true
        }
    }

    static func symbol(_ code: Int, day: Bool = true) -> String {
        switch code {
        case 0: day ? "sun.max.fill" : "moon.stars.fill"
        case 1, 2: day ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: "cloud.fill"
        case 45, 48: "cloud.fog.fill"
        case 51...57: "cloud.drizzle.fill"
        case 61...67, 80...82: "cloud.rain.fill"
        case 71...77, 85, 86: "cloud.snow.fill"
        case 95...99: "cloud.bolt.rain.fill"
        default: "cloud.fill"
        }
    }
}

// MARK: - Now Playing (Music & Spotify via AppleScript)

@MainActor
final class NowPlayingService: ObservableObject {
    static let shared = NowPlayingService()
    @Published var title = ""
    @Published var artist = ""
    @Published var playing = false
    @Published var position: Double = 0
    @Published var duration: Double = 0
    @Published var artwork: NSImage?
    @Published var player: String?   // "Music" or "Spotify"
    private var task: Task<Void, Never>?
    private var artworkKey = ""

    func start() {
        guard task == nil else { return }
        task = Task {
            while !Task.isCancelled {
                await poll()
                try? await Task.sleep(for: .seconds(1.5))
            }
        }
    }

    private func isRunning(_ bundleID: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    private func poll() async {
        // Never launch a player just by asking it for its state.
        let candidates = [("Spotify", "com.spotify.client"), ("Music", "com.apple.Music")].filter { isRunning($0.1) }
        var best: (String, [String])?
        for (name, _) in candidates {
            let script = """
            tell application "\(name)"
                if player state is stopped then return "stopped"
                set t to current track
                return (player state as string) & "|#|" & (name of t) & "|#|" & (artist of t) & "|#|" & (player position as string) & "|#|" & (duration of t as string)
            end tell
            """
            guard let out = await Shell.appleScript(script)?.stringValue, out != "stopped" else { continue }
            let parts = out.components(separatedBy: "|#|")
            guard parts.count == 5 else { continue }
            if best == nil || parts[0] == "playing" { best = (name, parts) }
            if parts[0] == "playing" { break }
        }
        guard let (name, p) = best else {
            player = nil; playing = false; title = ""; artist = ""; artwork = nil; artworkKey = ""
            return
        }
        player = name
        playing = p[0] == "playing"
        title = p[1]
        artist = p[2]
        position = Double(p[3].replacingOccurrences(of: ",", with: ".")) ?? 0
        var dur = Double(p[4].replacingOccurrences(of: ",", with: ".")) ?? 0
        if name == "Spotify" { dur /= 1000 }
        duration = dur
        let key = name + title + artist
        if key != artworkKey {
            artworkKey = key
            artwork = nil
            await loadArtwork(player: name)
        }
    }

    private func loadArtwork(player name: String) async {
        if name == "Music" {
            let d = await Shell.appleScript("tell application \"Music\" to get raw data of artwork 1 of current track")
            if let data = d?.data, let img = NSImage(data: data) { artwork = img }
        } else {
            if let s = await Shell.appleScript("tell application \"Spotify\" to get artwork url of current track")?.stringValue,
               let url = URL(string: s),
               let (data, _) = try? await URLSession.shared.data(from: url) {
                artwork = NSImage(data: data)
            }
        }
    }

    func command(_ cmd: String) {
        guard let name = player else {
            NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Music.app"))
            return
        }
        Task {
            _ = await Shell.appleScript("tell application \"\(name)\" to \(cmd)")
            await poll()
        }
    }
}

// MARK: - System stats

@MainActor
final class SystemStats: ObservableObject {
    static let shared = SystemStats()
    @Published var cpu: Double = 0
    @Published var memory: Double = 0
    @Published var memoryUsedGB: Double = 0
    @Published var disk: Double = 0
    @Published var diskFreeGB: Double = 0
    @Published var battery: Double?
    @Published var charging = false
    @Published var onAC = false
    private var task: Task<Void, Never>?
    private var prev: [UInt32]?

    func start() {
        guard task == nil else { return }
        task = Task {
            while !Task.isCancelled {
                sample()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func sample() {
        // CPU
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.stride / MemoryLayout<integer_t>.stride)
        let r = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        if r == KERN_SUCCESS {
            let t = [info.cpu_ticks.0, info.cpu_ticks.1, info.cpu_ticks.2, info.cpu_ticks.3]
            if let p = prev {
                let d = zip(t, p).map { Double($0 &- $1) }
                let total = d.reduce(0, +)
                if total > 0 { cpu = (total - d[2]) / total }
            }
            prev = t
        }

        // Memory
        var vm = vm_statistics64()
        var vmCount = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let vr = withUnsafeMutablePointer(to: &vm) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(vmCount)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &vmCount)
            }
        }
        if vr == KERN_SUCCESS {
            let page = UInt64(getpagesize())
            let used = (UInt64(vm.active_count) + UInt64(vm.wire_count) + UInt64(vm.compressor_page_count)) * page
            let total = ProcessInfo.processInfo.physicalMemory
            memory = Double(used) / Double(total)
            memoryUsedGB = Double(used) / 1_073_741_824
        }

        // Disk
        let home = URL(fileURLWithPath: NSHomeDirectory())
        if let v = try? home.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]),
           let total = v.volumeTotalCapacity, let free = v.volumeAvailableCapacityForImportantUsage, total > 0 {
            disk = 1 - Double(free) / Double(total)
            diskFreeGB = Double(free) / 1_000_000_000
        }

        // Battery
        if let snap = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let list = IOPSCopyPowerSourcesList(snap)?.takeRetainedValue() as? [CFTypeRef] {
            var found = false
            for ps in list {
                guard let d = IOPSGetPowerSourceDescription(snap, ps)?.takeUnretainedValue() as? [String: Any],
                      let cap = d[kIOPSCurrentCapacityKey] as? Int,
                      let max = d[kIOPSMaxCapacityKey] as? Int, max > 0 else { continue }
                battery = Double(cap) / Double(max)
                charging = d[kIOPSIsChargingKey] as? Bool ?? false
                onAC = (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
                found = true
            }
            if !found { battery = nil }
        }
    }
}

// MARK: - Calendar & Reminders

@MainActor
final class EventsService: ObservableObject {
    static let shared = EventsService()
    let store = EKEventStore()
    @Published var events: [EKEvent] = []
    @Published var reminders: [EKReminder] = []
    @Published var calendarAccess = EKEventStore.authorizationStatus(for: .event) == .fullAccess
    @Published var reminderAccess = EKEventStore.authorizationStatus(for: .reminder) == .fullAccess
    private var started = false

    func start() {
        guard !started else { return }
        started = true
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { _ in
            Task { @MainActor in EventsService.shared.reload() }
        }
        Task {
            while true {
                reload()
                try? await Task.sleep(for: .seconds(120))
            }
        }
    }

    func requestCalendar() {
        store.requestFullAccessToEvents { granted, _ in
            Task { @MainActor in
                EventsService.shared.calendarAccess = granted
                EventsService.shared.reload()
            }
        }
    }

    func requestReminders() {
        store.requestFullAccessToReminders { granted, _ in
            Task { @MainActor in
                EventsService.shared.reminderAccess = granted
                EventsService.shared.reload()
            }
        }
    }

    func reload() {
        calendarAccess = EKEventStore.authorizationStatus(for: .event) == .fullAccess
        reminderAccess = EKEventStore.authorizationStatus(for: .reminder) == .fullAccess
        if calendarAccess {
            let now = Date()
            let end = Calendar.current.date(byAdding: .day, value: 3, to: Calendar.current.startOfDay(for: now))!
            let pred = store.predicateForEvents(withStart: now, end: end, calendars: nil)
            events = store.events(matching: pred)
                .filter { !$0.isAllDay || Calendar.current.isDateInToday($0.startDate) }
                .sorted { $0.startDate < $1.startDate }
        }
        if reminderAccess {
            let pred = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
            store.fetchReminders(matching: pred) { list in
                let sorted = (list ?? []).sorted {
                    ($0.dueDateComponents?.date ?? .distantFuture) < ($1.dueDateComponents?.date ?? .distantFuture)
                }
                Task { @MainActor in EventsService.shared.reminders = sorted }
            }
        }
    }

    func complete(_ r: EKReminder) {
        r.isCompleted = true
        try? store.save(r, commit: true)
        reminders.removeAll { $0.calendarItemIdentifier == r.calendarItemIdentifier }
    }
}

// MARK: - Clipboard history

@MainActor
final class ClipboardService: ObservableObject {
    static let shared = ClipboardService()
    @Published var items: [String] = []
    private var lastChange = NSPasteboard.general.changeCount
    private var task: Task<Void, Never>?

    func start() {
        guard task == nil else { return }
        if let s = NSPasteboard.general.string(forType: .string) { items = [s] }
        task = Task {
            while !Task.isCancelled {
                check()
                try? await Task.sleep(for: .milliseconds(700))
            }
        }
    }

    private func check() {
        let pb = NSPasteboard.general
        guard pb.changeCount != lastChange else { return }
        lastChange = pb.changeCount
        guard let s = pb.string(forType: .string), !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        items.removeAll { $0 == s }
        items.insert(s, at: 0)
        if items.count > 25 { items.removeLast(items.count - 25) }
    }

    func copy(_ s: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(s, forType: .string)
    }

    func clear() { items.removeAll() }
}

// MARK: - Running apps

@MainActor
final class RunningApps: ObservableObject {
    static let shared = RunningApps()
    @Published var paths: Set<String> = []
    /// Regular (Dock-visible) apps in launch order, excluding Pier itself.
    @Published var regular: [URL] = []

    func start() {
        update()
        let nc = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            nc.addObserver(forName: name, object: nil, queue: .main) { _ in
                Task { @MainActor in RunningApps.shared.update() }
            }
        }
    }

    func update() {
        let apps = NSWorkspace.shared.runningApplications
        paths = Set(apps.compactMap { $0.bundleURL?.path })
        let me = Bundle.main.bundleURL
        regular = apps.filter { $0.activationPolicy == .regular }.compactMap(\.bundleURL).filter { $0 != me }
    }

    func activate(_ url: URL) {
        if let app = NSWorkspace.shared.runningApplications.first(where: { $0.bundleURL == url }) {
            if app.isActive { app.hide() } else { app.unhide(); app.activate() }
        } else {
            NSWorkspace.shared.open(url)
        }
    }
}

// MARK: - Pomodoro

@MainActor
final class PomodoroModel: ObservableObject {
    static let shared = PomodoroModel()
    @Published var remaining: Int = 25 * 60
    @Published var running = false
    @Published var onBreak = false
    @Published var completed = 0
    private var task: Task<Void, Never>?

    var total: Int { (onBreak ? Store.shared.breakMinutes : Store.shared.focusMinutes) * 60 }
    var progress: Double { total == 0 ? 0 : 1 - Double(remaining) / Double(total) }

    init() { remaining = Store.shared.focusMinutes * 60 }

    func toggle() {
        running.toggle()
        if running {
            task = Task {
                while !Task.isCancelled && running {
                    try? await Task.sleep(for: .seconds(1))
                    guard running else { break }
                    tick()
                }
            }
        } else {
            task?.cancel()
        }
    }

    func reset() {
        running = false
        task?.cancel()
        onBreak = false
        remaining = Store.shared.focusMinutes * 60
    }

    func skip() {
        onBreak.toggle()
        remaining = total
    }

    private func tick() {
        remaining -= 1
        if remaining <= 0 {
            if !onBreak { completed += 1 }
            NSSound(named: onBreak ? "Hero" : "Glass")?.play()
            onBreak.toggle()
            remaining = total
        }
    }
}

// MARK: - Water

@MainActor
final class WaterModel: ObservableObject {
    static let shared = WaterModel()
    @Published var count: Int { didSet { persist() } }
    private var day: String

    private static func today() -> String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; return f.string(from: Date())
    }

    init() {
        let d = UserDefaults.standard
        day = d.string(forKey: "water.day") ?? WaterModel.today()
        count = day == WaterModel.today() ? d.integer(forKey: "water.count") : 0
    }

    func add(_ n: Int = 1) {
        rollover()
        count = max(0, count + n)
        if count == Store.shared.waterGoal { NSSound(named: "Purr")?.play() }
    }

    func rollover() {
        let t = WaterModel.today()
        if t != day { day = t; count = 0 }
    }

    private func persist() {
        UserDefaults.standard.set(count, forKey: "water.count")
        UserDefaults.standard.set(day, forKey: "water.day")
    }
}

// MARK: - Shelf & color picker

@MainActor
final class ShelfModel: ObservableObject {
    static let shared = ShelfModel()
    @Published var files: [URL] = []
    func add(_ url: URL) { if !files.contains(url) { files.append(url) } }
    func remove(_ url: URL) { files.removeAll { $0 == url } }
}

@MainActor
final class ColorModel: ObservableObject {
    static let shared = ColorModel()
    @Published var recent: [String] = UserDefaults.standard.stringArray(forKey: "colors.recent") ?? []
    private let sampler = NSColorSampler()

    func pick() {
        sampler.show { color in
            guard let c = color?.usingColorSpace(.sRGB) else { return }
            let hex = String(format: "#%02X%02X%02X",
                             Int(round(c.redComponent * 255)), Int(round(c.greenComponent * 255)), Int(round(c.blueComponent * 255)))
            Task { @MainActor in
                let m = ColorModel.shared
                ClipboardService.shared.copy(hex)
                m.recent.removeAll { $0 == hex }
                m.recent.insert(hex, at: 0)
                m.recent = Array(m.recent.prefix(6))
                UserDefaults.standard.set(m.recent, forKey: "colors.recent")
            }
        }
    }
}

extension Color {
    init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}
