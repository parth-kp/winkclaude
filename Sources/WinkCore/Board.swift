import Foundation

/// Every Claude Code session and what it is up to.
public struct Board {
    public struct Session: Identifiable, Equatable {
        public let id: String
        public var cwd = "", name: String?, mood = Mood.idle, since: Date, turn: Date?, last: Date, tool: String?, detail: String?, pid: Int32?
        /// Who is waiting for an answer: "" is the main agent, anything else a helper it started.
        var waiting: Set<String> = []

        init(id: String, since: Date) { self.id = id; self.since = since; last = since }

        public var project: String { cwd.isEmpty ? "Claude Code" : (cwd as NSString).lastPathComponent }

        /// Claude Code names a session after what it is about, which says far more than its folder.
        public var title: String { name.flatMap { $0.isEmpty ? nil : $0 } ?? project }

        public var unread: Bool { mood == .done || mood == .failed }

        public var doing: String {
            switch mood {
            case .idle: return "Resting"
            case .done: return "Finished"
            case .failed: return "Stopped by an error"
            case .needs: return tool == "AskUserQuestion" ? "Has a question for you" : tool == "ExitPlanMode" ? "Has a plan for you to read" : "Needs your OK"
            case .working:
                switch tool {
                case "Edit", "Write", "NotebookEdit": return detail.map { "Writing \($0)" } ?? "Writing"
                case "Read": return detail.map { "Reading \($0)" } ?? "Reading"
                case "Bash", "Monitor": return "Running a command"
                case "Grep", "Glob", "LSP", "ToolSearch": return "Searching"
                case "WebSearch", "WebFetch": return "Looking online"
                case "Task", "Agent", "Workflow": return "Working with helpers"
                case .some(let t) where t.hasPrefix("mcp__"): return "Using \(t.split(separator: "_", omittingEmptySubsequences: true).dropFirst().first ?? "a tool")"
                default: return "Thinking"
                }
            }
        }
    }

    /// What Claude Code itself notes down about a running session.
    public struct Note {
        public var id: String, cwd: String, name: String?, pid: Int32, status: String?, at: Date
        public init(id: String, cwd: String, name: String?, pid: Int32, status: String?, at: Date) { self.id = id; self.cwd = cwd; self.name = name; self.pid = pid; self.status = status; self.at = at }
    }

    public private(set) var sessions: [Session] = []
    public init() {}

    public var mood: Mood { sessions.map(\.mood).max() ?? .idle }
    public func count(_ m: Mood) -> Int { sessions.count { $0.mood == m } }

    /// The one signal to show, out of those that are switched on.
    public func signal(_ on: Set<Mood>, glowing: Bool, _ now: Date = Date()) -> Mood {
        if on.contains(.needs), count(.needs) > 0 { return .needs }
        if on.contains(.failed), sessions.contains(where: { $0.mood == .failed && now.timeIntervalSince($0.since) < 120 }) { return .failed }
        if on.contains(.done), glowing { return .done }
        return on.contains(.working) && count(.working) > 0 ? .working : .idle
    }

    private mutating func change(_ id: String, _ now: Date, _ f: (inout Session) -> Void) {
        if !sessions.contains(where: { $0.id == id }) { sessions.append(Session(id: id, since: now)) }
        let i = sessions.firstIndex { $0.id == id }!, was = sessions[i].mood
        f(&sessions[i])
        if sessions[i].mood != was { sessions[i].since = now }
    }

    public mutating func take(_ s: Signal, _ now: Date = Date()) {
        if s.event == "SessionEnd" { return sessions.removeAll { $0.id == s.session } }
        let who = s.agent ?? ""
        change(s.session, now) { x in
            if !s.cwd.isEmpty, x.cwd.isEmpty || s.event == "SessionStart" { x.cwd = s.cwd }
            if let p = s.pid { x.pid = p }
            x.last = now
            func rest(_ m: Mood) { x.mood = m; x.waiting = []; x.tool = nil; x.detail = nil; x.turn = nil }
            func ask() { x.waiting.insert(who); x.mood = .needs; x.tool = s.tool; x.detail = nil }
            func work() {
                x.waiting.remove(who)
                if x.turn == nil { x.turn = now }
                guard x.waiting.isEmpty else { return }
                x.mood = .working
                x.tool = s.tool; x.detail = s.detail
            }
            switch s.event {
            case "UserPromptSubmit": x.waiting = []; x.turn = now; work()
            case "PreToolUse" where s.tool == "AskUserQuestion": ask()
            case "PreToolUse": work()
            // A background helper can report in after its session has finished.
            case "PostToolUse", "PostToolUseFailure": if x.mood == .needs || x.mood == .working { work() }
            case "PermissionRequest": ask()
            case "Notification" where s.kind == "elicitation_dialog" || s.kind == "elicitation_url_dialog": ask()
            case "Stop": if s.agent == nil { rest(.done) }
            case "StopFailure": if s.agent == nil { rest(.failed) }
            case "Interrupt": rest(.idle)
            default: break
            }
        }
    }

    public mutating func take(_ notes: [Note], alive: (Int32) -> Bool, _ now: Date = Date()) {
        for n in notes where alive(n.pid) {
            change(n.id, now) { x in
                x.pid = n.pid; x.name = n.name
                if x.mood == .idle, n.at.timeIntervalSince1970 > 0 { x.last = n.at }
                if x.cwd.isEmpty { x.cwd = n.cwd }
                // Hooks are quicker, so a note only counts once it is clearly newer.
                guard n.at > x.since.addingTimeInterval(0.3) || (x.mood == .idle && x.turn == nil) else { return }
                if n.status == "asking", x.mood == .idle || x.mood == .working { x.waiting = [""]; x.mood = .needs }
                if n.status == "busy", x.mood == .needs { x.waiting = []; x.mood = .working }
                if n.status == "busy", x.mood == .idle, n.at > now.addingTimeInterval(-6 * 3600) { x.mood = .working; x.turn = n.at }
                if n.status == "idle", x.mood == .working || x.mood == .needs { x.mood = .idle; x.waiting = []; x.tool = nil; x.turn = nil }
            }
        }
        let listed = Set(notes.map(\.id))
        sessions.removeAll { s in s.pid.map { !alive($0) } ?? (!listed.contains(s.id) && now.timeIntervalSince(s.since) > 3600) }
    }

    /// Finished or stopped, and nobody has looked at it since.
    public var unread: [Session] { sessions.filter(\.unread).sorted { $0.since > $1.since } }

    public mutating func seen(_ ids: Set<String>) { for i in sessions.indices where sessions[i].unread && ids.contains(sessions[i].id) { sessions[i].mood = .idle } }

    /// Sessions that have just begun to need someone, or have just ended.
    public func news(since old: Board) -> [Session] {
        sessions.filter { s in s.mood != .idle && s.mood != .working && !old.sessions.contains { $0.id == s.id && $0.mood == s.mood && $0.since == s.since } }
    }
}
