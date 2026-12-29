import Foundation
import Testing
@testable import WinkCore

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private func after(_ s: Double) -> Date { t0.addingTimeInterval(s) }

private struct Sandbox {
    let file: URL, setup: Setup
    init(_ text: String?) throws {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        file = d.appendingPathComponent("settings.json")
        if let text { try text.write(to: file, atomically: true, encoding: .utf8) }
        setup = Setup(settings: file, helper: URL(fileURLWithPath: "/Users/o'neil/Library/Application Support/WinkClaude/wink-hook"))
    }
    var text: String { get throws { try String(contentsOf: file, encoding: .utf8) } }
}

private let mine = """
{
  "zebra": 1.50,
  "model": "opus \\u00e9 a/b",
  "hooks": {
    "Stop": [
      {
        "matcher": "",
        "hooks": [
          {
            "type": "command",
            "command": "say \\"done\\""
          }
        ]
      }
    ]
  },
  "alpha": [],
  "big": 12345678901234567890
}

"""

@Suite struct SettingsTests {
    @Test func connectingThenDisconnectingGivesBackTheSameFile() throws {
        let b = try Sandbox(mine)
        try b.setup.connect()
        #expect(b.setup.connected)
        #expect(try b.text.contains("say \\\"done\\\""))
        try b.setup.disconnect()
        #expect(try b.text == mine)
        #expect(!b.setup.connected)
    }
    @Test func connectingTwiceAddsOnce() throws {
        let b = try Sandbox(mine)
        try b.setup.connect()
        let once = try b.text
        try b.setup.connect()
        #expect(try b.text == once)
        #expect(try JSON(once)["hooks"]?["Stop"]?.items?.count == 2)
    }
    @Test func worksWithNoFile() throws {
        let b = try Sandbox(nil)
        try b.setup.connect()
        #expect(b.setup.connected)
        try b.setup.disconnect()
        #expect(try b.text == "{}\n")
    }
    @Test(arguments: ["{ \"a\": 1, }", "{ // note\n}", "[]", "{\"hooks\": 3}", "{\"a\": 1} x", "{\"a\""]) func leavesABrokenFileAlone(_ bad: String) throws {
        let b = try Sandbox(bad)
        #expect(throws: Setup.Problem.self) { try b.setup.connect() }
        #expect(try b.text == bad)
    }
    @Test func keepsPermissionsLinksAndABackup() throws {
        let b = try Sandbox(mine), fm = FileManager.default
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: b.file.path)
        let link = b.file.deletingLastPathComponent().appendingPathComponent("link.json")
        try fm.createSymbolicLink(at: link, withDestinationURL: b.file)
        try Setup(settings: link, helper: URL(fileURLWithPath: "/x/WinkClaude/wink-hook")).connect()
        #expect(try fm.attributesOfItem(atPath: b.file.path)[.posixPermissions] as? Int == 0o600)
        #expect((try? fm.destinationOfSymbolicLink(atPath: link.path)) != nil)
        #expect(try String(contentsOf: b.file.resolvingSymlinksInPath().appendingPathExtension("winkclaude-backup"), encoding: .utf8) == mine)
    }
    @Test func theCommandSurvivesTheShell() throws {
        let b = try Sandbox(nil)
        try b.setup.connect()
        let c = try #require(try JSON(b.text)["hooks"]?["Stop"]?.items?.first?["hooks"]?.items?.first?["command"]?.text)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh"); p.arguments = ["-c", c]
        try p.run(); p.waitUntilExit()
        #expect(p.terminationStatus == 0)
    }
}

@Suite struct BoardTests {
    private func play(_ events: [Signal]) -> Board {
        var b = Board()
        for (i, e) in events.enumerated() { b.take(e, after(Double(i))) }
        return b
    }
    private func s(_ e: String, _ id: String = "a", tool: String? = nil, agent: String? = nil, kind: String? = nil, pid: Int32? = nil) -> Signal {
        Signal(event: e, session: id, cwd: "/x/twining", tool: tool, agent: agent, kind: kind, pid: pid)
    }

    @Test func aTurn() {
        var b = play([s("SessionStart")])
        #expect(b.mood == .idle)
        b.take(s("UserPromptSubmit"), after(1)); #expect(b.mood == .working)
        b.take(s("PreToolUse", tool: "Bash"), after(2)); #expect(b.sessions[0].doing == "Running a command")
        b.take(s("PermissionRequest", tool: "Bash"), after(3)); #expect(b.mood == .needs)
        b.take(s("PostToolUse", tool: "Bash"), after(4)); #expect(b.mood == .working)
        #expect(b.sessions[0].turn == after(1))
        b.take(s("Stop"), after(5)); #expect(b.mood == .done)
        b.seen(["other"]); #expect(b.mood == .done)
        b.seen(["a"]); #expect(b.mood == .idle)
        b.take(s("SessionEnd"), after(6)); #expect(b.sessions.isEmpty)
    }
    @Test func aHelperWorkingDoesNotHideAQuestion() {
        var b = play([s("UserPromptSubmit"), s("PermissionRequest", tool: "Edit"), s("PostToolUse", tool: "Read", agent: "h1")])
        #expect(b.mood == .needs)
        b.take(s("PostToolUse", tool: "Edit"), after(9)); #expect(b.mood == .working)
    }
    @Test func questionsInterruptsAndErrors() {
        #expect(play([s("PreToolUse", tool: "AskUserQuestion")]).mood == .needs)
        #expect(play([s("UserPromptSubmit"), s("Notification", kind: "elicitation_dialog")]).mood == .needs)
        #expect(play([s("UserPromptSubmit"), s("Stop"), s("Notification", kind: "idle_prompt")]).mood == .done)
        #expect(play([s("UserPromptSubmit"), s("Interrupt")]).mood == .idle)
        #expect(play([s("UserPromptSubmit"), s("StopFailure")]).mood == .failed)
        #expect(play([s("UserPromptSubmit"), s("Stop"), s("PostToolUse", agent: "h")]).mood == .done)
    }
    @Test func theMostUrgentSessionWins() {
        let b = play([s("UserPromptSubmit", "a"), s("PermissionRequest", "b", tool: "Bash"), s("Stop", "c")])
        #expect(b.mood == .needs)
        #expect(b.count(.working) == 1)
    }
    @Test func eyesWinkWithTheLight() {
        for t in stride(from: 0.0, to: 6, by: 0.01) {
            let e = Eyes.at(.needs, t)
            #expect(e.left == 1)
            if e.right < 0.1 { #expect(Pattern.level(.needs, t) == 1) }
        }
        #expect(Eyes.at(.needs, 0.09).right == 0 && Eyes.at(.needs, 0.37).right == 0 && Eyes.at(.needs, 1).right == 1)
        #expect(Eyes.at(.idle, 0).shape == .sleep && Eyes.at(.done, 5).shape == .smile && Eyes.still(.needs).right == 0)
        let shut = Eyes.blink(.at(.working, 1), .at(.done, 0), 0.5)
        #expect(shut.left == 0 && shut.right == 0)
    }
    @Test func finishedStaysUnreadWhileOthersWork() {
        let old = play([s("UserPromptSubmit", "a"), s("UserPromptSubmit", "b")])
        var b = old
        b.take(s("Stop", "a"), after(9))
        #expect(b.mood == .working && b.unread.map(\.id) == ["a"] && b.news(since: old).map(\.id) == ["a"])
        b.take([.init(id: "a", cwd: "/x", name: nil, pid: 1, status: "idle", at: after(10)), .init(id: "b", cwd: "/x", name: nil, pid: 1, status: "busy", at: after(10))], alive: { _ in true }, after(500))
        #expect(b.unread.map(\.id) == ["a"] && b.news(since: b).isEmpty)
        let before = b
        b.take(s("PermissionRequest", "b", tool: "Bash"), after(600))
        #expect(b.news(since: before).map(\.id) == ["b"] && b.unread.count == 1)
        b.seen(["a", "b"])
        #expect(b.unread.isEmpty && b.mood == .needs)
        b.take(s("UserPromptSubmit", "a"), after(601)); b.take(s("Stop", "a"), after(602))
        #expect(b.unread.count == 1)
        b.take(s("UserPromptSubmit", "a"), after(603))
        #expect(b.unread.isEmpty)
    }
    @Test func signalsCanBeSwitchedOff() {
        let b = play([s("UserPromptSubmit", "a"), s("PermissionRequest", "b", tool: "Bash"), s("StopFailure", "c")]), all: Set<Mood> = [.working, .needs, .done, .failed]
        #expect(b.signal(all, glowing: true, after(3)) == .needs)
        #expect(b.signal(all.subtracting([.needs]), glowing: true, after(3)) == .failed)
        #expect(b.signal([.done, .working], glowing: true, after(3)) == .done)
        #expect(b.signal([.done, .working], glowing: false, after(3)) == .working)
        #expect(b.signal([.done], glowing: false, after(3)) == .idle)
        #expect(b.signal(all.subtracting([.needs]), glowing: false, after(300)) == .working)
    }
    @Test func notesFindSessionsAndAnswers() {
        var b = Board()
        func note(_ st: String, _ at: Double, pid: Int32 = 5) -> Board.Note { .init(id: "a", cwd: "/x/y", name: "n", pid: pid, status: st, at: after(at)) }
        b.take([note("busy", -60)], alive: { _ in true }, t0)
        #expect(b.mood == .working)
        #expect(b.sessions[0].title == "n")
        b.take(s("PermissionRequest", tool: "Bash"), after(1))
        b.take([note("busy", 0.9)], alive: { _ in true }, after(2)); #expect(b.mood == .needs)
        b.take([note("busy", 5)], alive: { _ in true }, after(6)); #expect(b.mood == .working)
        b.take([note("idle", 8)], alive: { _ in true }, after(9)); #expect(b.mood == .idle)
        b.take([note("asking", 9.5)], alive: { _ in true }, after(9.6)); #expect(b.mood == .needs)
        b.take([note("idle", 8)], alive: { _ in false }, after(10)); #expect(b.sessions.isEmpty)
    }
}

@Suite struct SmallTests {
    @Test func signalsCarryNoPrivateText() throws {
        let j = #"{"hook_event_name":"PreToolUse","session_id":"a","cwd":"/p","prompt":"SECRET","tool_name":"Write","tool_input":{"file_path":"/p/a/Light.swift","content":"SECRET","command":"SECRET"},"tool_response":"SECRET"}"#
        let s = try #require(Signal(hook: Data(j.utf8), pid: 1))
        #expect(s.detail == "Light.swift")
        #expect(!String(decoding: try JSONEncoder().encode(s), as: UTF8.self).contains("SECRET"))
        #expect(Signal(hook: Data("nonsense".utf8), pid: nil) == nil)
    }
    @Test(arguments: Mood.allCases) func levelsStayInRange(_ m: Mood) {
        let l = stride(from: 0.0, to: 12, by: 0.01).map { Pattern.level(m, $0) }
        #expect(l.allSatisfy { (0...1).contains($0) })
        #expect((l.max()! > 0.95) == (m != .idle))
    }
}
