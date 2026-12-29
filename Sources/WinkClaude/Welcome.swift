import AppKit
import AVFoundation
import SwiftUI
import WinkCore

private func mix(_ a: Double, _ b: Double, _ k: Double) -> Double { a + (b - a) * k }
private func clamp(_ x: Double, _ a: Double = 0, _ b: Double = 1) -> Double { min(b, max(a, x)) }
private func ease(_ x: Double) -> Double { let k = clamp(x); return k * k * (3 - 2 * k) }
private func out(_ x: Double) -> Double { 1 - pow(1 - clamp(x), 3) }
private func rgb(_ a: Int, _ b: Int, _ k: Double) -> Color {
    func part(_ s: Int) -> Double { mix(Double(a >> s & 255), Double(b >> s & 255), clamp(k)) / 255 }
    return Color(.sRGB, red: part(16), green: part(8), blue: part(0))
}

@MainActor
final class Show {
    enum Phase { case film, real, connect, done }
    static let length = 10.0, realLength = 8.4
    static let cues: [(Double, Double, String)] = [(0.3, 1.8, "Claude is working."), (1.95, 3.25, "You don’t have to watch."), (3.4, 4.85, "WinkClaude"), (5, 6.55, "It breathes while Claude works."), (6.7, 8.1, "It winks when you’re needed."), (8.25, 9.9, "One long glow. All done.")]
    static let winks = (first: 6.95, gap: 0.28)

    private(set) var phase = Phase.film, t = 0.0, since = 0.0, clock = 0.0
    /// How big the eyes are, how far down they sit, and how much of the keyboard shows.
    private(set) var pose = (em: 120.0, y: 0.55, keys: 0.0)
    private(set) var waves: [(at: Double, power: Double)] = []
    let sound = Sound(), model: Model
    private let calm: Bool
    private var before: Date?, realStart = 0.0

    init(model: Model, calm: Bool = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion) {
        self.model = model
        self.calm = calm
        model.demo = true
        model.light.show(nil)
        if calm { enter(.real); pose = goal } else { sound.play("film") }
    }

    func end() { sound.quiet(); model.demo = false }

    func skip() {
        sound.fade()
        if phase == .film { enter(.real) } else if phase == .real { enter(.connect) }
    }

    /// The light in the film. The real one follows the same numbers in the next part.
    static func film(_ t: Double) -> Double {
        switch t {
        case ..<3.3: return pow((1 - cos(t / 1.65 * 2 * .pi)) / 2, 1.6)
        case ..<5: return 0.95
        case ..<6.6: return pow((1 - cos((t - 5) / 1.6 * 2 * .pi)) / 2, 1.6)
        case ..<8.2: return Pattern.level(.needs, t - winks.first)
        default: return ease((t - 8.25) / 0.35)
        }
    }

    static func real(_ t: Double) -> Double { t < 5.6 ? Pattern.level(.working, t) : t < 7.1 ? Pattern.level(.needs, t - 5.8) : 0 }

    var level: Double {
        switch phase {
        case .film: Self.film(t)
        case .real: Self.real(since)
        case .connect: 0.35
        case .done: model.mood == .idle ? 0.35 : Pattern.level(model.mood, Light.now - model.moodStart)
        }
    }

    private var goal: (em: Double, y: Double, keys: Double) {
        switch phase {
        case .film: t < 3.25 ? (120, 0.55, 0) : t < 4.8 ? (178, 0.57, 0) : (88, 0.38, 1)
        case .real: (88, 0.38, 1)
        case .connect, .done: (124, 0.54, 0)
        }
    }

    var eyes: Eyes {
        func turn(_ a: Eyes, _ b: Eyes, _ x: Double) -> Eyes { Eyes.blink(a, b, x / Eyes.turn) }
        switch phase {
        case .film:
            switch t {
            case ..<3.3: return turn(.at(.idle, t), .at(.working, t - 0.5), t - 0.45)
            case ..<5:
                // The slow one, for the name.
                var e = turn(.at(.working, t - 0.5), Eyes(), t - 3.3)
                if t > 3.7 { e.right = 1 - ease(1 - abs(t - 4) / 0.24) }
                return e
            case ..<6.7: return .at(.working, t - 5)
            case ..<8.2: return turn(.at(.working, t - 5), .at(.needs, min(1, t - Self.winks.first)), t - 6.6)
            default: return turn(Eyes(), .at(.done, t - 8.2), t - 8.2)
            }
        case .real: return since < 5.4 ? turn(.at(.done, 9), .at(.working, since), since) : turn(.at(.working, since), .at(.needs, min(1, since - 5.8)), since - 5.4)
        case .connect: return .awake(since)
        case .done: return model.connected ? turn(.awake(since), .at(.done, since), since) : .awake(since)
        }
    }

    private func enter(_ p: Phase) {
        phase = p
        since = 0
        switch p {
        case .real:
            model.light.show(Self.real, smooth: model.smooth, demo: true)
            sound.play("real")
        case .connect:
            model.light.show(nil)
            if model.connected { enter(.done) }
        case .done:
            model.demo = false
            sound.play("bloom")
            waves.append((clock, 1))
        case .film: break
        }
    }

    func connect() { model.connect(); if model.connected { enter(.done) } }
    func later() { enter(.done) }

    func step(_ now: Date) {
        advance(before.map { min(0.05, max(0, now.timeIntervalSince($0))) } ?? 0)
        before = now
    }

    func advance(_ dt: Double) {
        let was = phase == .film ? t : since
        clock += dt
        since += dt
        waves.removeAll { clock - $0.at > 2.5 }
        func passed(_ x: Double) -> Bool { was < x && was + dt >= x }
        if phase == .film {
            t += dt
            for (at, power) in [(3.4, 1.0), (5.55, 0.35), (Self.winks.first, 0.6), (Self.winks.first + Self.winks.gap, 0.6), (8.3, 1)] where passed(at) { waves.append((clock, power)) }
            if t >= Self.length { enter(.real) }
        } else {
            if phase == .real {
                if !calm { for x in [5.8, 6.08] where passed(x) { waves.append((clock, 0.5)) } }
                if since >= Self.realLength { enter(.connect) }
            }
        }
        let g = goal, k = calm ? 1 : 1 - exp(-dt * 5)
        pose = (mix(pose.em, g.em, k), mix(pose.y, g.y, k), mix(pose.keys, g.keys, k))
    }

    var words: (title: String, detail: String?, age: Double, fade: Double)? {
        switch phase {
        case .film:
            guard let c = Self.cues.first(where: { t >= $0.0 && t <= $0.1 }) else { return nil }
            return (c.2, nil, t - c.0, ease((c.1 - t) / 0.22))
        case .real:
            guard model.light.available else { return ("Now look up.", "The eyes in your menu bar do the same.", since, ease((Self.realLength - since) / 0.3)) }
            return since < 5.5 ? ("Now look down.", "That’s your real Caps Lock light.", since - 0.2, ease((5.5 - since) / 0.25)) : ("Did you see that wink?", nil, since - 5.7, ease((Self.realLength - since) / 0.3))
        case .connect: return ("Let it see Claude.", model.problem ?? "This adds a few lines to Claude Code’s settings and keeps a backup.\nYour prompts and answers are never stored or sent anywhere.", since, 1)
        case .done: return model.connected ? ("You’re all set.", "Give Claude something to do, then look at your keyboard.", since, 1) : ("Ready when you are.", "Click the eyes in your menu bar to connect Claude Code later.", since, 1)
        }
    }
}

@MainActor
final class Sound {
    private var players: [String: AVAudioPlayer] = [:]
    var on = true { didSet { players.values.forEach { $0.volume = on ? 1 : 0 } } }

    init() {
        for n in ["film", "real", "bloom"] {
            guard let u = Bundle.main.url(forResource: n, withExtension: "m4a"), let p = try? AVAudioPlayer(contentsOf: u) else { continue }
            p.prepareToPlay()
            players[n] = p
        }
    }

    func play(_ n: String) {
        guard let p = players[n] else { return }
        p.volume = on ? 1 : 0
        p.currentTime = 0
        p.play()
    }

    func fade() { players.values.forEach { $0.setVolume(0, fadeDuration: 0.3) } }
    func quiet() { players.values.forEach { $0.stop() } }
}

struct Welcome: View {
    @ObservedObject var model: Model
    let show: Show, finish: () -> Void

    var body: some View {
        TimelineView(.animation) { line in
            let _ = show.step(line.date), sound = show.sound.on
            Scene(show: show, clock: show.clock)
                .overlay(alignment: .top) { title.padding(.top, 54) }
                .overlay(alignment: .bottom) { buttons.padding(.bottom, 30) }
                .overlay(alignment: .topTrailing) {
                    HStack(spacing: 18) {
                        Button { show.sound.on.toggle() } label: { Image(systemName: sound ? "speaker.wave.2.fill" : "speaker.slash.fill").frame(width: 24, height: 24).contentShape(.rect) }
                            .accessibilityLabel(sound ? "Turn sound off" : "Turn sound on")
                        if show.phase == .film || show.phase == .real { Button("Skip") { show.skip() }.keyboardShortcut(.cancelAction) }
                    }
                    .buttonStyle(.plain).font(.system(size: 14, weight: .medium)).foregroundStyle(.white.opacity(0.8)).padding(.horizontal, 20).padding(.top, 14)
                }
        }
        .frame(width: 960, height: 600)
        .environment(\.colorScheme, .dark)
        .ignoresSafeArea()
    }

    @ViewBuilder private var buttons: some View {
        switch show.phase {
        case .connect:
            VStack(spacing: 12) {
                Button("Connect Claude Code") { show.connect() }.buttonStyle(Pill(big: true)).keyboardShortcut(.defaultAction)
                Button("Not now") { show.later() }.buttonStyle(.plain).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.7))
            }
        case .done: Button("Start using WinkClaude", action: finish).buttonStyle(Pill(big: true)).keyboardShortcut(.defaultAction)
        default: EmptyView()
        }
    }

    @ViewBuilder private var title: some View {
        if let w = show.words {
            VStack(spacing: 12) {
                HStack(spacing: 13) {
                    ForEach(Array(w.title.split(separator: " ").enumerated()), id: \.offset) { i, s in
                        let k = out((w.age - Double(i) * 0.06) / 0.45)
                        Text(s).opacity(k * w.fade).offset(y: (1 - k) * 24 - (1 - w.fade) * 12)
                    }
                }
                .font(.system(size: 50, weight: .bold)).tracking(-1.4)
                if let d = w.detail {
                    Text(d).font(.system(size: 17)).lineSpacing(4).multilineTextAlignment(.center).foregroundStyle(.white.opacity(0.8)).opacity(out((w.age - 0.15) / 0.45) * w.fade)
                }
            }
            .foregroundStyle(.white)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel([w.title, w.detail].compactMap { $0 }.joined(separator: " "))
        }
    }
}

/// Two eyes in the dark, and the keyboard they are talking about.
private struct Scene: View {
    let show: Show
    /// Show is a reference, so without a changing value SwiftUI would never redraw.
    let clock: Double

    private struct Key { let x: Double, y: Double, w: Double, h: Double, label: String }
    private static let wide = 14.5, tall = 5.6
    private static let light = CGPoint(x: 0.3, y: 2.9)
    private static let keys: [Key] = {
        var k: [Key] = []
        func row(_ y: Double, _ h: Double, _ parts: [(String, Double)]) { var x = 0.0; for (l, w) in parts { k.append(Key(x: x, y: y, w: w, h: h, label: l)); x += w } }
        func each(_ s: String) -> [(String, Double)] { s.map { (String($0), 1) } }
        row(0, 0.6, [("esc", 1.5)] + (1...12).map { ("F\($0)", 1) } + [("", 1)])
        row(0.6, 1, each("`1234567890-=") + [("⌫", 1.5)])
        row(1.6, 1, [("⇥", 1.5)] + each("QWERTYUIOP[]\\"))
        row(2.6, 1, [("", 1.75)] + each("ASDFGHJKL;'") + [("return", 1.75)])
        row(3.6, 1, [("⇧", 2.25)] + each("ZXCVBNM,./") + [("⇧", 2.25)])
        row(4.6, 1, [("fn", 1), ("⌃", 1), ("⌥", 1), ("⌘", 1.25), ("", 5), ("⌘", 1.25), ("⌥", 1), ("◀", 1), ("▲", 1), ("▶", 1)])
        return k
    }()

    var body: some View {
        Canvas { g, s in
            let level = show.level, pose = show.pose, start = show.phase == .film ? ease(show.t / 0.5) : 1
            g.fill(Path(CGRect(origin: .zero, size: s)), with: .linearGradient(Gradient(colors: [rgb(0x24272C, 0, 0), rgb(0x0E0F11, 0, 0)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: s.height)))
            if pose.keys > 0.01 { keyboard(g, s, level, pose.keys) }
            var f = g
            f.opacity = start
            f.fill(Path(show.eyes.path).applying(CGAffineTransform(translationX: s.width / 2, y: s.height * pose.y).scaledBy(x: pose.em, y: pose.em)), with: .color(Color(white: 0.97)))
        }
        .accessibilityHidden(true)
    }

    private func keyboard(_ base: GraphicsContext, _ s: CGSize, _ level: Double, _ shown: Double) {
        var g = base
        g.opacity = shown
        let unit = s.width * 0.8 / Self.wide, left = (s.width - unit * Self.wide) / 2, top = s.height * 0.56 + (1 - shown) * 90
        func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: left + x * unit, y: top + y * unit) }
        for key in Self.keys {
            let p = at(key.x, key.y), r = CGRect(x: p.x, y: p.y, width: key.w * unit, height: key.h * unit).insetBy(dx: unit * 0.05, dy: unit * 0.05)
            let d = hypot(key.x + key.w / 2 - Self.light.x, (key.y + key.h / 2 - Self.light.y) * 1.2)
            var lit = 0.0
            for w in show.waves {
                let e = clock - w.at, q = (d - e * 11) / 1.5
                lit += w.power * exp(-q * q) * (1 - clamp(e / 1.9))
            }
            lit = clamp(lit)
            let shape = Path(roundedRect: r, cornerRadius: unit * 0.15)
            g.fill(shape, with: .color(rgb(0x2B2E33, 0x7C818A, lit * 0.8)))
            g.stroke(shape, with: .color(.white.opacity(0.07 + 0.25 * lit)), lineWidth: 1)
            if !key.label.isEmpty {
                g.draw(Text(key.label).font(.system(size: unit * (key.label.count > 1 ? 0.2 : 0.3), weight: .medium)).foregroundStyle(.white.opacity(0.4 + 0.5 * lit)), at: CGPoint(x: r.midX, y: r.midY))
            }
        }
        g.draw(Text("caps lock").font(.system(size: unit * 0.2, weight: .medium)).foregroundStyle(.white.opacity(0.75)), at: at(0.95, 3.28))
        // The one bit of colour, because the real light is green.
        let c = at(Self.light.x, Self.light.y), dot = unit * 0.095, halo = unit * 0.3
        g.clip(to: Path(roundedRect: CGRect(origin: at(0.05, 2.65), size: CGSize(width: unit * 1.65, height: unit * 0.9)), cornerRadius: unit * 0.15))
        g.fill(Path(ellipseIn: CGRect(x: c.x - halo, y: c.y - halo, width: halo * 2, height: halo * 2)), with: .radialGradient(Gradient(colors: [Color(red: 0.36, green: 0.94, blue: 0.62).opacity(0.45 * level), .clear]), center: c, startRadius: 0, endRadius: halo))
        g.fill(Path(ellipseIn: CGRect(x: c.x - dot, y: c.y - dot, width: dot * 2, height: dot * 2)), with: .color(rgb(0x4A4E55, 0xC9FFE0, level)))
    }
}
