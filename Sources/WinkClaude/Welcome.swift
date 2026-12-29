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
    private(set) var zoom = 1.0
    private(set) var waves: [(at: Double, power: Double)] = []
    let sound = Sound(), model: Model
    private let calm: Bool
    private var before: Date?, realStart = 0.0

    init(model: Model, calm: Bool = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion) {
        self.model = model
        self.calm = calm
        model.demo = true
        model.light.show(nil)
        if calm { enter(.real) } else { zoom = 9; sound.play("film") }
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
            zoom = t < 3.4 ? exp(mix(log(9), 0, ease((t - 1.75) / 1.55))) : mix(1, 1.05, ease((t - 3.4) / 6))
            if t >= Self.length { enter(.real) }
        } else {
            zoom = calm ? 0.84 : mix(zoom, phase == .real ? 1.3 : 0.84, 1 - exp(-dt * 2.4))
            if phase == .real {
                if !calm { for x in [5.8, 6.08] where passed(x) { waves.append((clock, 0.5)) } }
                if since >= Self.realLength { enter(.connect) }
            }
        }
    }

    var words: (title: String, detail: String?, age: Double, fade: Double)? {
        switch phase {
        case .film:
            guard let c = Self.cues.first(where: { t >= $0.0 && t <= $0.1 }) else { return nil }
            return (c.2, nil, t - c.0, ease((c.1 - t) / 0.22))
        case .real:
            guard model.light.available else { return ("Now look up.", "The key in your menu bar does the same.", since, ease((Self.realLength - since) / 0.3)) }
            return since < 5.5 ? ("Now look down.", "That’s your real Caps Lock light.", since - 0.2, ease((5.5 - since) / 0.25)) : ("Did you see that wink?", nil, since - 5.7, ease((Self.realLength - since) / 0.3))
        case .connect: return ("Let it see Claude.", model.problem ?? "This adds a few lines to Claude Code’s settings and keeps a backup.\nYour prompts and answers are never stored or sent anywhere.", since, 1)
        case .done: return model.connected ? ("You’re all set.", "Give Claude something to do, then look at your keyboard.", since, 1) : ("Ready when you are.", "Click the key in your menu bar to connect Claude Code later.", since, 1)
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
                .overlay(alignment: .top) { title.padding(.top, 62) }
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

/// A keyboard in the dark, with one light on it.
private struct Scene: View {
    let show: Show
    /// Show is a reference, so without a changing value SwiftUI would never redraw.
    let clock: Double

    private struct Key { let x: Double, y: Double, w: Double, h: Double, label: String }
    private static let wide = 14.5, tall = 5.6
    private static let caps = Key(x: 0, y: 2.6, w: 1.75, h: 1, label: "")
    private static let eye = CGPoint(x: 0.3, y: 2.9)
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
            let level = show.level, z = show.zoom, unit = s.width * 0.8 / Self.wide * z
            g.fill(Path(CGRect(origin: .zero, size: s)), with: .linearGradient(Gradient(colors: [rgb(0x050908, 0x0B1F17, level * 0.7), rgb(0x0A1210, 0x0E2C20, level * 0.7)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: s.height)))
            let k = clamp(log(z) / log(9)), low = ease((z - 1.06) / 0.2), look = CGPoint(x: mix(Self.wide / 2, Self.eye.x, ease(k * 1.5)), y: mix(Self.tall / 2, Self.eye.y, ease(k * 1.5)))
            let mid = CGPoint(x: s.width / 2, y: s.height * mix(mix(0.57, 0.6, ease((z - 0.84) / 0.16)), mix(0.71, 0.6, ease(k * 1.4)), low))
            func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: mid.x + (x - look.x) * unit, y: mid.y + (y - look.y) * unit) }
            let glow = Color(.sRGB, red: 0.365, green: 1, blue: 0.627), eye = at(Self.eye.x, Self.eye.y)

            let a = at(-0.35, -0.35), b = at(Self.wide + 0.35, Self.tall + 0.35), deck = CGRect(x: a.x, y: a.y, width: b.x - a.x, height: b.y - a.y)
            g.fill(Path(roundedRect: deck, cornerRadius: unit * 0.4), with: .color(rgb(0x0C1312, 0x10231B, level * 0.6)))
            g.stroke(Path(roundedRect: deck, cornerRadius: unit * 0.4), with: .color(.white.opacity(0.07)), lineWidth: 1)

            for key in Self.keys {
                let p = at(key.x, key.y), r = CGRect(x: p.x, y: p.y, width: key.w * unit, height: key.h * unit).insetBy(dx: unit * 0.05, dy: unit * 0.05)
                guard r.maxX > 0, r.minX < s.width, r.maxY > 0, r.minY < s.height else { continue }
                let d = hypot(key.x + key.w / 2 - Self.eye.x, (key.y + key.h / 2 - Self.eye.y) * 1.2)
                var lit = level * 0.5 * exp(-d * d / 5)
                for w in show.waves {
                    let e = clock - w.at, q = (d - e * 11) / 1.5
                    lit += w.power * exp(-q * q) * (1 - clamp(e / 1.9))
                }
                lit = clamp(lit)
                let shape = Path(roundedRect: r, cornerRadius: unit * 0.13)
                g.fill(shape, with: .linearGradient(Gradient(colors: [rgb(0x1E2826, 0x2F8F63, lit), rgb(0x151D1B, 0x1B5E41, lit)]), startPoint: r.origin, endPoint: CGPoint(x: r.minX, y: r.maxY)))
                g.stroke(shape, with: .color(.white.opacity(0.06 + 0.3 * lit)), lineWidth: 1)
                if !key.label.isEmpty {
                    g.draw(Text(key.label).font(.system(size: unit * (key.label.count > 1 ? 0.2 : 0.3), weight: .medium)).foregroundStyle(.white.opacity(0.32 + 0.6 * lit)), at: CGPoint(x: r.midX, y: r.midY))
                }
            }
            let c = at(Self.caps.x + 0.95, Self.caps.y + 0.68)
            g.draw(Text("caps lock").font(.system(size: unit * 0.2, weight: .medium)).foregroundStyle(.white.opacity(0.4 + 0.5 * level)), at: c)

            // In the close-up the light is an eye, so it winks hello.
            let shut = show.phase == .film ? max(1 - abs(show.t - 1.12) / 0.15, 0) : 0, size = unit * 0.085 * mix(1.5, 1, k)
            let halo = unit * (1.1 + 1.6 * level) * mix(1.3, 0.55, k)
            var h = g
            h.blendMode = .plusLighter
            h.fill(Path(ellipseIn: CGRect(x: eye.x - halo, y: eye.y - halo, width: halo * 2, height: halo * 2)), with: .radialGradient(Gradient(colors: [glow.opacity(0.75 * level), glow.opacity(0.18 * level), glow.opacity(0)]), center: eye, startRadius: 0, endRadius: halo))
            let tall = size * mix(1, 0.12, ease(shut))
            g.fill(Path(ellipseIn: CGRect(x: eye.x - size, y: eye.y - tall, width: size * 2, height: tall * 2)), with: .color(rgb(0x2A3A34, 0xD8FFE8, level)))
            let shade = 230.0, dark = rgb(0x050908, 0x0A1B14, level)
            g.fill(Path(CGRect(x: 0, y: 0, width: s.width, height: shade)), with: .linearGradient(Gradient(colors: [dark.opacity(0.92 * low), dark.opacity(0.8 * low), dark.opacity(0)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: shade)))
        }
        .accessibilityHidden(true)
    }
}
