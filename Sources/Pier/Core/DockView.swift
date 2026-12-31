import SwiftUI
import AppKit

private struct DockScaleKey: EnvironmentKey { static let defaultValue: CGFloat = 1 }
private struct DockStyleKey: EnvironmentKey { static let defaultValue: DockStyle = .glass }

extension EnvironmentValues {
    var dockScale: CGFloat {
        get { self[DockScaleKey.self] }
        set { self[DockScaleKey.self] = newValue }
    }
    var dockStyle: DockStyle {
        get { self[DockStyleKey.self] }
        set { self[DockStyleKey.self] = newValue }
    }
}

let baseTile: CGFloat = 84

struct DockView: View {
    @ObservedObject var store = Store.shared

    var body: some View {
        let a = store.active.appearance
        let s = a.tileSize / baseTile
        HStack(spacing: a.spacing * s) {
            if a.position == .floating { DragGrip() }
            ForEach(store.enabledWidgets) { w in
                WidgetHost(kind: w.kind)
            }
            if store.enabledWidgets.isEmpty {
                Tile(units: 2.4) {
                    Button("Widgets hinzufügen…") { SettingsWindow.shared.show() }
                        .buttonStyle(.plain)
                        .font(.system(size: 13 * s, weight: .medium))
                }
            }
        }
        .padding(a.spacing * s + 2)
        .background(DockBackground(appearance: a))
        .clipShape(RoundedRectangle(cornerRadius: a.cornerRadius * s, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: a.cornerRadius * s, style: .continuous)
                .strokeBorder(Color.white.opacity(a.style == .light ? 0.6 : 0.14), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.32), radius: 12, y: 5)
        .contextMenu { DockContextMenu() }
        .padding(dockShadowPad)
        .fixedSize()
        .environment(\.dockScale, s)
        .environment(\.dockStyle, a.style)
        .environment(\.colorScheme, a.style == .light ? .light : .dark)
        .tint(a.accent)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: store.enabledWidgets.map(\.kind))
    }
}

struct DockContextMenu: View {
    @ObservedObject var store = Store.shared
    var body: some View {
        Menu("Profil") {
            ForEach(store.profiles) { p in
                Button { store.activate(p.id) } label: {
                    if p.id == store.activeID { Label(p.name, systemImage: "checkmark") } else { Text(p.name) }
                }
            }
        }
        Button("Einstellungen…") { SettingsWindow.shared.show() }
        Button("Ausblenden") { store.visible = false }
    }
}

struct DockBackground: View {
    let appearance: Appearance
    var body: some View {
        switch appearance.style {
        case .glass:
            VisualEffect(material: .hudWindow)
        case .dark:
            Color(white: 0.09).opacity(0.94)
        case .light:
            ZStack { VisualEffect(material: .popover); Color.white.opacity(0.55) }
        case .tinted:
            ZStack {
                VisualEffect(material: .hudWindow)
                LinearGradient(colors: [appearance.accent.opacity(0.55), appearance.accent.opacity(0.18)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
    }
}

struct VisualEffect: NSViewRepresentable {
    var material: NSVisualEffectView.Material
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) { v.material = material }
}

struct DragGrip: View {
    @Environment(\.dockScale) private var s
    @State private var start: (mouse: NSPoint, origin: NSPoint)?

    var body: some View {
        Capsule()
            .fill(Color.secondary.opacity(0.6))
            .frame(width: 4, height: 30 * s)
            .frame(width: 12, height: baseTile * s)
            .contentShape(Rectangle())
            .onHover { inside in inside ? NSCursor.openHand.push() : NSCursor.pop() }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard let win = DockController.shared.panel else { return }
                        let m = NSEvent.mouseLocation
                        if start == nil {
                            start = (m, win.frame.origin)
                            DockController.shared.isDragging = true
                        }
                        guard let st = start else { return }
                        win.setFrameOrigin(NSPoint(x: st.origin.x + m.x - st.mouse.x,
                                                   y: st.origin.y + m.y - st.mouse.y))
                    }
                    .onEnded { _ in
                        start = nil
                        DockController.shared.isDragging = false
                        if let win = DockController.shared.panel {
                            Store.shared.setFloatingOrigin(win.frame.origin)
                        }
                    }
            )
    }
}

// MARK: - Shared building blocks

struct Tile<Content: View>: View {
    var units: CGFloat = 1
    var inset: CGFloat = 10
    @ViewBuilder var content: () -> Content
    @Environment(\.dockScale) private var s
    @Environment(\.dockStyle) private var style
    @State private var hover = false

    var body: some View {
        content()
            .padding(inset * s)
            .frame(width: baseTile * s * units, height: baseTile * s)
            .background(
                RoundedRectangle(cornerRadius: 18 * s, style: .continuous)
                    .fill(Color.primary.opacity(hover ? 0.12 : (style == .light ? 0.06 : 0.08)))
            )
            .scaleEffect(hover ? 1.025 : 1)
            .animation(.easeOut(duration: 0.15), value: hover)
            .onHover { hover = $0 }
    }
}

struct Ring: View {
    var value: Double
    var color: Color = .accentColor
    var lineWidth: CGFloat = 5
    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.12), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, value)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.4), value: value)
        }
    }
}

struct Bar: View {
    var value: Double
    var color: Color = .accentColor
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.12))
                Capsule().fill(color).frame(width: max(4, g.size.width * min(1, max(0, value))))
            }
        }
    }
}

struct SmallLabel: View {
    let text: String
    @Environment(\.dockScale) private var s
    var body: some View {
        Text(text)
            .font(.system(size: 9.5 * s, weight: .semibold))
            .foregroundStyle(.secondary)
            .textCase(.uppercase)
            .lineLimit(1)
    }
}

struct WidgetHost: View {
    let kind: WidgetKind
    var body: some View {
        switch kind {
        case .clock: ClockWidget()
        case .weather: WeatherWidget()
        case .apps: AppsWidget()
        case .nowPlaying: NowPlayingWidget()
        case .calendar: CalendarWidget()
        case .reminders: RemindersWidget()
        case .systemStats: SystemStatsWidget()
        case .battery: BatteryWidget()
        case .pomodoro: PomodoroWidget()
        case .water: WaterWidget()
        case .progress: ProgressWidget()
        case .notes: NotesWidget()
        case .search: SearchWidget()
        case .clipboard: ClipboardWidget()
        case .toggles: TogglesWidget()
        case .shelf: ShelfWidget()
        case .colorPicker: ColorPickerWidget()
        case .screenshot: ScreenshotWidget()
        }
    }
}

enum Shell {
    /// Runs a command without blocking the UI.
    static func run(_ path: String, _ args: [String]) {
        DispatchQueue.global(qos: .userInitiated).async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: path)
            p.arguments = args
            try? p.run()
            p.waitUntilExit()
        }
    }

    static func output(_ path: String, _ args: [String]) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = Pipe()
        do { try p.run() } catch { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    static let scriptQueue = DispatchQueue(label: "pier.applescript")

    /// AppleScript on a serial background queue.
    static func appleScript(_ source: String) async -> NSAppleEventDescriptor? {
        await withCheckedContinuation { cont in
            scriptQueue.async {
                var err: NSDictionary?
                let result = NSAppleScript(source: source)?.executeAndReturnError(&err)
                cont.resume(returning: err == nil ? result : nil)
            }
        }
    }
}
