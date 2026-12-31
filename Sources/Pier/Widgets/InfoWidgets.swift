import SwiftUI
import EventKit

struct ClockWidget: View {
    @Environment(\.dockScale) private var s
    @Environment(\.dockCompact) private var compact
    var body: some View {
        if compact {
            Tile(units: 1.45) {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(ctx.date, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
                            .font(.system(size: 19, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                        Text(ctx.date, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        } else {
            full
        }
    }

    private var full: some View {
        Tile(units: 1.6) {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                VStack(alignment: .leading, spacing: 2 * s) {
                    Text(ctx.date, format: .dateTime.weekday(.wide))
                        .font(.system(size: 11 * s, weight: .semibold))
                        .foregroundStyle(.tint)
                        .lineLimit(1)
                    Text(ctx.date, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
                        .font(.system(size: 30 * s, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    Text(ctx.date, format: .dateTime.day().month(.wide))
                        .font(.system(size: 11 * s, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

struct WeatherWidget: View {
    @ObservedObject var w = WeatherService.shared
    @Environment(\.dockScale) private var s
    @Environment(\.dockCompact) private var compact

    var body: some View {
        Group {
            if compact {
                Tile(units: 1.45) {
                    HStack(spacing: 6) {
                        Image(systemName: WeatherService.symbol(w.code, day: w.isDay))
                            .symbolRenderingMode(.multicolor)
                            .font(.system(size: 18))
                        VStack(alignment: .leading, spacing: 0) {
                            Text(w.temperature.map { "\(Int($0.rounded()))°" } ?? "–")
                                .font(.system(size: 17, weight: .semibold, design: .rounded))
                            Text(w.place.isEmpty ? "Wetter" : w.place)
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                }
                .help(w.days.prefix(3).map {
                    "\($0.date.formatted(.dateTime.weekday(.abbreviated))): \(Int($0.max.rounded()))° / \(Int($0.min.rounded()))°"
                }.joined(separator: "\n"))
            } else {
                full
            }
        }
        .onAppear { w.start() }
    }

    private var full: some View {
        Tile(units: 2.1) {
            HStack(spacing: 8 * s) {
                VStack(alignment: .leading, spacing: 2 * s) {
                    SmallLabel(text: w.place.isEmpty ? "Wetter" : w.place)
                    HStack(spacing: 5 * s) {
                        Image(systemName: WeatherService.symbol(w.code, day: w.isDay))
                            .symbolRenderingMode(.multicolor)
                            .font(.system(size: 22 * s))
                        Text(w.temperature.map { "\(Int($0.rounded()))°" } ?? (w.failed ? "–" : "…"))
                            .font(.system(size: 28 * s, weight: .bold, design: .rounded))
                            .lineLimit(1)
                    }
                    if let today = w.days.first {
                        Text("Morgen \(Int(today.max.rounded()))° / \(Int(today.min.rounded()))°")
                            .font(.system(size: 9.5 * s))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                VStack(spacing: 4 * s) {
                    ForEach(w.days.prefix(3)) { d in
                        HStack(spacing: 4 * s) {
                            Text(d.date, format: .dateTime.weekday(.abbreviated))
                                .font(.system(size: 9.5 * s, weight: .medium))
                                .foregroundStyle(.secondary)
                                .frame(width: 22 * s, alignment: .leading)
                            Image(systemName: WeatherService.symbol(d.code))
                                .symbolRenderingMode(.multicolor)
                                .font(.system(size: 10 * s))
                                .frame(width: 14 * s)
                            Text("\(Int(d.max.rounded()))°")
                                .font(.system(size: 10 * s, weight: .semibold))
                                .monospacedDigit()
                        }
                    }
                }
            }
        }
        .help("Ort in den Einstellungen ändern")
    }
}

struct CalendarWidget: View {
    @ObservedObject var ev = EventsService.shared
    @Environment(\.dockScale) private var s
    @Environment(\.dockCompact) private var compact

    var body: some View {
        Group {
            if compact { compactBody } else { full }
        }
        .onAppear { ev.start() }
        .clickable()
        .onTapGesture { NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Calendar.app")) }
    }

    private var compactBody: some View {
        Tile(units: 2.3) {
            HStack(spacing: 8) {
                TimelineView(.periodic(from: .now, by: 60)) { ctx in
                    VStack(spacing: -1) {
                        Text(ctx.date, format: .dateTime.weekday(.abbreviated))
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(.red)
                            .textCase(.uppercase)
                        Text(ctx.date, format: .dateTime.day())
                            .font(.system(size: 18, weight: .medium, design: .rounded))
                    }
                    .frame(width: 26)
                }
                VStack(alignment: .leading, spacing: 1) {
                    if !ev.calendarAccess {
                        Button("Kalender erlauben") { ev.requestCalendar() }
                            .buttonStyle(.plain)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.tint)
                    } else if let e = ev.events.first {
                        Text(e.title ?? "")
                            .font(.system(size: 11.5, weight: .semibold))
                            .lineLimit(1)
                        Text(longTimeLabel(e))
                            .font(.system(size: 9.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else {
                        Text("Keine Termine")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .help(ev.events.prefix(6).map { "\(longTimeLabel($0)): \($0.title ?? "")" }.joined(separator: "\n"))
    }

    private func longTimeLabel(_ e: EKEvent) -> String {
        let cal = Calendar.current
        let time = e.isAllDay ? "ganztägig" : e.startDate.formatted(.dateTime.hour().minute())
        // The date block already says "today", so today's events only show the time.
        if cal.isDateInToday(e.startDate) { return time }
        let day = cal.isDateInTomorrow(e.startDate) ? "Morgen" : e.startDate.formatted(.dateTime.weekday(.abbreviated))
        return "\(day), \(time)"
    }

    private var full: some View {
        Tile(units: 2.6) {
            VStack(alignment: .leading, spacing: 4 * s) {
                HStack {
                    SmallLabel(text: "Termine")
                    Spacer()
                    Text(Date(), format: .dateTime.day().month(.abbreviated))
                        .font(.system(size: 9.5 * s, weight: .semibold))
                        .foregroundStyle(.tint)
                }
                if !ev.calendarAccess {
                    Spacer(minLength: 0)
                    Button("Kalender-Zugriff erlauben") { ev.requestCalendar() }
                        .font(.system(size: 11 * s))
                    Spacer(minLength: 0)
                } else if ev.events.isEmpty {
                    Spacer(minLength: 0)
                    Label("Keine Termine", systemImage: "checkmark.circle")
                        .font(.system(size: 12 * s, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                } else {
                    ForEach(ev.events.prefix(3), id: \.calendarItemIdentifier) { e in
                        HStack(spacing: 5 * s) {
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(Color(nsColor: e.calendar.color ?? .systemBlue))
                                .frame(width: 3 * s, height: 12 * s)
                            Text(timeLabel(e))
                                .font(.system(size: 9.5 * s, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .frame(width: 38 * s, alignment: .leading)
                            Text(e.title ?? "")
                                .font(.system(size: 10.5 * s, weight: .medium))
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func timeLabel(_ e: EKEvent) -> String {
        if e.isAllDay { return "ganzt." }
        let cal = Calendar.current
        if cal.isDateInToday(e.startDate) { return e.startDate.formatted(.dateTime.hour().minute()) }
        if cal.isDateInTomorrow(e.startDate) { return "morgen" }
        return e.startDate.formatted(.dateTime.weekday(.abbreviated))
    }
}

struct RemindersWidget: View {
    @ObservedObject var ev = EventsService.shared
    @Environment(\.dockScale) private var s

    var body: some View {
        Tile(units: 2.6) {
            VStack(alignment: .leading, spacing: 4 * s) {
                HStack {
                    SmallLabel(text: "Erinnerungen")
                    Spacer()
                    if ev.reminderAccess {
                        Text("\(ev.reminders.count)")
                            .font(.system(size: 9.5 * s, weight: .bold))
                            .foregroundStyle(.tint)
                    }
                }
                if !ev.reminderAccess {
                    Spacer(minLength: 0)
                    Button("Zugriff erlauben") { ev.requestReminders() }
                        .font(.system(size: 11 * s))
                    Spacer(minLength: 0)
                } else if ev.reminders.isEmpty {
                    Spacer(minLength: 0)
                    Label("Alles erledigt", systemImage: "party.popper")
                        .font(.system(size: 12 * s, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                } else {
                    ForEach(ev.reminders.prefix(3), id: \.calendarItemIdentifier) { r in
                        HStack(spacing: 5 * s) {
                            Button {
                                withAnimation { ev.complete(r) }
                            } label: {
                                Image(systemName: "circle")
                                    .font(.system(size: 11 * s))
                                    .foregroundStyle(Color(nsColor: r.calendar.color ?? .systemOrange))
                            }
                            .buttonStyle(.plain)
                            Text(r.title ?? "")
                                .font(.system(size: 10.5 * s, weight: .medium))
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .onAppear { ev.start() }
    }
}

struct SystemStatsWidget: View {
    @ObservedObject var st = SystemStats.shared
    @Environment(\.dockScale) private var s
    @Environment(\.dockCompact) private var compact

    var body: some View {
        Tile(units: compact ? 2 : 2.2) {
            HStack(spacing: compact ? 6 : 8 * s) {
                gauge("CPU", st.cpu, .green)
                gauge("RAM", st.memory, .orange)
                gauge("SSD", st.disk, .blue)
            }
        }
        .onAppear { st.start() }
        .help(String(format: "RAM belegt: %.1f GB · SSD frei: %.0f GB", st.memoryUsedGB, st.diskFreeGB))
    }

    private func gauge(_ label: String, _ v: Double, _ c: Color) -> some View {
        VStack(spacing: 4 * s) {
            ZStack {
                Ring(value: v, color: c, lineWidth: compact ? 3 : 4.5 * s)
                Text("\(Int((v * 100).rounded()))")
                    .font(.system(size: compact ? 10 : 11 * s, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            }
            .frame(width: compact ? 30 : 38 * s, height: compact ? 30 : 38 * s)
            if !compact { SmallLabel(text: label) }
        }
        .frame(maxWidth: .infinity)
        .help(label)
    }
}

struct BatteryWidget: View {
    @ObservedObject var st = SystemStats.shared
    @Environment(\.dockScale) private var s

    var body: some View {
        Tile(units: 1) {
            VStack(spacing: 3 * s) {
                if let b = st.battery {
                    ZStack {
                        Ring(value: b, color: b < 0.2 ? .red : (st.charging ? .green : .accentColor), lineWidth: 5 * s)
                        Image(systemName: st.charging ? "bolt.fill" : (st.onAC ? "powerplug.fill" : "battery.75percent"))
                            .font(.system(size: 13 * s, weight: .semibold))
                    }
                    .frame(width: 40 * s, height: 40 * s)
                    Text("\(Int((b * 100).rounded()))%")
                        .font(.system(size: 11 * s, weight: .bold, design: .rounded))
                        .monospacedDigit()
                } else {
                    Image(systemName: "powerplug.fill").font(.system(size: 22 * s))
                    SmallLabel(text: "Netzteil")
                }
            }
        }
        .onAppear { st.start() }
    }
}

struct ProgressWidget: View {
    @Environment(\.dockScale) private var s

    var body: some View {
        Tile(units: 1.8) {
            TimelineView(.periodic(from: .now, by: 60)) { ctx in
                VStack(alignment: .leading, spacing: 5 * s) {
                    row("Tag", fraction(.day, ctx.date), .orange)
                    row("Monat", fraction(.month, ctx.date), .pink)
                    row("Jahr", fraction(.year, ctx.date), .purple)
                }
            }
        }
    }

    private func row(_ label: String, _ v: Double, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 2 * s) {
            HStack {
                Text(label).font(.system(size: 9.5 * s, weight: .semibold)).foregroundStyle(.secondary)
                Spacer()
                Text("\(Int(v * 100))%").font(.system(size: 9.5 * s, weight: .bold)).monospacedDigit()
            }
            Bar(value: v, color: c).frame(height: 4 * s)
        }
    }

    private func fraction(_ unit: Calendar.Component, _ date: Date) -> Double {
        guard let iv = Calendar.current.dateInterval(of: unit, for: date) else { return 0 }
        return date.timeIntervalSince(iv.start) / iv.duration
    }
}
