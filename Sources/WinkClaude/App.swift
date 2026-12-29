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
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.target = self
        item.button?.action = #selector(toggle)
        item.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
        popover.behavior = .transient
        popover.delegate = self
        model.onChange = { [weak self] in self?.updateIcon() }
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
        let host = NSHostingController(rootView: Panel(model: model) { [weak self] in self?.openWelcome() })
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        popover.show(relativeTo: b.bounds, of: b, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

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
        b.toolTip = "WinkClaude: \(model.summary)"
        b.setAccessibilityLabel("WinkClaude, \(model.summary)")
        ticker?.invalidate()
        ticker = nil
        draw()
        guard model.mood != .idle else { return }
        let t = Timer(timeInterval: model.mood == .needs || model.mood == .failed ? 0.065 : 0.1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.draw() } }
        RunLoop.main.add(t, forMode: .common)
        ticker = t
    }

    private func draw() {
        let l = model.mood == .idle ? 0 : Int((Pattern.level(model.mood, Light.now - model.moodStart) * 8).rounded())
        let img = KeyIcon.menuBar[l]
        if item.button?.image !== img { item.button?.image = img }
    }
}

enum KeyIcon {
    /// A key with its light, from dark to fully lit.
    static let menuBar: [NSImage] = (0...8).map { step in
        let k = Double(step) / 8
        let img = NSImage(size: NSSize(width: 20, height: 16), flipped: false) { _ in
            NSColor.black.setStroke()
            let key = NSBezierPath(roundedRect: NSRect(x: 1.75, y: 1.75, width: 16.5, height: 12.5), xRadius: 3.6, yRadius: 3.6)
            key.lineWidth = 1.5
            key.stroke()
            NSColor.black.withAlphaComponent(0.14 * k).setFill()
            key.fill()
            let r = 1.7 + 1.5 * k
            NSColor.black.withAlphaComponent(0.4 + 0.6 * k).setFill()
            NSBezierPath(ovalIn: NSRect(x: 10 - r, y: 8 - r, width: r * 2, height: r * 2)).fill()
            return true
        }
        img.isTemplate = true
        return img
    }
}
