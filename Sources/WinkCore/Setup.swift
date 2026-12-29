import Foundation

/// Adds WinkClaude to Claude Code's settings and takes it out again.
public struct Setup {
    public static let events = ["SessionStart", "UserPromptSubmit", "PreToolUse", "PermissionRequest", "PostToolUse", "PostToolUseFailure", "Notification", "Stop", "StopFailure", "Interrupt", "SessionEnd"]
    static let mark = "WinkClaude/wink-hook"

    public enum Problem: LocalizedError {
        case unreadable
        public var errorDescription: String? { "Claude Code's settings file has a mistake in it, so WinkClaude left it alone. Fix settings.json and try again." }
    }

    let file: URL, command: String

    /// The check for the helper keeps Claude Code quiet if WinkClaude's files are ever deleted by hand.
    public init(settings: URL, helper: URL) {
        file = settings.resolvingSymlinksInPath()
        let h = "'" + helper.path.replacingOccurrences(of: "'", with: "'\\''") + "'"
        command = "[ ! -x \(h) ] || \(h)"
    }

    private func read() throws -> JSON {
        guard FileManager.default.fileExists(atPath: file.path) else { return .object([]) }
        let s = try String(contentsOf: file, encoding: .utf8)
        if s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .object([]) }
        guard let j = try? JSON(s), j.members != nil, j["hooks"] == nil || j["hooks"]?.members != nil else { throw Problem.unreadable }
        return j
    }

    private static func isOurs(_ hook: JSON) -> Bool { hook["command"]?.text?.contains(mark) == true }

    public var connected: Bool {
        guard let hooks = try? read()["hooks"] else { return false }
        return Self.events.allSatisfy { e in hooks[e]?.items?.contains { $0["hooks"]?.items?.contains { $0["command"]?.text == command } == true } == true }
    }

    static func removing(_ j: JSON) -> JSON {
        guard let events = j["hooks"]?.members else { return j }
        var j = j
        let kept: [JSON.Member] = events.compactMap { e in
            guard let groups = e.value.items, groups.contains(where: { $0["hooks"]?.items?.contains(where: isOurs) == true }) else { return e }
            let left: [JSON] = groups.compactMap { g in
                guard let hooks = g["hooks"]?.items, hooks.contains(where: isOurs) else { return g }
                var g = g
                let others = hooks.filter { !isOurs($0) }
                g["hooks"] = .array(others)
                return others.isEmpty ? nil : g
            }
            return left.isEmpty ? nil : .init(e.key, .array(left))
        }
        j["hooks"] = kept.isEmpty ? nil : .object(kept)
        return j
    }

    public func connect() throws {
        var j = Self.removing(try read())
        var hooks = j["hooks"] ?? .object([])
        for e in Self.events {
            let ours = JSON.object([.init("hooks", .array([.object([.init("type", .string("command")), .init("command", .string(command)), .init("timeout", .raw("5"))])]))])
            hooks[e] = .array((hooks[e]?.items ?? []) + [ours])
        }
        j["hooks"] = hooks
        try write(j)
    }

    public func disconnect() throws {
        let now = try read(), j = Self.removing(now)
        if j != now { try write(j) }
    }

    private func write(_ j: JSON) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let mode = try? fm.attributesOfItem(atPath: file.path)[.posixPermissions]
        if mode != nil {
            let copy = file.appendingPathExtension("winkclaude-backup")
            try? fm.removeItem(at: copy)
            try fm.copyItem(at: file, to: copy)
        }
        try Data((j.written() + "\n").utf8).write(to: file, options: .atomic)
        if let mode { try? fm.setAttributes([.posixPermissions: mode], ofItemAtPath: file.path) }
    }
}
