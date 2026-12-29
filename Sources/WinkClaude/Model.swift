import AppKit
import Carbon
import IOKit.pwr_mgt
import ServiceManagement
import SwiftUI
import WinkCore

enum Theme: String, CaseIterable {
    case auto, light, dark
    var appearance: NSAppearance? { switch self { case .auto: nil; case .light: NSAppearance(named: .aqua); case .dark: NSAppearance(named: .darkAqua) } }
}

@MainActor
final class Model: ObservableObject {
    @Published private(set) var board = Board()
    @Published private(set) var connected = false
    @Published var problem: String?
    @Published var settingsOpen = false
    @Published var showsResting = false

    let light: Light, updater = Updater()
    var onChange: () -> Void = {}, onNews: (Board.Session) -> Void = { _ in }
    private var glance: Timer?
    private(set) var mood = Mood.idle, moodStart = Light.now
    private var look: (mood: Mood, start: Double, was: (mood: Mood, age: Double)?)
    private var glowUntil = 0.0, source: DispatchSourceRead?, timer: Timer?, later: DispatchWorkItem?, awake: IOPMAssertionID?
    private let setup = Setup(settings: Place.claude.appendingPathComponent("settings.json"), helper: Place.helper)
    private let store = UserDefaults.standard
    /// The intro borrows the light.
    var demo = false { didSet { if demo != oldValue { settle(force: true) } } }

    init(light: Light = Light(), board: Board = Board(), connected: Bool = false) {
        self.connected = connected
        self.light = light
        self.board = board
        mood = board.mood
        look = (board.mood, Light.now, nil)
        store.register(defaults: ["light": true, "smooth": true, "update": true, "popups": true, "signals": [Mood.working, .needs, .done, .failed].map(\.rawValue)])
    }

    var on: Bool { get { store.bool(forKey: "light") } set { set("light", newValue) } }
    var smooth: Bool { get { store.bool(forKey: "smooth") } set { set("smooth", newValue) } }
    var popsUp: Bool { get { store.bool(forKey: "popups") } set { set("popups", newValue) } }
    var updatesItself: Bool { get { store.bool(forKey: "update") } set { objectWillChange.send(); store.set(newValue, forKey: "update") } }
    /// Which signals the light and the menu bar show.
    var signals: Set<Mood> {
        get { Set((store.array(forKey: "signals") as? [Int] ?? []).compactMap(Mood.init)) }
        set { objectWillChange.send(); store.set(newValue.map(\.rawValue).sorted(), forKey: "signals"); settle(force: true) }
    }
    var theme: Theme { get { store.string(forKey: "theme").flatMap(Theme.init) ?? .auto } set { objectWillChange.send(); store.set(newValue.rawValue, forKey: "theme"); onChange() } }
    var staysAwake: Bool { get { store.bool(forKey: "awake") } set { set("awake", newValue) } }
    var welcomed: Bool { get { store.bool(forKey: "welcomed") } set { store.set(newValue, forKey: "welcomed") } }
    private func set(_ k: String, _ v: Bool) { objectWillChange.send(); store.set(v, forKey: k); settle(force: true) }

    var opensAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do { try newValue ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() } catch { problem = "macOS didn't allow that. Move WinkClaude to Applications and try again." }
        }
    }

    func start() {
        try? FileManager.default.createDirectory(at: Place.folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        connected = setup.connected
        if connected { try? placeHelper() }
        listen()
        check()
    }

    func wake() { settle(force: true); check() }

    func stop() {
        light.rest()
        source?.cancel()
        unlink(Place.socket)
    }

    // MARK: Claude Code

    func connect() {
        do { try placeHelper(); try setup.connect(); problem = nil } catch { problem = error.localizedDescription }
        connected = setup.connected
        onChange()
    }

    func disconnect() {
        do { try setup.disconnect(); problem = nil } catch { problem = error.localizedDescription }
        connected = setup.connected
        onChange()
    }

    /// A copy outside the app, so moving or renaming WinkClaude never breaks the connection.
    private func placeHelper() throws {
        let from = Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/wink-hook"), new = Place.folder.appendingPathComponent("wink-hook.new")
        let d = try Data(contentsOf: from)
        if d == (try? Data(contentsOf: Place.helper)) { return }
        try? FileManager.default.removeItem(at: new)
        try FileManager.default.copyItem(at: from, to: new)
        guard rename(new.path, Place.helper.path) == 0 else { throw CocoaError(.fileWriteUnknown) }
    }

    private func listen() {
        let fd = socket(AF_UNIX, SOCK_DGRAM, 0)
        unlink(Place.socket)
        guard fd >= 0, let a = Place.address(Place.socket), Place.with(a, { bind(fd, $0, $1) }) == 0 else { return problem = "WinkClaude couldn't start listening. Quit it and open it again." }
        chmod(Place.socket, 0o600)
        _ = fcntl(fd, F_SETFL, O_NONBLOCK)
        var room: Int32 = 1 << 20
        setsockopt(fd, SOL_SOCKET, SO_RCVBUF, &room, socklen_t(MemoryLayout<Int32>.size))
        let s = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
        s.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.read(fd) } }
        s.setCancelHandler { close(fd) }
        s.resume()
        source = s
    }

    private func read(_ fd: Int32) {
        var b = [UInt8](repeating: 0, count: 8192), next = board
        while case let n = recv(fd, &b, b.count, 0), n > 0 {
            guard let s = try? JSONDecoder().decode(Signal.self, from: Data(b[0..<n])) else { continue }
            next.take(s)
            if s.event == "Stop", s.agent == nil { glowUntil = Light.now + Pattern.glow }
        }
        change(next)
    }

    private func change(_ next: Board) {
        let news = next.news(since: board)
        if next.sessions != board.sessions { board = next }
        settle()
        for s in news {
            // Some questions are answered for you straight away, so give them a moment.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in self?.tell(s) }
        }
    }

    /// Reads the small status files Claude Code keeps, which also covers sessions that were open before WinkClaude.
    private func check() {
        timer?.invalidate()
        let dir = Place.claude.appendingPathComponent("sessions").resolvingSymlinksInPath()
        var notes: [Board.Note] = []
        for f in (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [] where f.pathExtension == "json" {
            guard let d = try? Data(contentsOf: f), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], j["kind"] as? String == "interactive",
                  let id = j["sessionId"] as? String, let pid = j["pid"] as? Int else { continue }
            // Claude Code also says "waiting" for its own menus, which nobody needs a wink for.
            let reason = j["waitingFor"] as? String ?? "", asks = j["status"] as? String == "waiting" && (reason.contains("permission") || reason.contains("input"))
            notes.append(.init(id: id, cwd: j["cwd"] as? String ?? "", name: j["name"] as? String, pid: Int32(pid), status: asks ? "asking" : j["status"] as? String,
                               at: Date(timeIntervalSince1970: (j["statusUpdatedAt"] as? Double ?? 0) / 1000)))
        }
        var next = board
        next.take(notes, alive: { kill($0, 0) == 0 || errno == EPERM })
        change(next)
        let t = Timer(timeInterval: board.mood >= .working || watched ? 1.5 : 10, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.check() } }
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    var watched = false { didSet { if watched { check() } } }

    // MARK: What you have already seen

    func seen(_ ids: Set<String>) {
        guard board.unread.contains(where: { ids.contains($0.id) }) else { return }
        board.seen(ids)
        settle()
    }

    private func tell(_ s: Board.Session) {
        func current() -> Bool { board.sessions.contains { $0.id == s.id && $0.mood == s.mood && $0.since == s.since } }
        guard current() else { return }
        inFront([s]) { [weak self] ids in
            guard let self, current() else { return }
            if ids.contains(s.id) { self.seen(ids) } else if self.popsUp, self.signals.contains(s.mood), !self.watched, !self.demo { self.onNews(s) }
        }
    }

    private func look(for unread: Bool) {
        guard unread != (glance != nil) else { return }
        glance?.invalidate()
        glance = nil
        guard unread else { return }
        let t = Timer(timeInterval: 3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { if let self { self.inFront(self.board.unread) { [weak self] in self?.seen($0) } } }
        }
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)
        glance = t
    }

    /// Which of these sessions is on screen right now, with somebody there to see it.
    func inFront(_ all: [Board.Session], _ done: @escaping @MainActor (Set<String>) -> Void) {
        let away = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        guard away < 30, let front = NSWorkspace.shared.frontmostApplication else { return done([]) }
        let here = all.compactMap { s in s.pid.flatMap(Self.home).flatMap { $0.app == front ? (s.id, $0.tty) : nil } }
        guard !here.isEmpty else { return done([]) }
        let script: String
        switch front.bundleIdentifier {
        case "com.googlecode.iterm2": script = "tell application id \"com.googlecode.iterm2\" to tty of current session of current window"
        case "com.apple.Terminal": script = "tell application id \"com.apple.Terminal\" to tty of selected tab of front window"
        // Other apps don't say which session they show, so being in the app has to do.
        default: return done(Set(here.map(\.0)))
        }
        guard mayAsk(front) else { return done([]) }
        let p = Process(), words = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", script]
        p.standardOutput = words
        p.standardError = FileHandle.nullDevice
        p.terminationHandler = { _ in
            let tty = String(decoding: words.fileHandleForReading.availableData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            DispatchQueue.main.async { done(Set(here.filter { $0.1 == tty }.map(\.0))) }
        }
        do { try p.run() } catch { done([]) }
    }

    /// Never brings up the macOS question. That only belongs to a click.
    private func mayAsk(_ app: NSRunningApplication) -> Bool {
        guard let id = app.bundleIdentifier, let to = NSAppleEventDescriptor(bundleIdentifier: id).aeDesc else { return false }
        return AEDeterminePermissionToAutomateTarget(to, typeWildCard, typeWildCard, false) == noErr
    }

    // MARK: What to show

    private func settle(force: Bool = false) {
        later?.cancel()
        let t = Light.now
        if board.mood != look.mood { look = (board.mood, t, (look.mood, t - look.start)) }
        let next = board.signal(signals, glowing: t < glowUntil)
        if next == .done || next == .failed {
            let w = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.settle() } }
            later = w
            DispatchQueue.main.asyncAfter(deadline: .now() + (next == .done ? glowUntil - t + 0.02 : 5), execute: w)
        }
        if next != mood || force || (next == .done && moodStart < glowUntil - Pattern.glow - 0.01) {
            mood = next
            moodStart = next == .done ? glowUntil - Pattern.glow : t
            if !demo {
                if on, next != .idle { light.show({ Pattern.level(next, $0) }, from: moodStart, smooth: smooth) } else { light.show(nil) }
            }
        }
        look(for: !board.unread.isEmpty)
        keepAwake(staysAwake && board.count(.working) > 0)
        onChange()
    }

    private func keepAwake(_ yes: Bool) {
        if yes, awake == nil {
            var id = IOPMAssertionID(0)
            if IOPMAssertionCreateWithName(kIOPMAssertPreventUserIdleSystemSleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), "Claude is working" as CFString, &id) == kIOReturnSuccess { awake = id }
        } else if !yes, let id = awake { IOPMAssertionRelease(id); awake = nil }
    }

    /// Goes to the terminal tab a session is in, or at least to its app.
    func open(_ s: Board.Session) {
        seen([s.id])
        guard let pid = s.pid, let (app, tty) = Self.home(of: pid) else { return problem = "WinkClaude couldn’t find the window for this session." }
        problem = nil
        NSApp.yieldActivation(to: app)
        app.activate()
        if let tty { select(tty, in: app) }
    }

    static func home(of session: Int32) -> (app: NSRunningApplication, tty: String?)? {
        var i = proc_bsdinfo(), pid = session
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &i, Int32(MemoryLayout<proc_bsdinfo>.size)) > 0 else { return nil }
        let tty = i.e_tdev != UInt32.max ? devname(dev_t(bitPattern: i.e_tdev), S_IFCHR).map { "/dev/" + String(cString: $0) } : nil
        for _ in 0..<12 where pid > 1 {
            var path = [CChar](repeating: 0, count: 4096)
            proc_pidpath(pid, &path, UInt32(path.count))
            // iTerm runs its shells from a helper that isn't part of the app.
            let iterm = String(cString: path).contains("/iTermServer")
            if let a = iterm ? NSRunningApplication.runningApplications(withBundleIdentifier: "com.googlecode.iterm2").first : NSRunningApplication(processIdentifier: pid), a.activationPolicy == .regular { return (a, tty) }
            // Terminals start shells through `login`, which belongs to root, and only the short form may be read for that.
            var up = proc_bsdshortinfo()
            guard proc_pidinfo(pid, PROC_PIDT_SHORTBSDINFO, 0, &up, Int32(MemoryLayout<proc_bsdshortinfo>.size)) > 0 else { return nil }
            pid = Int32(up.pbsi_ppid)
        }
        return nil
    }

    private func select(_ tty: String, in app: NSRunningApplication) {
        let script: String
        switch app.bundleIdentifier {
        case "com.googlecode.iterm2":
            script = """
            tell application id "com.googlecode.iterm2"
              repeat with w in windows
                repeat with t in tabs of w
                  repeat with s in sessions of t
                    if tty of s is "\(tty)" then
                      activate
                      select w
                      select t
                      select s
                      return
                    end if
                  end repeat
                end repeat
              end repeat
            end tell
            """
        case "com.apple.Terminal":
            script = """
            tell application id "com.apple.Terminal"
              repeat with w in windows
                repeat with t in tabs of w
                  if tty of t is "\(tty)" then
                    activate
                    if miniaturized of w then set miniaturized of w to false
                    set selected of t to true
                    set index of w to 1
                    return
                  end if
                end repeat
              end repeat
            end tell
            """
        default: return
        }
        // In a process of its own, so macOS asking for permission can't freeze the light or the panel.
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", script]
        let words = Pipe(), name = app.localizedName ?? "your terminal"
        p.standardError = words
        p.terminationHandler = { [weak self] p in
            guard p.terminationStatus != 0 else { return }
            let denied = String(decoding: words.fileHandleForReading.availableData, as: UTF8.self).contains("-1743")
            DispatchQueue.main.async { self?.problem = denied ? "To jump to the right tab, allow WinkClaude to control \(name) in System Settings → Privacy & Security → Automation." : "WinkClaude opened \(name) but couldn’t find the tab." }
        }
        try? p.run()
    }

    /// The face in the panel.
    func eyes(_ now: Double = Light.now) -> Eyes {
        let t = now - look.start, e = Eyes.at(look.mood, t)
        return look.was.map { Eyes.blink(.at($0.mood, $0.age + t), e, t / Eyes.turn) } ?? e
    }

    /// The face in the menu bar, which only moves for signals that are on.
    func smallEyes(_ now: Double = Light.now) -> Eyes {
        if mood != .idle { return .at(mood, now - moodStart) }
        return board.mood == .working || board.mood == .needs ? Eyes() : .still(board.mood)
    }

    var summary: String {
        let n = board.count(.needs), w = board.count(.working)
        if n > 0 { return n == 1 ? "Claude needs you" : "\(n) sessions need you" }
        if w > 0 { return w == 1 ? "Claude is working" : "\(w) sessions are working" }
        if board.count(.failed) > 0 { return "Something went wrong" }
        return board.count(.done) > 1 ? "\(board.count(.done)) sessions are done" : board.count(.done) > 0 ? "All done" : "All quiet"
    }
}
