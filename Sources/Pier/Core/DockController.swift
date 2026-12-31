import AppKit
import SwiftUI
import Combine

final class DockPanel: NSPanel {
    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 400, height: 120),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        acceptsMouseMovedEvents = true
        isMovable = false
    }

    // Lets text fields (Notiz, Suche) receive typing without activating the app.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

extension Notification.Name {
    /// Posted on a click outside Pier: popovers listen and close.
    static let pierDismissPopovers = Notification.Name("pierDismissPopovers")
}

/// On macOS 26+ the glass styles use the system's NSGlassEffectView as the window content.
func usesSystemGlass(_ a: Appearance) -> Bool {
    if #available(macOS 26.0, *) { return a.style.isGlass }
    return false
}

/// Transparent margin around the dock so a SwiftUI-drawn shadow is not clipped (not needed for system glass).
func dockPad(_ a: Appearance) -> CGFloat { usesSystemGlass(a) ? 0 : 18 }

/// Lets clicks fall through the transparent strip above the dock (room for hovered icons to grow).
final class DockHostingView: NSHostingView<DockView> {
    var passthroughTop: CGFloat = 0

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        let fromTop = isFlipped ? local.y : bounds.height - local.y
        if fromTop < passthroughTop { return nil }
        return super.hitTest(point)
    }
}

@MainActor
final class DockController {
    static let shared = DockController()
    private(set) var panel: DockPanel?
    private var hosting: DockHostingView?
    private var glass: NSView?
    private let root = NSView()
    private var bag = Set<AnyCancellable>()
    var isDragging = false

    func start() {
        let panel = DockPanel()
        let hosting = DockHostingView(rootView: DockView())
        hosting.sizingOptions = [.intrinsicContentSize]
        root.addSubview(hosting)
        panel.contentView = root
        self.panel = panel
        self.hosting = hosting

        Store.shared.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.relayout() }
            .store(in: &bag)
        // Widgets that appear/disappear on their own (music) change the dock width.
        NowPlayingService.shared.$player.map { $0 != nil }
            .merge(with: T3AgentsService.shared.$hasContent)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                DispatchQueue.main.async { self?.relayout() }
            }
            .store(in: &bag)
        // Pier never becomes the active app, so transient popovers don't see clicks elsewhere.
        // A global monitor only fires for clicks in other apps, which is exactly "outside".
        NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { _ in
            NotificationCenter.default.post(name: .pierDismissPopovers, object: nil)
        }
        NotificationCenter.default.publisher(for: NSMenu.didBeginTrackingNotification)
            .sink { [weak self] _ in self?.menuOpen = true }
            .store(in: &bag)
        NotificationCenter.default.publisher(for: NSMenu.didEndTrackingNotification)
            .sink { [weak self] _ in self?.menuOpen = false; self?.leftAt = nil }
            .store(in: &bag)
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in self?.relayout() }
            .store(in: &bag)

        relayout()
        panel.orderFrontRegardless()
        // Content (weather, apps) loads async and can change the size.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.relayout() }

        // Debug: --snapshot-stack /path.png renders the Downloads popover content and quits.
        if let i = CommandLine.arguments.firstIndex(of: "--snapshot-stack"), i + 1 < CommandLine.arguments.count {
            let out = CommandLine.arguments[i + 1]
            let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
            let v = NSHostingView(rootView: StackGrid(folder: downloads, close: {}).background(Color(white: 0.15)).environment(\.colorScheme, .dark))
            v.frame = NSRect(origin: .zero, size: v.fittingSize)
            let w = NSWindow(contentRect: v.frame, styleMask: .borderless, backing: .buffered, defer: false)
            w.contentView = v
            w.orderBack(nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                v.frame = NSRect(origin: .zero, size: v.fittingSize)
                if let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
                    v.cacheDisplay(in: v.bounds, to: rep)
                    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: out))
                }
                FileHandle.standardError.write("stack \(v.bounds.size)\n".data(using: .utf8)!)
                exit(0)
            }
        }

        // Debug: --snapshot /path.png renders the dock into a PNG and quits.
        if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), i + 1 < CommandLine.arguments.count {
            let out = CommandLine.arguments[i + 1]
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
                self?.relayout()
                guard let v = self?.hosting, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else {
                    FileHandle.standardError.write("snapshot failed\n".data(using: .utf8)!)
                    return
                }
                v.cacheDisplay(in: v.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: out))
                FileHandle.standardError.write("snapshot \(v.bounds.size)\n".data(using: .utf8)!)
                exit(0)
            }
        }
    }

    // MARK: Layout & auto-hide

    private var revealed = false
    private var menuOpen = false
    private var leftAt: Date?
    private var hideTask: Task<Void, Never>?
    private var shownFrame: NSRect = .zero
    private var hiddenFrame: NSRect = .zero

    private var autoHideActive: Bool {
        let a = Store.shared.active.appearance
        return a.autoHide && a.position != .floating
    }

    func relayout() {
        guard let panel, let hosting, !isDragging else { return }
        let store = Store.shared
        if !store.visible {
            panel.orderOut(nil)
            return
        }
        hosting.layoutSubtreeIfNeeded()
        let size = hosting.fittingSize
        let a = store.active.appearance
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return }
        let screen = screens[min(max(a.screenIndex, 0), screens.count - 1)]
        // With auto-hide Pier sits on the screen edge itself, like the macOS Dock.
        let area = autoHideActive ? screen.frame : screen.visibleFrame
        let vf = a.position == .top ? screen.visibleFrame : area
        installContainer(for: a, height: size.height)
        let pad = dockPad(a)

        func x() -> CGFloat {
            switch a.alignment {
            case .leading: return vf.minX + 12 - pad
            case .center: return vf.midX - size.width / 2
            case .trailing: return vf.maxX - 12 - size.width + pad
            }
        }

        var origin: CGPoint
        switch a.position {
        case .bottom:
            origin = CGPoint(x: x(), y: vf.minY + a.offset - pad)
        case .top:
            origin = CGPoint(x: x(), y: vf.maxY - a.offset - size.height + pad)
        case .floating:
            if let fx = a.floatingX, let fy = a.floatingY {
                origin = CGPoint(x: fx, y: fy)
            } else {
                origin = CGPoint(x: x(), y: vf.minY + 60)
            }
            let f = screen.frame
            origin.x = min(max(origin.x, f.minX - pad), f.maxX - size.width + pad)
            origin.y = min(max(origin.y, f.minY - pad), f.maxY - size.height + pad)
        }
        shownFrame = NSRect(origin: origin, size: size)
        hiddenFrame = shownFrame
        if a.position == .top {
            hiddenFrame.origin.y = screen.frame.maxY + 2
        } else {
            hiddenFrame.origin.y = screen.frame.minY - size.height - 2
        }

        if autoHideActive {
            startMouseWatch()
            panel.setFrame(revealed ? shownFrame : hiddenFrame, display: true)
        } else {
            revealed = true
            panel.setFrame(shownFrame, display: true)
        }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    /// Glass (macOS 26+) sits behind the SwiftUI content and covers only the dock itself,
    /// not the transparent room above it that hovered icons grow into.
    private func installContainer(for a: Appearance, height: CGFloat) {
        guard let hosting else { return }
        let size = hosting.fittingSize
        let margin = dockTopMargin(a)
        hosting.passthroughTop = margin
        hosting.frame = NSRect(origin: .zero, size: size)
        if #available(macOS 26.0, *), usesSystemGlass(a) {
            let g = (glass as? NSGlassEffectView) ?? NSGlassEffectView()
            glass = g
            g.style = a.style == .clearGlass ? .clear : .regular
            let dockHeight = height - margin
            g.cornerRadius = min(a.cornerRadius * a.tileSize / baseTile, dockHeight / 2)
            g.frame = NSRect(x: 0, y: 0, width: size.width, height: dockHeight)
            if g.superview !== root { root.addSubview(g, positioned: .below, relativeTo: hosting) }
        } else {
            glass?.removeFromSuperview()
        }
    }

    private func startMouseWatch() {
        guard hideTask == nil else { return }
        hideTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.checkMouse()
                try? await Task.sleep(for: .milliseconds(40))
            }
        }
    }

    private func checkMouse() {
        guard autoHideActive, Store.shared.visible, !isDragging, let panel else {
            if !revealed && !autoHideActive { revealed = true }
            return
        }
        let m = NSEvent.mouseLocation
        let a = Store.shared.active.appearance
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return }
        let screen = screens[min(max(a.screenIndex, 0), screens.count - 1)]
        let f = screen.frame
        var dock = shownFrame.insetBy(dx: dockPad(a), dy: dockPad(a))
        dock.size.height -= dockTopMargin(a)

        if !revealed {
            let atEdge = a.position == .top ? m.y >= f.maxY - 2 : m.y <= f.minY + 2
            let inRange = m.x >= dock.minX - 20 && m.x <= dock.maxX + 20
            if atEdge && inRange { setRevealed(true) }
            return
        }

        // Keep it open while the pointer is over it, a popover/menu is open, or someone types into it.
        // The strip between dock and screen edge counts as "on the dock", otherwise the
        // edge trigger and the hide check fight each other.
        var hot = dock.insetBy(dx: -2, dy: -2)
        let edgeX = dock.minX - 20, edgeW = dock.width + 40
        if a.position == .top {
            hot = hot.union(NSRect(x: edgeX, y: hot.maxY, width: edgeW, height: f.maxY - hot.maxY + 2))
        } else {
            hot = hot.union(NSRect(x: edgeX, y: f.minY - 2, width: edgeW, height: hot.minY - f.minY + 2))
        }
        let popoverOpen = NSApp.windows.contains { $0.isVisible && $0 !== panel && $0.className.contains("Popover") }
        let typing = panel.isKeyWindow && panel.firstResponder is NSTextView
        if hot.contains(m) || popoverOpen || typing || menuOpen {
            leftAt = nil
            return
        }
        if leftAt == nil { leftAt = Date() }
        if let t = leftAt, Date().timeIntervalSince(t) > 0.08 {
            leftAt = nil
            setRevealed(false)
        }
    }

    private func setRevealed(_ show: Bool) {
        guard let panel, show != revealed else { return }
        revealed = show
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = show ? 0.2 : 0.16
            ctx.timingFunction = CAMediaTimingFunction(name: show ? .easeOut : .easeIn)
            panel.animator().setFrame(show ? shownFrame : hiddenFrame, display: true)
        }
    }
}
