import SwiftUI
import SQLite3

struct T3Run: Identifiable, Equatable {
    let id: String        // run id
    let threadID: String
    let title: String
    let status: String    // queued, preparing, starting, running, waiting, completed, failed, ...
    let finishedAt: Date?

    var isActive: Bool { ["queued", "preparing", "starting", "running", "waiting"].contains(status) }
    var needsInput: Bool { status == "waiting" }
}

/// Reads T3 Code's local state database (read-only) for running and just-finished agent runs.
@MainActor
final class T3AgentsService: ObservableObject {
    static let shared = T3AgentsService()
    @Published var active: [T3Run] = []
    @Published var recent: [T3Run] = []
    @Published var available = true
    private var task: Task<Void, Never>?
    private let dbPath = NSHomeDirectory() + "/.t3/userdata/statev2.sqlite"

    /// Whether the widget currently has anything to show (drives dock relayout).
    @Published var hasContent = false

    func start() {
        guard task == nil else { return }
        task = Task {
            while !Task.isCancelled {
                await refresh()
                let has = !active.isEmpty || !recent.isEmpty
                if has != hasContent { hasContent = has }
                try? await Task.sleep(for: .seconds(2.5))
            }
        }
    }

    func refresh() async {
        let path = dbPath
        let rows = await Task.detached { T3AgentsService.query(path) }.value
        guard let rows else { available = false; return }
        available = true
        active = rows.filter(\.isActive)
        let cutoff = Date().addingTimeInterval(-15 * 60)
        recent = rows.filter { !$0.isActive && ($0.finishedAt ?? .distantPast) > cutoff }
    }

    nonisolated private static func query(_ path: String) -> [T3Run]? {
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        var db: OpaquePointer?
        let uri = "file:\(path)?mode=ro"
        guard sqlite3_open_v2(uri, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK else {
            sqlite3_close(db); return nil
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 300)
        // Latest run per top-level thread: active ones, plus ones finished in the last 15 minutes.
        let sql = """
        SELECT r.run_id, r.thread_id, t.title, r.status, r.completed_at
        FROM orchestration_v2_projection_runs r
        JOIN orchestration_v2_projection_threads t ON t.thread_id = r.thread_id
        WHERE t.deleted_at IS NULL AND t.archived_at IS NULL
          AND (r.status IN ('queued','preparing','starting','running','waiting')
               OR r.completed_at > strftime('%Y-%m-%dT%H:%M:%fZ', 'now', '-15 minutes'))
          AND r.ordinal = (SELECT MAX(r2.ordinal) FROM orchestration_v2_projection_runs r2 WHERE r2.thread_id = r.thread_id)
          AND COALESCE(json_extract(t.payload_json, '$.lineage.relationshipToParent'), '') <> 'subagent'
        ORDER BY (r.completed_at IS NULL) DESC, COALESCE(r.completed_at, r.requested_at) DESC
        LIMIT 12
        """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(stmt) }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        func text(_ i: Int32) -> String? {
            guard let c = sqlite3_column_text(stmt, i) else { return nil }
            return String(cString: c)
        }
        var out: [T3Run] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            out.append(T3Run(id: text(0) ?? UUID().uuidString, threadID: text(1) ?? "",
                             title: text(2) ?? "Thread", status: text(3) ?? "",
                             finishedAt: text(4).flatMap { iso.date(from: $0) }))
        }
        return out
    }

    func openT3() {
        let candidates = ["/Applications/T3 Code (Beta).app", "/Applications/T3 Code.app"]
        if let path = candidates.first(where: { FileManager.default.fileExists(atPath: $0) }) {
            NSWorkspace.shared.open(URL(fileURLWithPath: path))
        }
    }
}

struct T3AgentsWidget: View {
    @ObservedObject var t3 = T3AgentsService.shared
    @Environment(\.dockCompact) private var compact
    @Environment(\.dockScale) private var s
    @State private var show = false

    private static let appPath = ["/Applications/T3 Code (Beta).app", "/Applications/T3 Code.app"]
        .first { FileManager.default.fileExists(atPath: $0) }

    var body: some View {
        // Nothing running or just finished: take no space, like the music widget.
        if !t3.active.isEmpty || !t3.recent.isEmpty {
            content
        }
    }

    private var content: some View {
        let h = baseTile * s
        let first = t3.active.first ?? t3.recent.first
        let icon = h - 16
        return HStack(spacing: 7) {
            ZStack(alignment: .topTrailing) {
                Group {
                    if let p = Self.appPath {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: p)).resizable().interpolation(.high)
                    } else {
                        Image(systemName: "sparkles").font(.system(size: icon * 0.5))
                    }
                }
                .frame(width: icon, height: icon)
                if t3.active.count > 1 {
                    Text("\(t3.active.count)")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 4)
                        .frame(minWidth: 15, minHeight: 15)
                        .background(Capsule().fill(Color.red))
                        .offset(x: 4, y: -3)
                }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(first?.title ?? "")
                    .font(.system(size: 11.5, weight: .semibold))
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Circle().fill(statusColor).frame(width: 6, height: 6)
                        .opacity(t3.active.isEmpty ? 1 : 0.9)
                        .symbolEffect(.pulse, isActive: !t3.active.isEmpty)
                    Text(statusText)
                        .font(.system(size: 9.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: h * 2.1, alignment: .leading)
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 6)
        .frame(height: h)
        .contentShape(Rectangle())
        .onTapGesture { show.toggle() }
        .onReceive(NotificationCenter.default.publisher(for: .pierDismissPopovers)) { _ in show = false }
        .popover(isPresented: $show, arrowEdge: .top) { list }
    }

    private var statusColor: Color {
        if t3.active.contains(where: \.needsInput) { return .orange }
        if !t3.active.isEmpty { return .blue }
        return .green
    }

    private var statusText: String {
        let waiting = t3.active.filter(\.needsInput).count
        if waiting > 0 { return "wartet auf dich" }
        if t3.active.count > 1 { return "\(t3.active.count) Agents arbeiten" }
        if t3.active.count == 1 { return "arbeitet" }
        return "fertig"
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("T3 Agents").font(.headline)
                Spacer()
                Button("T3 öffnen") { t3.openT3(); show = false }
            }
            .padding(10)
            Divider()
            if t3.active.isEmpty && t3.recent.isEmpty {
                Text("Gerade arbeitet kein Agent.")
                    .foregroundStyle(.secondary)
                    .padding(12)
            }
            ForEach(t3.active + t3.recent) { r in
                HStack(spacing: 8) {
                    Image(systemName: icon(r))
                        .foregroundStyle(color(r))
                        .frame(width: 16)
                    Text(r.title).lineLimit(1)
                    Spacer()
                    Text(label(r)).font(.caption).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .contentShape(Rectangle())
                .onTapGesture { t3.openT3(); show = false }
            }
        }
        .frame(width: 340)
        .padding(.bottom, 6)
    }

    private func icon(_ r: T3Run) -> String {
        switch r.status {
        case "waiting": "hand.raised.fill"
        case "completed": "checkmark.circle.fill"
        case "failed": "exclamationmark.triangle.fill"
        case "interrupted", "cancelled": "stop.circle.fill"
        default: "sparkles"
        }
    }

    private func color(_ r: T3Run) -> Color {
        switch r.status {
        case "waiting": .orange
        case "completed": .green
        case "failed": .red
        case "interrupted", "cancelled": .secondary
        default: .accentColor
        }
    }

    private func label(_ r: T3Run) -> String {
        switch r.status {
        case "waiting": "wartet"
        case "completed": "fertig"
        case "failed": "Fehler"
        case "interrupted": "unterbrochen"
        case "cancelled": "abgebrochen"
        default: "arbeitet"
        }
    }
}
