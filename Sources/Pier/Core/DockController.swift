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
        isMovable = false
    }

    // Lets text fields (Notiz, Suche) receive typing without activating the app.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Transparent margin around the dock so the SwiftUI shadow is not clipped.
let dockShadowPad: CGFloat = 18

@MainActor
final class DockController {
    static let shared = DockController()
    private(set) var panel: DockPanel?
    private var hosting: NSHostingView<DockView>?
    private var bag = Set<AnyCancellable>()
    var isDragging = false

    func start() {
        let panel = DockPanel()
        let hosting = NSHostingView(rootView: DockView())
        hosting.sizingOptions = [.intrinsicContentSize]
        panel.contentView = hosting
        self.panel = panel
        self.hosting = hosting

        Store.shared.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.relayout() }
            .store(in: &bag)
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in self?.relayout() }
            .store(in: &bag)

        relayout()
        panel.orderFrontRegardless()
        // Content (weather, apps) loads async and can change the size.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.relayout() }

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
        let vf = screen.visibleFrame
        let pad = dockShadowPad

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
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        if !panel.isVisible { panel.orderFrontRegardless() }
    }
}
