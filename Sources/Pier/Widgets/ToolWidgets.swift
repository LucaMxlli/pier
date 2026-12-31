import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct PomodoroWidget: View {
    @ObservedObject var p = PomodoroModel.shared
    @Environment(\.dockScale) private var s
    @Environment(\.dockCompact) private var compact

    var body: some View {
        Group {
            if compact {
                Tile(units: 1.75) {
                    HStack(spacing: 6) {
                        ZStack {
                            Ring(value: p.progress, color: p.onBreak ? .green : .accentColor, lineWidth: 3)
                            Image(systemName: p.running ? "pause.fill" : "play.fill")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .frame(width: 30, height: 30)
                        .contentShape(Circle())
                        .clickable()
                        .onTapGesture { p.toggle() }
                        VStack(alignment: .leading, spacing: 0) {
                            Text(String(format: "%02d:%02d", p.remaining / 60, p.remaining % 60))
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .lineLimit(1)
                                .fixedSize()
                            Text(p.onBreak ? "Pause" : "Fokus")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                }
            } else {
                full
            }
        }
        .contextMenu {
            Button(p.running ? "Pausieren" : "Starten") { p.toggle() }
            Button(p.onBreak ? "Pause überspringen" : "Zur Pause springen") { p.skip() }
            Button("Zurücksetzen") { p.reset() }
            WidgetMenu(kind: .pomodoro)
        }
    }

    private var full: some View {
        Tile(units: 1.7) {
            HStack(spacing: 8 * s) {
                ZStack {
                    Ring(value: p.progress, color: p.onBreak ? .green : .accentColor, lineWidth: 5 * s)
                    Image(systemName: p.running ? "pause.fill" : "play.fill")
                        .font(.system(size: 14 * s, weight: .bold))
                }
                .frame(width: 46 * s, height: 46 * s)
                .contentShape(Circle())
                .onTapGesture { p.toggle() }
                VStack(alignment: .leading, spacing: 2 * s) {
                    SmallLabel(text: p.onBreak ? "Pause" : "Fokus")
                    Text(String(format: "%02d:%02d", p.remaining / 60, p.remaining % 60))
                        .font(.system(size: 17 * s, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text("\(p.completed) erledigt")
                        .font(.system(size: 9 * s))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

struct WaterWidget: View {
    @ObservedObject var w = WaterModel.shared
    @ObservedObject var store = Store.shared
    @Environment(\.dockScale) private var s

    var body: some View {
        let goal = max(1, store.waterGoal)
        Tile(units: 1.2) {
            VStack(spacing: 3 * s) {
                ZStack {
                    Ring(value: Double(w.count) / Double(goal), color: .cyan, lineWidth: 5 * s)
                    Image(systemName: w.count >= goal ? "drop.fill" : "drop")
                        .font(.system(size: 15 * s, weight: .semibold))
                        .foregroundStyle(.cyan)
                }
                .frame(width: 42 * s, height: 42 * s)
                Text("\(w.count)/\(goal)")
                    .font(.system(size: 11 * s, weight: .bold, design: .rounded))
                    .monospacedDigit()
            }
        }
        .clickable()
        .onTapGesture { withAnimation { w.add() } }
        .help("Klick = ein Glas getrunken")
        .contextMenu {
            Button("Ein Glas weniger") { w.add(-1) }
            Button("Zurücksetzen") { w.count = 0 }
            WidgetMenu(kind: .water)
        }
        .onAppear { w.rollover() }
    }
}

struct NotesWidget: View {
    @ObservedObject var store = Store.shared
    @Environment(\.dockScale) private var s

    var body: some View {
        Tile(units: 2.3, inset: 8) {
            ZStack(alignment: .topLeading) {
                if store.note.isEmpty {
                    Text("Notiz…")
                        .font(.system(size: 11.5 * s))
                        .foregroundStyle(.secondary)
                        .padding(.leading, 5)
                }
                TextEditor(text: $store.note)
                    .font(.system(size: 11.5 * s))
                    .scrollContentBackground(.hidden)
                    .scrollIndicators(.never)
            }
        }
    }
}

struct SearchWidget: View {
    @Environment(\.dockScale) private var s
    @State private var query = ""
    @FocusState private var focused: Bool

    private static let apps: [URL] = {
        let dirs = ["/Applications", "/System/Applications", "/System/Applications/Utilities",
                    NSHomeDirectory() + "/Applications"]
        return dirs.flatMap { d in
            ((try? FileManager.default.contentsOfDirectory(atPath: d)) ?? [])
                .filter { $0.hasSuffix(".app") }
                .map { URL(fileURLWithPath: d).appendingPathComponent($0) }
        }
    }()

    private var match: URL? {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return nil }
        let named = Self.apps.map { ($0, $0.deletingPathExtension().lastPathComponent.lowercased()) }
        return named.first { $0.1.hasPrefix(q) }?.0 ?? named.first { $0.1.contains(q) }?.0
    }

    var body: some View {
        Tile(units: 2.5) {
            VStack(alignment: .leading, spacing: 6 * s) {
                HStack(spacing: 6 * s) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 13 * s, weight: .semibold))
                        .foregroundStyle(.secondary)
                    TextField("App oder Web durchsuchen", text: $query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13 * s))
                        .focused($focused)
                        .onSubmit(submit)
                }
                .padding(.horizontal, 8 * s)
                .padding(.vertical, 6 * s)
                .background(RoundedRectangle(cornerRadius: 9 * s).fill(Color.primary.opacity(0.08)))

                HStack(spacing: 5 * s) {
                    if let m = match {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: m.path))
                            .resizable().frame(width: 16 * s, height: 16 * s)
                        Text(m.deletingPathExtension().lastPathComponent)
                            .font(.system(size: 10.5 * s, weight: .medium))
                            .lineLimit(1)
                        Spacer()
                        Text("↩︎ öffnen").font(.system(size: 9 * s)).foregroundStyle(.secondary)
                    } else if !query.isEmpty {
                        Image(systemName: "globe").font(.system(size: 11 * s))
                        Text("Im Web suchen").font(.system(size: 10.5 * s, weight: .medium))
                        Spacer()
                    } else {
                        Text("Tippen, dann Enter").font(.system(size: 10 * s)).foregroundStyle(.secondary)
                    }
                }
                .frame(height: 16 * s)
            }
        }
        .onTapGesture {
            DockController.shared.panel?.makeKey()
            focused = true
        }
    }

    private func submit() {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        if let m = match {
            NSWorkspace.shared.open(m)
        } else if q.contains("."), !q.contains(" "), let url = URL(string: q.hasPrefix("http") ? q : "https://\(q)") {
            NSWorkspace.shared.open(url)
        } else {
            var c = URLComponents(string: "https://duckduckgo.com/")!
            c.queryItems = [.init(name: "q", value: q)]
            if let url = c.url { NSWorkspace.shared.open(url) }
        }
        query = ""
    }
}

struct ClipboardWidget: View {
    @ObservedObject var cb = ClipboardService.shared
    @Environment(\.dockScale) private var s
    @State private var show = false
    @State private var copied: String?

    var body: some View {
        Tile(units: 1.9) {
            VStack(alignment: .leading, spacing: 3 * s) {
                HStack {
                    SmallLabel(text: "Zwischenablage")
                    Spacer()
                    Text("\(cb.items.count)").font(.system(size: 9.5 * s, weight: .bold)).foregroundStyle(.tint)
                }
                Text(cb.items.first ?? "Noch nichts kopiert")
                    .font(.system(size: 10.5 * s, weight: .medium))
                    .foregroundStyle(cb.items.isEmpty ? .secondary : .primary)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .clickable()
        .onTapGesture { show.toggle() }
        .onReceive(NotificationCenter.default.publisher(for: .pierDismissPopovers)) { _ in show = false }
        .popover(isPresented: $show, arrowEdge: .top) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Verlauf").font(.headline)
                    Spacer()
                    Button("Leeren") { cb.clear() }.disabled(cb.items.isEmpty)
                }
                .padding(10)
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(cb.items, id: \.self) { item in
                            Button {
                                cb.copy(item)
                                copied = item
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { show = false }
                            } label: {
                                HStack {
                                    Text(item.trimmingCharacters(in: .whitespacesAndNewlines))
                                        .lineLimit(2)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    if copied == item { Image(systemName: "checkmark").foregroundStyle(.green) }
                                }
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 320)
            }
            .frame(width: 320)
        }
    }
}

struct TogglesWidget: View {
    @Environment(\.dockScale) private var s
    @State private var muted = false
    @State private var dark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    @State private var desktopHidden = UserDefaults(suiteName: "com.apple.finder")?.object(forKey: "CreateDesktop") as? Bool == false

    var body: some View {
        Tile(units: 2, inset: 8) {
            Grid(horizontalSpacing: 6 * s, verticalSpacing: 6 * s) {
                GridRow {
                    toggle(dark ? "moon.fill" : "sun.max.fill", "Dunkel", on: dark) {
                        dark.toggle()
                        Task {
                            _ = await Shell.appleScript(
                                "tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode")
                        }
                    }
                    toggle(muted ? "speaker.slash.fill" : "speaker.wave.2.fill", "Ton", on: !muted) {
                        muted.toggle()
                        Task { _ = await Shell.appleScript("set volume output muted \(muted)") }
                    }
                }
                GridRow {
                    toggle(desktopHidden ? "eye.slash.fill" : "menubar.dock.rectangle", "Schreibtisch", on: !desktopHidden) {
                        desktopHidden.toggle()
                        let flag = desktopHidden ? "false" : "true"
                        DispatchQueue.global().async {
                            _ = Shell.output("/usr/bin/defaults", ["write", "com.apple.finder", "CreateDesktop", "-bool", flag])
                            _ = Shell.output("/usr/bin/killall", ["Finder"])
                        }
                    }
                    toggle("display", "Display aus", on: false) {
                        Shell.run("/usr/bin/pmset", ["displaysleepnow"])
                    }
                }
            }
        }
        .task {
            if let out = await Shell.appleScript("output muted of (get volume settings)")?.booleanValue { muted = out }
        }
    }

    private func toggle(_ symbol: String, _ label: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 1 * s) {
                Image(systemName: symbol).font(.system(size: 12 * s, weight: .semibold))
                Text(label).font(.system(size: 8 * s, weight: .medium)).lineLimit(1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 9 * s, style: .continuous)
                    .fill(on ? AnyShapeStyle(.tint.opacity(0.85)) : AnyShapeStyle(Color.primary.opacity(0.08)))
            )
            .foregroundStyle(on ? .white : .primary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
    }
}

struct ShelfWidget: View {
    @ObservedObject var shelf = ShelfModel.shared
    @Environment(\.dockScale) private var s
    @State private var target = false

    var body: some View {
        Tile(units: 2.2, inset: 8) {
            ZStack {
                if shelf.files.isEmpty {
                    VStack(spacing: 4 * s) {
                        Image(systemName: "tray.and.arrow.down")
                            .font(.system(size: 20 * s))
                        Text("Dateien hier ablegen")
                            .font(.system(size: 9.5 * s, weight: .medium))
                    }
                    .foregroundStyle(.secondary)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6 * s) {
                            ForEach(shelf.files, id: \.self) { url in
                                VStack(spacing: 2 * s) {
                                    Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                                        .resizable().frame(width: 38 * s, height: 38 * s)
                                    Text(url.lastPathComponent)
                                        .font(.system(size: 8 * s))
                                        .lineLimit(1)
                                        .frame(width: 46 * s)
                                }
                                .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
                                .onTapGesture(count: 2) { NSWorkspace.shared.open(url) }
                                .contextMenu {
                                    Button("Öffnen") { NSWorkspace.shared.open(url) }
                                    Button("Im Finder zeigen") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                                    Button("Von Ablage entfernen") { shelf.remove(url) }
                                }
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 18 * s, style: .continuous)
                .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: target ? 2 : 0, dash: [5]))
        )
        .onDrop(of: [.fileURL], isTargeted: $target) { providers in
            for p in providers {
                _ = p.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    Task { @MainActor in ShelfModel.shared.add(url) }
                }
            }
            return true
        }
    }
}

struct ColorPickerWidget: View {
    @ObservedObject var colors = ColorModel.shared
    @Environment(\.dockScale) private var s

    var body: some View {
        Tile(units: 1.5) {
            VStack(spacing: 5 * s) {
                Button { colors.pick() } label: {
                    Image(systemName: "eyedropper.halffull")
                        .font(.system(size: 18 * s, weight: .semibold))
                        .frame(width: 36 * s, height: 30 * s)
                        .background(RoundedRectangle(cornerRadius: 9 * s).fill(.tint.opacity(0.85)))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .help("Farbe vom Bildschirm aufnehmen, Hex wird kopiert")
                HStack(spacing: 3 * s) {
                    ForEach(colors.recent.prefix(4), id: \.self) { hex in
                        Circle()
                            .fill(Color(hex: hex) ?? .gray)
                            .overlay(Circle().strokeBorder(.white.opacity(0.4), lineWidth: 0.5))
                            .frame(width: 12 * s, height: 12 * s)
                            .onTapGesture { ClipboardService.shared.copy(hex) }
                            .help("\(hex) kopieren")
                    }
                    if colors.recent.isEmpty {
                        Text("Pipette").font(.system(size: 9 * s, weight: .medium)).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

struct ScreenshotWidget: View {
    @Environment(\.dockScale) private var s

    var body: some View {
        Tile(units: 1.5, inset: 8) {
            VStack(spacing: 5 * s) {
                button("doc.on.clipboard", "Kopieren") {
                    Shell.run("/usr/sbin/screencapture", ["-i", "-c"])
                }
                button("square.and.arrow.down", "Sichern") {
                    let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd 'um' HH.mm.ss"
                    let path = NSHomeDirectory() + "/Desktop/Bildschirmfoto \(f.string(from: Date())).png"
                    Shell.run("/usr/sbin/screencapture", ["-i", path])
                }
            }
        }
    }

    private func button(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4 * s) {
                Image(systemName: symbol).font(.system(size: 10 * s, weight: .semibold))
                Text(label).font(.system(size: 10 * s, weight: .medium))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 8 * s).fill(Color.primary.opacity(0.08)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
