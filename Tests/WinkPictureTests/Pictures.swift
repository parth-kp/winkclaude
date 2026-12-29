import AppKit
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
        func s(_ e: String, _ id: String, _ dir: String, _ tool: String? = nil, _ detail: String? = nil, ago: Double) { b.take(Signal(event: e, session: id, cwd: "/Users/me/" + dir, tool: tool, detail: detail), now.addingTimeInterval(-ago)) }
        s("UserPromptSubmit", "1", "twining", ago: 754); s("PreToolUse", "1", "twining", "Edit", "Listener.kt", ago: 4)
        s("UserPromptSubmit", "2", "rate-import", ago: 90); s("PermissionRequest", "2", "rate-import", "Bash", ago: 32)
        s("Stop", "3", "portfolio", ago: 260); s("SessionStart", "4", "notes", ago: 9000); s("StopFailure", "5", "docs-site", ago: 700)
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

    @Test func panel() throws {
        for (name, b, dark) in [("panel-dark", board, true), ("panel-light", board, false), ("panel-empty", Board(), true)] {
            let m = Model(light: Light(real: false), board: b)
            for page in [false, true] where !page || name != "panel-empty" {
                m.settingsOpen = page
                try save(Panel(model: m) {}.background(dark ? Color(white: 0.17) : Color(white: 0.93)).environment(\.colorScheme, dark ? .dark : .light), name + (page ? "-settings" : ""), 2)
            }
        }
        let icons = HStack(spacing: 14) { ForEach([0, 2, 4, 6, 8], id: \.self) { Image(nsImage: KeyIcon.menuBar[$0]) } }.padding(10).background(.white)
        try save(icons, "icons", 4)
    }
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["WINK_CONNECT"] != nil)) func connectHere() throws {
    let d = URL(fileURLWithPath: ProcessInfo.processInfo.environment["WINK_CONNECT"]!)
    try Setup(settings: d.appendingPathComponent("settings.json"), helper: Place.helper).connect()
}
