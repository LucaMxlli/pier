import SwiftUI
import UniformTypeIdentifiers

struct AppsWidget: View {
    @ObservedObject var store = Store.shared
    @ObservedObject var running = RunningApps.shared
    @Environment(\.dockScale) private var s
    @State private var dropTarget = false

    var body: some View {
        let pinned = store.active.pinned
        let extra = store.showRunning
            ? running.regular.map(\.path).filter { !pinned.contains($0) }
            : []
        let iconSize = 50 * s
        let step = iconSize + 6 * s
        let count = CGFloat(max(pinned.count + extra.count + (store.showTrash ? 1 : 0), 1))
        let dividers = CGFloat((extra.isEmpty ? 0 : 1) + (store.showTrash ? 1 : 0)) * 9 * s
        let units = max(1, (count * step + dividers + 14 * s) / (baseTile * s))
        Tile(units: units, inset: 7) {
            HStack(spacing: 6 * s) {
                if pinned.isEmpty && extra.isEmpty {
                    Image(systemName: "plus.app")
                        .font(.system(size: 26 * s))
                        .foregroundStyle(.secondary)
                        .help("Apps oder Ordner hierher ziehen")
                }
                ForEach(pinned, id: \.self) { path in
                    AppIcon(path: path, size: iconSize, running: running.paths.contains(path), pinned: true)
                }
                if !extra.isEmpty {
                    DockDivider()
                    ForEach(extra, id: \.self) { path in
                        AppIcon(path: path, size: iconSize, running: true, pinned: false)
                    }
                }
                if store.showTrash {
                    DockDivider()
                    TrashIcon(size: iconSize)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 18 * s, style: .continuous)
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

struct DockDivider: View {
    @Environment(\.dockScale) private var s
    var body: some View {
        Rectangle().fill(Color.primary.opacity(0.2)).frame(width: 1, height: 44 * s).padding(.horizontal, 1 * s)
    }
}

struct TrashIcon: View {
    let size: CGFloat
    @State private var full = TrashIcon.isFull()
    @State private var target = false
    private static let url = URL(fileURLWithPath: NSHomeDirectory() + "/.Trash")

    static func isFull() -> Bool {
        ((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []).contains { $0 != ".DS_Store" }
    }

    var body: some View {
        VStack(spacing: 3) {
            Image(nsImage: NSImage(named: full ? NSImage.trashFullName : NSImage.trashEmptyName) ?? NSImage())
                .resizable()
                .frame(width: size, height: size)
                .scaleEffect(target ? 1.15 : 1, anchor: .bottom)
                .animation(.spring(response: 0.25, dampingFraction: 0.6), value: target)
            Circle().fill(.clear).frame(width: 4, height: 4)
        }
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

struct AppIcon: View {
    let path: String
    let size: CGFloat
    let running: Bool
    var pinned: Bool = true
    @State private var hover = false
    @State private var bounce = false

    var body: some View {
        let url = URL(fileURLWithPath: path)
        VStack(spacing: 3) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
                .scaleEffect(hover ? 1.12 : 1, anchor: .bottom)
                .offset(y: bounce ? -8 : 0)
                .animation(.spring(response: 0.25, dampingFraction: 0.6), value: hover)
            Circle()
                .fill(Color.primary.opacity(running ? 0.75 : 0))
                .frame(width: 4, height: 4)
        }
        .onHover { hover = $0 }
        .onTapGesture {
            withAnimation(.easeOut(duration: 0.15)) { bounce = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { bounce = false }
            }
            if url.pathExtension == "app" { RunningApps.shared.activate(url) } else { NSWorkspace.shared.open(url) }
        }
        .help(url.deletingPathExtension().lastPathComponent)
        .contextMenu {
            Button("Öffnen") { NSWorkspace.shared.open(url) }
            Button("Im Finder zeigen") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            Divider()
            if pinned {
                Button("Aus Pier entfernen") { Store.shared.unpin(path) }
            } else {
                Button("Im Pier behalten") { Store.shared.pin(url) }
            }
            if running, let app = NSWorkspace.shared.runningApplications.first(where: { $0.bundleURL == url }) {
                Divider()
                Button("Ausblenden") { app.hide() }
                Button("Beenden") { app.terminate() }
            }
        }
    }
}

struct NowPlayingWidget: View {
    @ObservedObject var np = NowPlayingService.shared
    @Environment(\.dockScale) private var s

    var body: some View {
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
        .onAppear { np.start() }
    }

    private var artwork: some View {
        ZStack {
            if let img = np.artwork {
                Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
            } else {
                LinearGradient(colors: [.pink, .orange], startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: "music.note")
                    .font(.system(size: 22 * s, weight: .semibold))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: 66 * s, height: 66 * s)
        .clipShape(RoundedRectangle(cornerRadius: 12 * s, style: .continuous))
        .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
    }

    private func control(_ symbol: String, _ cmd: String, big: Bool = false) -> some View {
        Button { np.command(cmd) } label: {
            Image(systemName: symbol)
                .font(.system(size: (big ? 15 : 11) * s, weight: .semibold))
                .frame(width: 18 * s, height: 16 * s)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
