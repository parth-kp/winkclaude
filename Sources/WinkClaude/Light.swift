// The way to reach the Caps Lock light comes from pi-caps-blink by Boston Cartwright (MIT). See THIRD-PARTY.md.
import CoreGraphics
import Foundation
import IOKit.hidsystem
import WinkCore

@_silgen_name("IOHIDEventSystemClientCreateWithType")
private func makeClient(_ a: CFAllocator?, _ type: UInt32, _ o: CFDictionary?) -> IOHIDEventSystemClient?

/// Set for the crash handler, which can't carry anything with it.
nonisolated(unsafe) private var lit: Light?

/// The Caps Lock light. It can only be on or off, so in-between levels are very short flashes.
final class Light: @unchecked Sendable {
    private struct Wish { var level: ((Double) -> Double)?, start = 0.0, smooth = true, demo = false }

    private let lock = NSCondition()
    private var wish = Wish(), stopping = false, idle = true
    private let client = makeClient(nil, 2, nil)
    private var keys: [IOHIDServiceClient] = [], last = ""
    let available: Bool

    init(real: Bool = true, pretend: Bool = false) {
        available = pretend || !(real ? Self.find(client) : []).isEmpty
        guard real else { return }
        keys = Self.find(client)
        put("Auto")
        guard available else { return }
        let t = Thread { [weak self] in self?.run() }
        t.qualityOfService = .userInteractive
        t.name = "light"
        lit = self
        for s in [SIGSEGV, SIGBUS, SIGILL, SIGTRAP, SIGABRT] {
            signal(s) { s in
                // If the crash was in the light's own code this could hang, so the alarm ends it.
                alarm(2)
                lit?.release()
                signal(s, SIG_DFL)
                raise(s)
            }
        }
        t.start()
    }

    static var now: Double { ProcessInfo.processInfo.systemUptime }

    func show(_ level: ((Double) -> Double)?, from start: Double = Light.now, smooth: Bool = true, demo: Bool = false) {
        lock.withLock { wish = Wish(level: level, start: start, smooth: smooth, demo: demo); lock.broadcast() }
    }

    /// Hands the light back to macOS and waits until that is done.
    func rest() {
        guard available else { return }
        lock.withLock {
            wish = Wish()
            lock.broadcast()
            let limit = Date().addingTimeInterval(0.5)
            while !idle, lock.wait(until: limit) {}
        }
    }

    private static func find(_ c: IOHIDEventSystemClient?) -> [IOHIDServiceClient] {
        guard let c, let all = IOHIDEventSystemClientCopyServices(c) as? [IOHIDServiceClient] else { return [] }
        return all.filter { IOHIDServiceClientConformsTo($0, 1, 6) != 0 && (IOHIDServiceClientCopyProperty($0, "Built-In" as CFString) as? Bool) == true }
    }

    private func put(_ s: String) {
        guard s != last else { return }
        var ok = false
        for k in keys where IOHIDServiceClientSetProperty(k, "HIDCapsLockLED" as CFString, s as CFString) { ok = true }
        last = ok ? s : ""
        if !ok { keys = Self.find(client) }
    }

    private func release() { for k in keys { IOHIDServiceClientSetProperty(k, "HIDCapsLockLED" as CFString, "Auto" as CFString) } }

    private func run() {
        let slot = 0.018
        while true {
            lock.lock()
            while wish.level == nil {
                put("Auto")
                idle = true
                lock.broadcast()
                lock.wait()
            }
            idle = false
            let w = wish
            lock.unlock()
            // With Caps Lock on, the light has its usual job to do.
            if !w.demo, CGEventSource.flagsState(.combinedSessionState).contains(.maskAlphaShift) {
                put("Auto")
                usleep(200_000)
                continue
            }
            let l = w.level!(Self.now - w.start)
            if !w.smooth || l < 0.08 || l > 0.92 {
                put(l > 0.5 ? "On" : "Off")
                usleep(l < 0.08 ? 25_000 : 12_000)
            } else {
                put("On")
                usleep(UInt32(slot * l * 1e6))
                put("Off")
                usleep(UInt32(slot * (1 - l) * 1e6))
            }
        }
    }
}
