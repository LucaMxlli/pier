import SwiftUI
import SQLite3

struct T3Run: Identifiable, Equatable {
    let id: String        // run id
    let threadID: String
    let title: String
    let status: String    // queued, preparing, starting, running, waiting, completed, failed, ...
    let finishedAt: Date?
    let startedAt: Date?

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
        SELECT r.run_id, r.thread_id, t.title, r.status, r.completed_at, r.requested_at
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
                             finishedAt: text(4).flatMap { iso.date(from: $0) },
                             startedAt: text(5).flatMap { iso.date(from: $0) }))
        }
        return out
    }

    private lazy var environmentID: String? = {
        let path = NSHomeDirectory() + "/.t3/userdata/environment-id"
        return (try? String(contentsOfFile: path, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
    }()

    /// Jumps straight into the thread via T3's deep link (t3code://threads/<env>/<thread>).
    func openThread(_ threadID: String) {
        guard let env = environmentID, !env.isEmpty,
              let e = env.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let t = threadID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: "t3code://threads/\(e)/\(t)") else { openT3(); return }
        NSWorkspace.shared.open(url)
    }

    func openT3() {
        let candidates = ["/Applications/T3 Code (Beta).app", "/Applications/T3 Code.app"]
        if let path = candidates.first(where: { FileManager.default.fileExists(atPath: $0) }) {
            NSWorkspace.shared.open(URL(fileURLWithPath: path))
        }
    }
}

/// One line in the mini list: status dot, title, elapsed time.
struct AgentRow: View {
    let run: T3Run

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            HStack(spacing: 5) {
                Circle().fill(color).frame(width: 6, height: 6)
                Text(run.title)
                    .font(.system(size: 10.5, weight: run.isActive ? .semibold : .regular))
                    .foregroundStyle(run.isActive ? .primary : .secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
        }
        .help("\(run.title) – \(label)")
    }

    private var color: Color {
        switch run.status {
        case "waiting": .orange
        case "completed": .green
        case "failed": .red
        case "interrupted", "cancelled": .gray
        default: .blue
        }
    }

    private var label: String {
        switch run.status {
        case "waiting": "wartet auf dich"
        case "completed": "fertig"
        case "failed": "Fehler"
        case "interrupted": "unterbrochen"
        case "cancelled": "abgebrochen"
        default: "arbeitet"
        }
    }

    private func time(now: Date) -> String {
        if run.status == "waiting" { return "wartet" }
        guard let d = run.isActive ? run.startedAt : run.finishedAt else { return "" }
        let m = max(0, Int(now.timeIntervalSince(d) / 60))
        let t = m < 1 ? "jetzt" : (m < 60 ? "\(m)m" : "\(m / 60)h")
        return run.isActive ? t : "✓ \(t)"
    }
}

/// One agent run: title plus a status line with a coloured dot and elapsed time.
struct AgentChip: View {
    let run: T3Run
    let height: CGFloat
    @State private var hover = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            VStack(alignment: .leading, spacing: 1) {
                Text(run.title)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Circle().fill(color).frame(width: 6, height: 6)
                    Text(status(now: ctx.date))
                        .font(.system(size: 9.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(width: 104, alignment: .leading)
        }
        .padding(.horizontal, 8)
        .frame(height: height)
        .background(
            RoundedRectangle(cornerRadius: height * 0.32, style: .continuous)
                .fill(Color.primary.opacity(hover ? 0.12 : 0.06))
        )
        .opacity(run.isActive ? 1 : 0.7)
        .onHover { hover = $0 }
        .help(run.title)
    }

    private var color: Color {
        switch run.status {
        case "waiting": .orange
        case "completed": .green
        case "failed": .red
        case "interrupted", "cancelled": .gray
        default: .blue
        }
    }

    private func status(now: Date) -> String {
        func mins(_ d: Date?) -> String {
            guard let d else { return "" }
            let m = max(0, Int(now.timeIntervalSince(d) / 60))
            return m < 1 ? "gerade" : (m < 60 ? "\(m) min" : "\(m / 60) h \(m % 60) min")
        }
        switch run.status {
        case "waiting": return "wartet auf dich"
        case "completed": return "fertig · vor \(mins(run.finishedAt))"
        case "failed": return "Fehler"
        case "interrupted": return "unterbrochen"
        case "cancelled": return "abgebrochen"
        default: return "arbeitet · \(mins(run.startedAt))"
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
        let all = t3.active + t3.recent
        let shown = Array(all.prefix(all.count > 3 ? 2 : 3))
        let icon = (h - 22).rounded()
        return HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(shown) { r in
                    AgentRow(run: r)
                        .padding(.vertical, 1)
                        .contentShape(Rectangle())
                        .clickable()
                        .onTapGesture { t3.openThread(r.threadID) }
                }
                if all.count > shown.count {
                    Text("+\(all.count - shown.count) weitere")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .contentShape(Rectangle())
                        .clickable()
                        .onTapGesture { show.toggle() }
                }
            }
            .frame(width: 170, alignment: .leading)
        }
        .padding(.horizontal, 4)
        .frame(height: h)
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
                .clickable()
                .onTapGesture { t3.openThread(r.threadID); show = false }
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
