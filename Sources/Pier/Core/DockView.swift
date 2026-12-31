import SwiftUI
import AppKit

private struct DockScaleKey: EnvironmentKey { static let defaultValue: CGFloat = 1 }
private struct DockStyleKey: EnvironmentKey { static let defaultValue: DockStyle = .glass }
private struct DockCompactKey: EnvironmentKey { static let defaultValue: Bool = false }

extension EnvironmentValues {
    var dockScale: CGFloat {
        get { self[DockScaleKey.self] }
        set { self[DockScaleKey.self] = newValue }
    }
    var dockStyle: DockStyle {
        get { self[DockStyleKey.self] }
        set { self[DockStyleKey.self] = newValue }
    }
    /// True at Dock-like sizes: widgets drop secondary details and use fixed, readable fonts.
    var dockCompact: Bool {
        get { self[DockCompactKey.self] }
        set { self[DockCompactKey.self] = newValue }
    }
}

let baseTile: CGFloat = 84

/// How much an app icon grows while hovered.
let dockHoverScale: CGFloat = 1.18

/// Invisible room above the dock so hovered icons can grow out of it without being clipped.
func dockTopMargin(_ a: Appearance) -> CGFloat {
    guard a.position == .bottom else { return 0 }
    return (a.tileSize * 0.8 * (dockHoverScale - 1)).rounded(.up) + 2
}

struct DockView: View {
    @ObservedObject var store = Store.shared

    var body: some View {
        let a = store.active.appearance
        let s = a.tileSize / baseTile
        let compact = a.tileSize < 72
        let pad: CGFloat = compact ? 6 : a.spacing * s + 2
        let height = a.tileSize + pad * 2
        let radius = min(a.cornerRadius * s, height / 2)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)

        let content = HStack(spacing: compact ? 6 : a.spacing * s) {
            if a.position == .floating { DragGrip() }
            ForEach(store.enabledWidgets) { w in
                WidgetHost(kind: w.kind)
            }
            if store.enabledWidgets.isEmpty {
                Tile(units: 2.4) {
                    Button("Widgets hinzufügen…") { SettingsWindow.shared.show() }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .medium))
                }
            }
        }
        .padding(pad)

        Group {
            if usesSystemGlass(a) {
                // The window itself is an NSGlassEffectView (see DockController); no own background.
                content
            } else {
                content
                    .background(DockBackground(appearance: a))
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(Color.white.opacity(a.style == .light ? 0.6 : 0.14), lineWidth: 1))
                    .shadow(color: .black.opacity(0.3), radius: 10, y: 4)
            }
        }
        .contextMenu { DockContextMenu() }
        .padding(.top, dockTopMargin(a))
        .padding(dockPad(a))
        .fixedSize()
        .environment(\.dockScale, s)
        .environment(\.dockCompact, compact)
        .environment(\.dockStyle, a.style)
        .modifier(SchemeOverride(style: a.style))
        .tint(a.accent)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: store.enabledWidgets.map(\.kind))
    }
}

/// Glass follows the system appearance; the other styles pin a scheme so text stays readable.
private struct SchemeOverride: ViewModifier {
    let style: DockStyle
    func body(content: Content) -> some View {
        switch style {
        case .glass, .clearGlass: content
        case .light: content.environment(\.colorScheme, .light)
        case .dark, .tinted: content.environment(\.colorScheme, .dark)
        }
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
        Divider()
        Button("Pier beenden") { NSApp.terminate(nil) }
    }
}

struct DockBackground: View {
    let appearance: Appearance
    var body: some View {
        switch appearance.style {
        case .glass, .clearGlass:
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

@available(macOS 26.0, *)
struct SystemGlass: NSViewRepresentable {
    var clear: Bool
    var radius: CGFloat
    func makeNSView(context: Context) -> NSGlassEffectView {
        let v = NSGlassEffectView()
        update(v)
        return v
    }
    func updateNSView(_ v: NSGlassEffectView, context: Context) { update(v) }
    private func update(_ v: NSGlassEffectView) {
        v.style = clear ? .clear : .regular
        v.cornerRadius = radius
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
            .frame(width: 10, height: baseTile * s)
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
    @Environment(\.dockCompact) private var compact
    @Environment(\.dockStyle) private var style
    @State private var hover = false

    var body: some View {
        let h = baseTile * s
        let rest = style.isGlass ? 0.0 : 0.05
        content()
            .padding(.horizontal, compact ? 8 : inset * s)
            .padding(.vertical, compact ? 5 : inset * s)
            .frame(width: h * units, height: h)
            .background(
                RoundedRectangle(cornerRadius: compact ? h * 0.3 : 18 * s, style: .continuous)
                    .fill(Color.primary.opacity(hover ? 0.08 : rest))
            )
            .clipped()
            .animation(.easeOut(duration: 0.15), value: hover)
            .onHover { hover = $0 }
    }
}

/// Hand cursor for a background app. The frontmost app (often Electron) resets the cursor on every
/// mouse move, so while the pointer is over something clickable Pier re-applies it after each move.
@MainActor
enum HandCursor {
    private static var count = 0
    private static var monitors: [Any] = []

    static func hover(_ inside: Bool) {
        count = max(0, count + (inside ? 1 : -1))
        install()
        apply()
    }

    private static func apply() {
        // Deferred so it lands after enter/exit pairs and after the other app's own cursor update.
        DispatchQueue.main.async { (count > 0 ? NSCursor.pointingHand : NSCursor.arrow).set() }
    }

    private static func install() {
        guard monitors.isEmpty else { return }
        let types: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseUp]
        if let g = NSEvent.addGlobalMonitorForEvents(matching: types, handler: { _ in
            MainActor.assumeIsolated { if count > 0 { apply() } }
        }) { monitors.append(g) }
        if let l = NSEvent.addLocalMonitorForEvents(matching: types, handler: { e in
            MainActor.assumeIsolated { if count > 0 { apply() } }
            return e
        }) { monitors.append(l) }
    }
}

private struct Clickable: ViewModifier {
    @State private var inside = false
    func body(content: Content) -> some View {
        content
            .onHover { now in
                guard now != inside else { return }
                inside = now
                HandCursor.hover(now)
            }
            .onDisappear { if inside { inside = false; HandCursor.hover(false) } }
    }
}

extension View {
    /// Pointing-hand cursor while hovering.
    func clickable() -> some View { modifier(Clickable()) }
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
    @Environment(\.dockCompact) private var compact
    var body: some View {
        Text(text)
            .font(.system(size: compact ? 8.5 : 9.5 * s, weight: .semibold))
            .foregroundStyle(.secondary)
            .textCase(.uppercase)
            .lineLimit(1)
    }
}

/// Right-click items every widget shares: hide it, add others, settings.
struct WidgetMenu: View {
    let kind: WidgetKind
    @ObservedObject var store = Store.shared
    var body: some View {
        Divider()
        Button("„\(kind.title)“ ausblenden") {
            withAnimation { store.setWidget(kind, enabled: false) }
        }
        let hidden = store.active.widgets.filter { !$0.enabled }
        if !hidden.isEmpty {
            Menu("Widget hinzufügen") {
                ForEach(hidden) { w in
                    Button(w.kind.title) { withAnimation { store.setWidget(w.kind, enabled: true) } }
                }
            }
        }
        Button("Einstellungen…") { SettingsWindow.shared.show() }
        Button("Pier beenden") { NSApp.terminate(nil) }
    }
}

struct WidgetHost: View {
    let kind: WidgetKind
    var body: some View {
        content.contextMenu { WidgetMenu(kind: kind) }
    }

    @ViewBuilder private var content: some View {
        switch kind {
        case .clock: ClockWidget()
        case .weather: WeatherWidget()
        case .apps: AppsWidget()
        case .nowPlaying: NowPlayingWidget()
        case .calendar: CalendarWidget()
        case .reminders: RemindersWidget()
        case .systemStats: SystemStatsWidget()
        case .t3Agents: T3AgentsWidget()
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
