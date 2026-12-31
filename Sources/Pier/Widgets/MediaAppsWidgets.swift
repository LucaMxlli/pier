import SwiftUI
import UniformTypeIdentifiers
import QuickLookThumbnailing

struct AppsWidget: View {
    @ObservedObject var store = Store.shared
    @ObservedObject var running = RunningApps.shared
    @ObservedObject var np = NowPlayingService.shared

    /// The player shown in the music widget doesn't need a second icon among the running apps.
    private var musicPlayerPath: String? {
        guard let player = np.player,
              store.enabledWidgets.contains(where: { $0.kind == .nowPlaying }) else { return nil }
        let id = player == "Spotify" ? "com.spotify.client" : "com.apple.Music"
        return NSRunningApplication.runningApplications(withBundleIdentifier: id).first?.bundleURL?.path
    }
    @Environment(\.dockScale) private var s
    @State private var dropTarget = false

    var body: some View {
        let pinned = store.active.pinned
        let apps = pinned.filter { $0.hasSuffix(".app") }
        let others = pinned.filter { !$0.hasSuffix(".app") }
        let extra = store.showRunning
            ? running.regular.map(\.path).filter { !pinned.contains($0) && $0 != musicPlayerPath }
            : []
        let h = baseTile * s
        let icon = (h * 0.8).rounded()
        HStack(spacing: max(2, h * 0.06)) {
            if pinned.isEmpty && extra.isEmpty {
                Image(systemName: "plus.app")
                    .font(.system(size: icon * 0.5))
                    .foregroundStyle(.secondary)
                    .frame(width: icon, height: h)
                    .help("Apps oder Ordner hierher ziehen")
            }
            ForEach(apps, id: \.self) { path in
                AppIcon(path: path, size: icon, running: running.paths.contains(path), pinned: true)
            }
            if !extra.isEmpty {
                DockDivider()
                ForEach(extra, id: \.self) { path in
                    AppIcon(path: path, size: icon, running: true, pinned: false)
                }
            }
            if !others.isEmpty || store.showTrash { DockDivider() }
            ForEach(others, id: \.self) { path in
                AppIcon(path: path, size: icon, running: false, pinned: true)
            }
            if store.showTrash { TrashIcon(size: icon) }
        }
        .frame(height: h)
        .padding(.horizontal, 2)
        .background(
            RoundedRectangle(cornerRadius: h * 0.3, style: .continuous)
                .strokeBorder(Color.accentColor, lineWidth: dropTarget ? 2 : 0)
        )
        .onDrop(of: [.fileURL], isTargeted: $dropTarget) { providers in
            for p in providers {
                _ = p.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    Task { @MainActor in Store.shared.pin(url) }
                }
            }
            return true
        }
    }
}

/// Dark folder tile matching the dark app-icon style (Finder's folder icons ignore it and use the accent colour).
struct FolderIcon: View {
    let path: String
    let size: CGFloat

    private var symbol: String {
        let home = NSHomeDirectory()
        switch path {
        case home + "/Downloads": return "arrow.down.circle"
        case home + "/Desktop": return "menubar.dock.rectangle"
        case home + "/Documents": return "doc.text"
        case home + "/Pictures": return "photo"
        case home + "/Music": return "music.note"
        case home + "/Movies": return "film"
        case home: return "house"
        case "/Applications": return "square.grid.2x2"
        default: return "folder"
        }
    }

    var body: some View {
        // App icons have ~10% transparent margin; match it so sizes line up.
        let inner = size * 0.82
        ZStack {
            RoundedRectangle(cornerRadius: inner * 0.225, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.24), Color(white: 0.11)], startPoint: .top, endPoint: .bottom))
            RoundedRectangle(cornerRadius: inner * 0.225, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.75)
            Image(systemName: symbol)
                .font(.system(size: inner * 0.44, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.88))
        }
        .frame(width: inner, height: inner)
        .shadow(color: .black.opacity(0.25), radius: 1.5, y: 1)
    }
}

/// Newest files of a folder, like a Dock stack.
func newestFiles(in folder: URL, limit: Int) -> [URL] {
    let keys: [URLResourceKey] = [.addedToDirectoryDateKey, .contentModificationDateKey]
    let items = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys,
                                                               options: [.skipsHiddenFiles])) ?? []
    func date(_ u: URL) -> Date {
        let v = try? u.resourceValues(forKeys: Set(keys))
        return v?.addedToDirectoryDate ?? v?.contentModificationDate ?? .distantPast
    }
    return Array(items.map { ($0, date($0)) }.sorted { $0.1 > $1.1 }.prefix(limit).map(\.0))
}

/// Quick Look thumbnail (real preview) with the file icon as fallback.
struct FileThumb: View {
    let url: URL
    let size: CGFloat
    @State private var image: NSImage?

    var body: some View {
        Image(nsImage: image ?? NSWorkspace.shared.icon(forFile: url.path))
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(image == nil ? 0 : 0.25), radius: 1.5, y: 1)
            .task(id: url) {
                let req = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: size, height: size),
                                                       scale: 2, representationTypes: .thumbnail)
                if let rep = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: req) {
                    image = rep.nsImage
                }
            }
    }
}

/// Folder shown the way the macOS Dock shows a stack: the newest files piled on top of each other.
struct StackIcon: View {
    let path: String
    let size: CGFloat
    @State private var files: [URL] = []

    var body: some View {
        let inner = size * 0.82
        ZStack {
            if files.isEmpty {
                FolderIcon(path: path, size: size)
            } else {
                ForEach(Array(files.reversed().enumerated()), id: \.element) { i, f in
                    let depth = files.count - 1 - i   // 0 = top
                    FileThumb(url: f, size: inner)
                        .rotationEffect(.degrees([0, -7, 6][min(depth, 2)]))
                        .offset(y: CGFloat(-depth) * size * 0.035)
                        .shadow(color: .black.opacity(0.3), radius: 1.5, y: 1)
                }
            }
        }
        .frame(width: size, height: size)
        .task(id: path) {
            while !Task.isCancelled {
                files = newestFiles(in: URL(fileURLWithPath: path), limit: 3)
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }
}

struct StackGrid: View {
    let folder: URL
    let close: () -> Void
    // Loaded up front: the popover takes its size from the first layout and doesn't grow afterwards.
    @State private var files: [URL]

    init(folder: URL, close: @escaping () -> Void) {
        self.folder = folder
        self.close = close
        _files = State(initialValue: newestFiles(in: folder, limit: 40))
    }

    var body: some View {
        let cols = 4
        let rows = CGFloat((files.count + cols - 1) / cols)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: folder.path))
                    .resizable().frame(width: 22, height: 22)
                VStack(alignment: .leading, spacing: 0) {
                    Text(FileManager.default.displayName(atPath: folder.path))
                        .font(.system(size: 13, weight: .semibold))
                    Text(files.count >= 40 ? "Neueste 40 Dateien" : "\(files.count) Dateien")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button { NSWorkspace.shared.open(folder); close() } label: {
                    HStack(spacing: 3) {
                        Text("Im Finder öffnen")
                        Image(systemName: "arrow.up.forward")
                    }
                    .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.tint)
                .clickable()
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 8)

            if files.isEmpty {
                Text("Ordner ist leer")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
            } else {
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(84), spacing: 4), count: cols), spacing: 6) {
                        ForEach(files, id: \.self) { f in
                            StackGridItem(url: f) { close() }
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 10)
                }
                .scrollIndicators(.never)
            }
        }
        // Fixed size: popovers from a non-activating panel take their size from the first layout.
        .frame(width: 370, height: files.isEmpty ? 110 : min(470, rows * 102 + 70))
    }
}

struct StackGridItem: View {
    let url: URL
    let close: () -> Void
    @State private var hover = false

    var body: some View {
        VStack(spacing: 4) {
            FileThumb(url: url, size: 56)
                .frame(height: 58)
            Text(url.lastPathComponent)
                .font(.system(size: 10))
                .lineLimit(2)
                .truncationMode(.middle)
                .multilineTextAlignment(.center)
                .frame(width: 76, height: 26, alignment: .top)
        }
        .padding(.vertical, 6)
        .frame(width: 84)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(hover ? 0.1 : 0))
        )
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .clickable()
        .onTapGesture { NSWorkspace.shared.open(url); close() }
        .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
        .contextMenu {
            Button("Öffnen") { NSWorkspace.shared.open(url); close() }
            Button("Im Finder zeigen") { NSWorkspace.shared.activateFileViewerSelecting([url]); close() }
        }
        .help(url.lastPathComponent)
    }
}

struct DockDivider: View {
    @Environment(\.dockScale) private var s
    var body: some View {
        Rectangle().fill(Color.primary.opacity(0.18)).frame(width: 1, height: baseTile * s * 0.62).padding(.horizontal, 3)
    }
}

struct TrashIcon: View {
    let size: CGFloat
    @State private var full = TrashIcon.isFull()
    @State private var target = false
    @State private var hover = false
    private static let url = URL(fileURLWithPath: NSHomeDirectory() + "/.Trash")

    static func isFull() -> Bool {
        ((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []).contains { $0 != ".DS_Store" }
    }

    var body: some View {
        VStack(spacing: 2) {
            Image(nsImage: NSImage(named: full ? NSImage.trashFullName : NSImage.trashEmptyName) ?? NSImage())
                .resizable()
                .frame(width: size, height: size)
                .scaleEffect(target || hover ? dockHoverScale : 1, anchor: .bottom)
                .animation(.spring(response: 0.22, dampingFraction: 0.75), value: target || hover)
            Circle().fill(.clear).frame(width: 4, height: 4)
        }
        .onHover { hover = $0 }
        .onTapGesture { NSWorkspace.shared.open(Self.url) }
        .help("Papierkorb")
        .onDrop(of: [.fileURL], isTargeted: $target) { providers in
            for p in providers {
                _ = p.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    try? FileManager.default.trashItem(at: url, resultingItemURL: nil)
                    Task { @MainActor in NSSound(named: "Pop")?.play() }
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { full = Self.isFull() }
            return true
        }
        .contextMenu {
            Button("Öffnen") { NSWorkspace.shared.open(Self.url) }
            Button("Papierkorb entleeren…") {
                Task {
                    _ = await Shell.appleScript("tell application \"Finder\" to empty trash")
                    full = Self.isFull()
                }
            }
        }
        .task {
            while !Task.isCancelled {
                full = Self.isFull()
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }
}

/// App icons rendered once into a single high-res bitmap. A workspace icon holds several
/// representations; while scaling (hover) SwiftUI may switch between them, which looks like flicker.
@MainActor
enum IconCache {
    private static var cache: [String: NSImage] = [:]

    static func icon(_ path: String) -> NSImage {
        if let img = cache[path] { return img }
        let src = NSWorkspace.shared.icon(forFile: path)
        let px = 256
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return src }
        rep.size = NSSize(width: px / 2, height: px / 2)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        src.draw(in: NSRect(x: 0, y: 0, width: px / 2, height: px / 2))
        NSGraphicsContext.restoreGraphicsState()
        let img = NSImage(size: rep.size)
        img.addRepresentation(rep)
        cache[path] = img
        return img
    }
}

struct AppIcon: View {
    let path: String
    let size: CGFloat
    let running: Bool
    var pinned: Bool = true
    @State private var hover = false
    @State private var showStack = false

    @ViewBuilder private var iconView: some View {
        if path.hasSuffix(".app") {
            Image(nsImage: IconCache.icon(path))
                .resizable()
                .interpolation(.high)
        } else {
            StackIcon(path: path, size: size)
        }
    }

    var body: some View {
        let url = URL(fileURLWithPath: path)
        VStack(spacing: 2) {
            iconView
                .frame(width: size, height: size)
                .scaleEffect(hover ? dockHoverScale : 1, anchor: .bottom)
                .animation(.spring(response: 0.22, dampingFraction: 0.75), value: hover)
            Circle()
                .fill(Color.primary.opacity(running ? 0.75 : 0))
                .frame(width: 4, height: 4)
        }
        .onHover { hover = $0 }
        .onTapGesture {
            if url.pathExtension == "app" { RunningApps.shared.activate(url) } else { showStack.toggle() }
        }
        .popover(isPresented: $showStack, arrowEdge: .top) {
            StackGrid(folder: url) { showStack = false }
        }
        .onReceive(NotificationCenter.default.publisher(for: .pierDismissPopovers)) { _ in showStack = false }
        .help(url.deletingPathExtension().lastPathComponent)
        .contextMenu {
            // Kept short, like the macOS Dock: options tucked away, hide/quit on top level.
            let app = running ? NSWorkspace.shared.runningApplications.first(where: { $0.bundleURL == url }) : nil
            Menu("Optionen") {
                if pinned {
                    Button("Aus Pier entfernen") { Store.shared.unpin(path) }
                } else {
                    Button("Im Pier behalten") { Store.shared.pin(url) }
                }
                Button("Im Finder zeigen") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            }
            if let app {
                Divider()
                Button("Ausblenden") { app.hide() }
                Button("Beenden") { app.terminate() }
            } else {
                Button("Öffnen") { NSWorkspace.shared.open(url) }
            }
        }
    }
}

struct NowPlayingWidget: View {
    @ObservedObject var np = NowPlayingService.shared
    @Environment(\.dockScale) private var s
    @Environment(\.dockCompact) private var compact
    @Environment(\.dockStyle) private var style

    var body: some View {
        // Nothing playing: the widget takes no space at all.
        if np.player != nil {
            if compact { compactBody } else { full }
        }
    }

    private var compactBody: some View {
        let h = baseTile * s
        return HStack(spacing: 7) {
            artworkView(size: h - 14, radius: 8)
            VStack(alignment: .leading, spacing: 0) {
                Text(np.title)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                Text(np.artist)
                    .font(.system(size: 9.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    control("backward.fill", "previous track")
                    control(np.playing ? "pause.fill" : "play.fill", "playpause", big: true)
                    control("forward.fill", "next track")
                }
                .padding(.top, 1)
            }
            .frame(maxWidth: h * 1.3, alignment: .leading)
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 6)
        .frame(height: h)
        .background(
            RoundedRectangle(cornerRadius: h * 0.3, style: .continuous).fill(Color.primary.opacity(style.isGlass ? 0 : 0.05))
        )
        .contextMenu {
            Button("Spotify/Musik öffnen") {
                let path = np.player == "Spotify" ? "/Applications/Spotify.app" : "/System/Applications/Music.app"
                NSWorkspace.shared.open(URL(fileURLWithPath: path))
            }
            WidgetMenu(kind: .nowPlaying)
        }
    }

    private var full: some View {
        Tile(units: 2.8, inset: 8) {
            HStack(spacing: 9 * s) {
                artwork
                VStack(alignment: .leading, spacing: 3 * s) {
                    if np.player == nil {
                        SmallLabel(text: "Musik")
                        Text("Nichts läuft")
                            .font(.system(size: 13 * s, weight: .semibold))
                        Spacer(minLength: 0)
                        Button {
                            np.command("play")
                        } label: {
                            Label("Musik öffnen", systemImage: "play.fill")
                                .font(.system(size: 10 * s, weight: .medium))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.tint)
                    } else {
                        Text(np.title)
                            .font(.system(size: 12.5 * s, weight: .semibold))
                            .lineLimit(1)
                        Text(np.artist)
                            .font(.system(size: 10.5 * s))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        HStack(spacing: 14 * s) {
                            control("backward.fill", "previous track")
                            control(np.playing ? "pause.fill" : "play.fill", "playpause", big: true)
                            control("forward.fill", "next track")
                        }
                        Bar(value: np.duration > 0 ? np.position / np.duration : 0, color: .primary.opacity(0.7))
                            .frame(height: 3 * s)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var artwork: some View { artworkView(size: 66 * s, radius: 12 * s) }

    private func artworkView(size: CGFloat, radius: CGFloat) -> some View {
        ZStack {
            if let img = np.artwork {
                Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
            } else {
                LinearGradient(colors: [.pink, .orange], startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.35, weight: .semibold))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }

    private func control(_ symbol: String, _ cmd: String, big: Bool = false) -> some View {
        Button { np.command(cmd) } label: {
            Image(systemName: symbol)
                .font(.system(size: compact ? (big ? 12 : 9) : (big ? 15 : 11) * s, weight: .semibold))
                .frame(width: compact ? 18 : 18 * s, height: compact ? 16 : 16 * s)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .clickable()
    }
}
