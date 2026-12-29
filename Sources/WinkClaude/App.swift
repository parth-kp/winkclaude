import AppKit
import Carbon.HIToolbox
import SwiftUI
import WinkCore

@main
@MainActor
enum Main {
    static let delegate = AppDelegate()
    static func main() {
        signal(SIGPIPE, SIG_IGN)
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSWindowDelegate {
    let model = Model()
    private var item: NSStatusItem!, welcome: NSWindow?, show: Show?, ticker: Timer?, exits: [DispatchSourceSignal] = []
    private let popover = NSPopover()
    private lazy var popups = Popups(model: model)

    func applicationDidFinishLaunching(_: Notification) {
        let me = NSRunningApplication.current
        // A test copy with a folder of its own may run beside the real app.
        if ProcessInfo.processInfo.environment["WINK_HOME"] == nil, let id = me.bundleIdentifier, let other = NSRunningApplication.runningApplications(withBundleIdentifier: id).first(where: { $0 != me }) {
            other.activate()
            exit(0)
        }
        for s in [SIGTERM, SIGINT, SIGHUP] {
            signal(s, SIG_IGN)
            let d = DispatchSource.makeSignalSource(signal: s, queue: .main)
            d.setEventHandler { NSApp.terminate(nil) }
            d.resume()
            exits.append(d)
        }
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.target = self
        item.button?.action = #selector(toggle)
        item.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
        popover.behavior = .transient
        popover.delegate = self
        model.onChange = { [weak self] in self?.updateIcon(); self?.dress(); self?.popups.tidy() }
        model.onNews = { [weak self] s in
            guard let self, self.welcome == nil else { return }
            self.popups.show(s, under: self.item.button?.window?.frame)
        }
        let w = NSWorkspace.shared.notificationCenter
        w.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.model.light.rest() } }
        w.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.model.wake() } }
        model.start()
        model.updater.isIdle = { [weak self] in self.map { !$0.popover.isShown && $0.welcome == nil && $0.model.mood != .needs } ?? false }
        model.updater.start()
        registerShortcut()
        updateIcon()
        if !model.welcomed { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.openWelcome() } }
    }

    func applicationWillTerminate(_: Notification) { model.stop() }

    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool { open(); return false }

    /// Control-Option-L.
    private func registerShortcut() {
        var kind = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)), ref: EventHotKeyRef?
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            MainActor.assumeIsolated { Main.delegate.model.on.toggle() }
            return noErr
        }, 1, &kind, nil, nil)
        RegisterEventHotKey(UInt32(kVK_ANSI_L), UInt32(controlKey | optionKey), EventHotKeyID(signature: 0x57494E4B, id: 1), GetApplicationEventTarget(), 0, &ref)
    }

    @objc private func toggle() {
        if NSApp.currentEvent?.type == .rightMouseDown {
            let m = NSMenu()
            m.addItem(withTitle: "Watch Intro", action: #selector(openWelcome), keyEquivalent: "").target = self
            m.addItem(withTitle: "Quit WinkClaude", action: #selector(NSApplication.terminate), keyEquivalent: "q")
            item.menu = m
            item.button?.performClick(nil)
            item.menu = nil
            return
        }
        popover.isShown ? popover.performClose(nil) : open()
    }

    private func open() {
        if welcome != nil { return front() }
        guard !popover.isShown, let b = item.button else { return }
        model.watched = true
        popups.clear()
        let host = NSHostingController(rootView: Panel(model: model) { [weak self] in self?.openWelcome() })
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        dress()
        popover.show(relativeTo: b.bounds, of: b, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    /// Only the panel, because an app-wide look would also change the menu bar icon.
    private func dress() { popover.appearance = model.theme.appearance }

    func popoverDidClose(_: Notification) {
        popover.contentViewController = nil
        model.settingsOpen = false
        model.watched = false
    }

    // MARK: Intro

    @objc func openWelcome() {
        popover.performClose(nil)
        guard welcome == nil else { return front() }
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 960, height: 600), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        w.title = "Welcome to WinkClaude"
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
        w.isMovableByWindowBackground = true
        w.isReleasedWhenClosed = false
        w.appearance = NSAppearance(named: .darkAqua)
        w.delegate = self
        let s = Show(model: model)
        show = s
        let host = NSHostingView(rootView: Welcome(model: model, show: s) { [weak self] in self?.finishWelcome() })
        host.safeAreaRegions = []
        w.contentView = host
        w.center()
        welcome = w
        front()
    }

    private func front() {
        NSApp.activate(ignoringOtherApps: true)
        welcome?.makeKeyAndOrderFront(nil)
    }

    private func finishWelcome() {
        NSAnimationContext.runAnimationGroup({ c in
            c.duration = 0.3
            welcome?.animator().alphaValue = 0
        }, completionHandler: { MainActor.assumeIsolated { self.welcome?.close(); self.open() } })
    }

    func windowWillClose(_ n: Notification) {
        guard let w = welcome, n.object as? NSWindow === w else { return }
        show?.end()
        show = nil
        welcome = nil
        w.contentView = nil
        model.welcomed = true
    }

    // MARK: Menu bar

    private func updateIcon() {
        guard let b = item?.button else { return }
        b.appearsDisabled = !model.on
        let n = model.board.unread.count, more = n > 0 && model.board.mood >= .working ? ", \(n) to read" : ""
        b.toolTip = "WinkClaude: \(model.summary)\(more)"
        b.setAccessibilityLabel("WinkClaude, \(model.summary)\(more)")
        ticker?.invalidate()
        ticker = nil
        draw()
        guard model.mood != .idle else { return }
        let t = Timer(timeInterval: 1 / 15, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.draw() } }
        RunLoop.main.add(t, forMode: .common)
        ticker = t
    }

    private func draw() {
        let img = EyesIcon.image(model.smallEyes(), dot: !model.board.unread.isEmpty)
        if item.button?.image !== img { item.button?.image = img }
    }
}

@MainActor
enum EyesIcon {
    private static var drawn: [[Int]: NSImage] = [:]

    static func image(_ e: Eyes, dot: Bool = false) -> NSImage {
        func step(_ v: Double, _ n: Double) -> Int { Int((v * n).rounded()) }
        let key = [e.shape.hashValue, step(e.left, 5), step(e.right, 5), step(e.tilt, 10), step(e.x, 22), step(e.y, 22), dot ? 1 : 0]
        if let img = drawn[key] { return img }
        let img = NSImage(size: NSSize(width: 29, height: 16), flipped: true) { r in
            guard let g = NSGraphicsContext.current?.cgContext else { return false }
            if dot { g.fillEllipse(in: CGRect(x: 24.6, y: 0.8, width: 4.4, height: 4.4)) }
            g.translateBy(x: r.midX, y: r.midY)
            g.scaleBy(x: 11, y: 11)
            g.addPath(e.path)
            g.fillPath()
            return true
        }
        img.isTemplate = true
        drawn[key] = img
        return img
    }
}
