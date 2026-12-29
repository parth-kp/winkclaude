import Foundation

/// What the helper tells the app. Prompts, answers, commands and file contents never go in here.
public struct Signal: Codable, Equatable {
    public var event: String, session: String, cwd = "", tool: String?, detail: String?, agent: String?, kind: String?, pid: Int32?

    public init(event: String, session: String, cwd: String = "", tool: String? = nil, detail: String? = nil, agent: String? = nil, kind: String? = nil, pid: Int32? = nil) {
        self.event = event; self.session = session; self.cwd = cwd; self.tool = tool; self.detail = detail; self.agent = agent; self.kind = kind; self.pid = pid
    }

    public init?(hook d: Data, pid: Int32?) {
        guard let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let event = j["hook_event_name"] as? String, let session = j["session_id"] as? String else { return nil }
        let input = j["tool_input"] as? [String: Any]
        let file = (input?["file_path"] ?? input?["notebook_path"]) as? String
        self.init(event: event, session: String(session.prefix(80)), cwd: String((j["cwd"] as? String ?? "").suffix(300)), tool: (j["tool_name"] as? String).map { String($0.prefix(80)) },
                  detail: file.map { String(($0 as NSString).lastPathComponent.prefix(80)) }, agent: (j["agent_id"] as? String).map { String($0.prefix(80)) },
                  kind: j["notification_type"] as? String, pid: pid)
    }
}

public enum Place {
    public static let folder: URL = ProcessInfo.processInfo.environment["WINK_HOME"].map { URL(fileURLWithPath: $0) }
        ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/WinkClaude")
    public static var socket: String { folder.appendingPathComponent("s").path }
    public static var helper: URL { folder.appendingPathComponent("wink-hook") }
    public static let claude: URL = ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"].map { URL(fileURLWithPath: $0) }
        ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude")

    public static func address(_ path: String) -> sockaddr_un? {
        var a = sockaddr_un()
        a.sun_family = sa_family_t(AF_UNIX)
        let b = Array(path.utf8)
        guard b.count < MemoryLayout.size(ofValue: a.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &a.sun_path) { $0.copyBytes(from: b) }
        return a
    }

    public static func with<T>(_ a: sockaddr_un, _ f: (UnsafePointer<sockaddr>, socklen_t) -> T) -> T {
        var a = a
        return withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { f($0, socklen_t(MemoryLayout<sockaddr_un>.size)) } }
    }

    @discardableResult public static func send(_ s: Signal) -> Bool {
        guard let d = try? JSONEncoder().encode(s), let a = address(socket) else { return false }
        let fd = Darwin.socket(AF_UNIX, SOCK_DGRAM, 0)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        _ = fcntl(fd, F_SETFL, O_NONBLOCK)
        return d.withUnsafeBytes { b in with(a) { sendto(fd, b.baseAddress, b.count, 0, $0, $1) } } == d.count
    }
}
