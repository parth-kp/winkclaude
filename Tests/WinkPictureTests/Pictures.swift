import AppKit
import CryptoKit
import SwiftUI
import Testing
@testable import WinkClaude
@testable import WinkCore

/// WINK_PICTURES=<folder> swift test --filter Pictures draws the intro and the panel, without touching the screen or the light.
@MainActor @Suite(.enabled(if: ProcessInfo.processInfo.environment["WINK_PICTURES"] != nil)) struct Pictures {
    let out = URL(fileURLWithPath: ProcessInfo.processInfo.environment["WINK_PICTURES"] ?? "/tmp")

    private func save(_ v: some View, _ name: String, _ scale: Double = 1) throws {
        let r = ImageRenderer(content: v)
        r.scale = scale
        let img = try #require(r.cgImage)
        try NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(name + ".png"))
    }

    private var board: Board {
        var b = Board()
        let now = Date()
        let all: [(String, String, String, [(String, String?, String?, Double)], Double)] = [
            ("1", "twining", "Pair two phones directly", [("UserPromptSubmit", nil, nil, 754), ("PreToolUse", "Edit", "Listener.kt", 4)], 4),
            ("2", "weather-app", "Add a rain radar to the home screen", [("UserPromptSubmit", nil, nil, 90), ("PermissionRequest", "Bash", nil, 32)], 32),
            ("3", "portfolio", "New photo gallery", [("UserPromptSubmit", nil, nil, 500), ("Stop", nil, nil, 260)], 260),
            ("4", "notes", "Reading list for January", [], 9000), ("5", "recipes", "Fix the serving size slider", [], 21000), ("6", "home-server", "Nightly backup script", [], 100000)]
        for (id, dir, _, events, _) in all { for (e, tool, file, ago) in events { b.take(Signal(event: e, session: id, cwd: "/Users/me/" + dir, tool: tool, detail: file), now.addingTimeInterval(-ago)) } }
        b.take(all.map { .init(id: $0.0, cwd: "/Users/me/" + $0.1, name: $0.2, pid: 1, status: nil, at: now.addingTimeInterval(-$0.4)) }, alive: { _ in true }, now)
        return b
    }

    @Test func intro() throws {
        let m = Model(light: Light(real: false)), show = Show(model: m, calm: false)
        show.sound.on = false
        var t = 0.0
        for at in [0.9, 1.12, 2.3, 3.0, 3.95, 7.0, 7.3, 8.9, 10.9, 16.0, 19.6] {
            while t < at { show.advance(1 / 60); t += 1 / 60 }
            try save(Welcome(model: m, show: show) {}, String(format: "film-%05.2f", at))
        }
        show.end()
    }

    /// The whole intro in a real window, off the edge of the screen and silent.
    @Test func introPlays() async throws {
        _ = NSApplication.shared
        let m = Model(light: Light(real: false)), show = Show(model: m, calm: false)
        show.sound.on = false
        let w = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 960, height: 600), styleMask: [.borderless], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.contentView = NSHostingView(rootView: Welcome(model: m, show: show) {})
        w.orderBack(nil)
        for _ in 0..<220 where show.phase != .connect { try await Task.sleep(for: .milliseconds(100)) }
        #expect(show.phase == .connect)
        #expect(m.demo)
        show.later()
        try await Task.sleep(for: .milliseconds(300))
        #expect(show.phase == .done && !m.demo)
        w.close()
    }

    /// Pictures for the README. Real controls only draw inside a window, so this uses one off the edge of the screen.
    @Test func readme() async throws {
        _ = NSApplication.shared
        for dark in [true, false] {
            for page in [false, true] {
                let m = Model(light: Light(real: false, pretend: true), board: board, connected: true)
                m.settingsOpen = page
                m.showsResting = true
                let key = Image(nsImage: EyesIcon.image(.still(.needs))).renderingMode(.template)
                let v = VStack(alignment: .trailing, spacing: 7) {
                    HStack(spacing: 16) {
                        Spacer()
                        key.padding(.horizontal, 6).padding(.vertical, 2).background(.white.opacity(0.22), in: .rect(cornerRadius: 5))
                        Image(systemName: "wifi"); Image(systemName: "battery.75percent"); Text("9:41")
                    }
                    .font(.system(size: 13, weight: .medium)).foregroundStyle(.white).padding(.horizontal, 16).frame(height: 28).background(.black.opacity(0.28))
                    Panel(model: m) {}.background(dark ? Color(white: 0.15) : Color(white: 0.94), in: .rect(cornerRadius: 16))
                        .environment(\.colorScheme, dark ? .dark : .light).compositingGroup().shadow(color: .black.opacity(0.4), radius: 18, y: 10).padding(.trailing, 26)
                    Spacer(minLength: 0)
                }
                .frame(width: 400, height: 760)
                .background(LinearGradient(colors: dark ? [Color(red: 0.36, green: 0.4, blue: 0.45), Color(red: 0.12, green: 0.13, blue: 0.16)] : [Color(red: 0.87, green: 0.89, blue: 0.92), Color(red: 0.6, green: 0.64, blue: 0.7)], startPoint: .topLeading, endPoint: .bottomTrailing))
                let w = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 400, height: 760), styleMask: [.borderless], backing: .buffered, defer: false)
                w.isReleasedWhenClosed = false
                w.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                let host = NSHostingView(rootView: v)
                w.contentView = host
                w.orderBack(nil)
                try await Task.sleep(for: .milliseconds(700))
                while !(0.07...0.11).contains((Light.now - m.moodStart).truncatingRemainder(dividingBy: 1.5)) { try await Task.sleep(for: .milliseconds(5)) }
                let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1200, pixelsHigh: 2280, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
                rep.size = NSSize(width: 400, height: 760)
                host.cacheDisplay(in: host.bounds, to: rep)
                try rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent("\(page ? "settings" : "sessions")-\(dark ? "dark" : "light").png"))
                w.close()
            }
        }
        let m = Model(light: Light(real: false)), show = Show(model: m, calm: false)
        try FileManager.default.createDirectory(at: out.appendingPathComponent("film"), withIntermediateDirectories: true)
        for i in 0..<(ProcessInfo.processInfo.environment["WINK_FILM"] == nil ? 0 : 198) {
            try save(Welcome(model: m, show: show) {}, String(format: "film/%03d", i))
            for _ in 0..<3 { show.advance(1 / 60) }
        }
        show.end()
    }

    @Test func panel() throws {
        for (name, b, dark) in [("panel-dark", board, true), ("panel-light", board, false), ("panel-empty", Board(), true)] {
            let m = Model(light: Light(real: false, pretend: true), board: b, connected: name != "panel-empty")
            for page in [false, true] where !page || name != "panel-empty" {
                m.settingsOpen = page
                try save(Panel(model: m) {}.background(dark ? Color(white: 0.17) : Color(white: 0.93)).environment(\.colorScheme, dark ? .dark : .light), name + (page ? "-settings" : ""), 2)
            }
        }
        for dark in [true, false] {
            let cards = VStack(spacing: 8) { ForEach(board.sessions.filter { $0.mood == .needs || $0.mood == .done }) { NoteCard(session: $0, open: {}, close: {}, over: State(initialValue: true)) } }
            try save(cards.padding(24).frame(width: 396).background(Color(white: dark ? 0.3 : 0.75)).environment(\.colorScheme, dark ? .dark : .light), "popups-\(dark ? "dark" : "light")", 2)
        }
        let running = Model(light: Light(real: false, pretend: true), board: { var b = board; b.take(Signal(event: "PostToolUse", session: "2", cwd: "", tool: "Bash", detail: nil)); return b }(), connected: true)
        try save(Panel(model: running) {}.background(Color(white: 0.17)).environment(\.colorScheme, .dark), "panel-unread", 2)
        let looks: [Eyes] = [.still(.idle), .at(.working, 1.5), .at(.working, 4), .still(.needs), .still(.failed), .still(.done), Eyes()]
        let icons = HStack(spacing: 14) { ForEach(looks.indices, id: \.self) { Image(nsImage: EyesIcon.image(looks[$0], dot: $0 % 2 == 1)) } }.padding(10).background(.white)
        try save(icons, "icons", 4)
    }
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["WINK_CONNECT"] != nil)) func connectHere() throws {
    let d = URL(fileURLWithPath: ProcessInfo.processInfo.environment["WINK_CONNECT"]!)
    try Setup(settings: d.appendingPathComponent("settings.json"), helper: Place.helper).connect()
}

@Test func onlySignedUpdatesAreTrusted() throws {
    let k = Curve25519.Signing.PrivateKey(), pub = k.publicKey.rawRepresentation.base64EncodedString()
    let payload = #"{"mac":{"build":3,"sha256":"ab","url":"https://example.com/a.dmg","version":"1.2.0"}}"#
    func sealed(_ p: String) throws -> Data { try JSONSerialization.data(withJSONObject: ["payload": p, "sig": k.signature(for: Data(payload.utf8)).base64EncodedString()]) }
    #expect(try Updater.open(sealed(payload), key: pub).build == 3)
    #expect(throws: Updater.Problem.self) { try Updater.open(sealed(payload.replacingOccurrences(of: "example", with: "evil")), key: pub) }
    #expect(throws: Updater.Problem.self) { try Updater.open(sealed(payload)) }
}

@MainActor @Test func themeChangesThePanelAtOnce() async throws {
    _ = NSApplication.shared
    let old = UserDefaults.standard.string(forKey: "theme"), m = Model(light: Light(real: false)), p = NSPopover()
    defer { UserDefaults.standard.set(old, forKey: "theme") }
    let w = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 60, height: 60), styleMask: [.borderless], backing: .buffered, defer: false)
    w.isReleasedWhenClosed = false
    w.orderBack(nil)
    p.contentViewController = NSHostingController(rootView: Panel(model: m) {})
    p.show(relativeTo: w.contentView!.bounds, of: w.contentView!, preferredEdge: .minY)
    var told = 0
    m.onChange = { told += 1; p.appearance = m.theme.appearance }
    for t in [Theme.light, .dark, .light] {
        m.theme = t
        #expect(m.theme == t)
        #expect(p.contentViewController?.view.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == (t == .dark ? .darkAqua : .aqua))
    }
    m.theme = .auto
    #expect(told == 4 && p.appearance == nil)
    p.close(); w.close()
}

/// WINK_OPEN=<pid>,<pid> checks that running sessions lead back to their terminal. WINK_CLICK=<pid> also goes there.
@MainActor @Test(.enabled(if: ProcessInfo.processInfo.environment["WINK_OPEN"] != nil)) func sessionsLeadToTheirTerminal() async throws {
    _ = NSApplication.shared
    let env = ProcessInfo.processInfo.environment
    for pid in env["WINK_OPEN"]!.split(separator: ",").compactMap({ Int32($0) }) {
        let h = try #require(Model.home(of: pid))
        print("found", pid, h.app.bundleIdentifier ?? "?", h.tty ?? "no tab")
        #expect(h.tty != nil)
    }
    guard let me = env["WINK_CLICK"].flatMap({ Int32($0) }) else { return }
    var b = Board()
    b.take([.init(id: "x", cwd: "/tmp", name: nil, pid: me, status: "busy", at: Date())], alive: { _ in true })
    let m = Model(light: Light(real: false), board: b)
    var looked: Set<String>?
    m.inFront(b.sessions) { looked = $0 }
    try await Task.sleep(for: .seconds(1.5))
    print("on screen now:", looked.map { $0.isEmpty ? "no" : "yes" } ?? "no answer")
    #expect(looked != nil)
    m.open(b.sessions[0])
    try await Task.sleep(for: .seconds(2))
    #expect(m.problem == nil)
}
