import SwiftUI
import WinkCore

enum Tint {
    static let light = dynamic(0x0B9A54, 0x5DFFA0), needs = dynamic(0xC96A00, 0xFFB547), failed = dynamic(0xD0342C, 0xFF7A70)
    static func of(_ m: Mood) -> Color { switch m { case .needs: needs; case .failed: failed; case .idle: .secondary.opacity(0.6); default: light } }
    static func button(_ m: Mood) -> Color { m == .needs ? Color(red: 1, green: 0.71, blue: 0.28) : Color(red: 1, green: 0.52, blue: 0.48) }
    private static func dynamic(_ l: Int, _ d: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { a in
            let v = a.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? d : l
            return NSColor(srgbRed: Double(v >> 16) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255, alpha: 1)
        })
    }
}

struct Panel: View {
    @ObservedObject var model: Model
    let intro: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            if model.settingsOpen { bar } else { hero }
            if let p = model.problem { Text(p).font(.system(size: 12)).foregroundStyle(Tint.failed).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true) }
            if model.settingsOpen { settings } else { home }
        }
        .padding(14)
        .frame(width: 340)
    }

    private var bar: some View {
        HStack(spacing: 8) {
            Button { model.settingsOpen = false } label: { Image(systemName: "chevron.left").font(.system(size: 13, weight: .semibold)) }.buttonStyle(Round()).accessibilityLabel("Back")
            Text("Settings").font(.system(size: 15, weight: .semibold))
            Spacer()
        }
        .frame(height: 36)
    }

    // MARK: Now

    private var live: [Board.Session] { model.board.sessions.filter { $0.mood != .idle }.sorted { ($0.mood.rawValue, $0.since) > ($1.mood.rawValue, $1.since) } }
    private var resting: [Board.Session] { model.board.sessions.filter { $0.mood == .idle }.sorted { $0.last > $1.last } }

    private var hero: some View {
        HStack(spacing: 13) {
            Key(mood: model.mood, start: model.moodStart).frame(width: 66, height: 50)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.summary).font(.system(size: 17, weight: .semibold)).lineLimit(1)
                Text(line).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            Button { model.settingsOpen = true } label: { Image(systemName: "gearshape.fill").font(.system(size: 13)) }.buttonStyle(Round()).accessibilityLabel("Settings")
        }
    }

    private var line: String {
        if !model.connected { return "Not connected yet" }
        if !model.on { return "Caps Lock light is off" }
        if model.board.mood != .idle, model.board.mood != .done, model.mood < model.board.mood { return "This signal is off in Settings" }
        return switch model.board.mood {
        case .needs: "Winking until you answer"
        case .working: "Breathing on your Caps Lock key"
        case .failed: "Open the session to see why"
        case .done: "Ready for what’s next"
        case .idle: model.board.sessions.isEmpty ? "Start Claude Code in any terminal" : "Nothing needs you"
        }
    }

    @ViewBuilder private var home: some View {
        if !model.connected {
            VStack(spacing: 10) {
                Text("Connect Claude Code so the light knows when it’s working.").font(.system(size: 13)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                Button("Connect Claude Code") { model.connect() }.buttonStyle(Pill())
            }
            .padding(.vertical, 14).padding(.horizontal, 12).frame(maxWidth: .infinity).background(.primary.opacity(0.06), in: .rect(cornerRadius: 13))
        }
        TimelineView(.periodic(from: .now, by: 1)) { t in
            VStack(spacing: 8) {
                let cards = VStack(spacing: 8) { ForEach(live) { s in Card(session: s, now: t.date) { model.open(s) } } }
                if live.count > 5 { ScrollView { cards }.frame(height: 330) } else if !live.isEmpty { cards }
                if !resting.isEmpty { rest(t.date) }
            }
        }
    }

    private func rest(_ now: Date) -> some View {
        let open = model.showsResting || live.isEmpty
        return VStack(spacing: 0) {
            Button { model.showsResting.toggle() } label: {
                HStack(spacing: 6) {
                    Text(resting.count == 1 ? "1 resting session" : "\(resting.count) resting sessions").font(.system(size: 12, weight: .medium))
                    Spacer()
                    if !live.isEmpty { Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).rotationEffect(.degrees(open ? 90 : 0)) }
                }
                .foregroundStyle(.secondary).padding(.horizontal, 6).frame(height: 28).contentShape(.rect)
            }
            .buttonStyle(.plain).disabled(live.isEmpty)
            if open {
                let rows = VStack(spacing: 0) { ForEach(resting) { s in Rest(session: s, now: now) { model.open(s) } } }
                if resting.count > 6 { ScrollView { rows }.frame(height: 234) } else { rows }
            }
        }
    }

    /// A session with something going on.
    private struct Card: View {
        let session: Board.Session, now: Date, open: () -> Void

        var body: some View {
            let loud = session.mood == .needs || session.mood == .failed, tint = Tint.of(session.mood)
            Button(action: open) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(session.title).font(.system(size: 13.5, weight: .semibold)).lineLimit(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 5) {
                            Text(session.doing).foregroundStyle(tint).fontWeight(.medium).lineLimit(1).truncationMode(.middle).layoutPriority(1)
                            if session.title != session.project { Text("· \(session.project)").foregroundStyle(.secondary).lineLimit(1) }
                        }
                        .font(.system(size: 12))
                    }
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 5) {
                        Text(time).font(.system(size: 12, weight: .medium)).monospacedDigit().foregroundStyle(.secondary)
                        if loud { Text(session.mood == .needs ? "Answer" : "Open").font(.system(size: 11, weight: .semibold)).foregroundStyle(.black.opacity(0.85)).padding(.horizontal, 9).frame(height: 20).background(Tint.button(session.mood), in: .capsule) }
                    }
                }
                .padding(.leading, 15).padding(.trailing, 12).padding(.vertical, 11)
                .background(alignment: .leading) { Capsule().fill(tint).frame(width: 3).padding(.vertical, 11).padding(.leading, 5) }
                .contentShape(.rect)
            }
            .buttonStyle(Tile(tint: loud ? tint : nil))
            .help(session.cwd)
            .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
            .accessibilityLabel("\(session.title), \(session.doing), \(session.project), \(time)")
        }

        private var time: String { span(now.timeIntervalSince(session.mood == .working ? session.turn ?? session.since : session.since), exact: true) }
    }

    private struct Rest: View {
        let session: Board.Session, now: Date, open: () -> Void

        var body: some View {
            Button(action: open) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(session.title).font(.system(size: 12.5)).lineLimit(1)
                        if session.title != session.project { Text(session.project).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1) }
                    }
                    Spacer(minLength: 4)
                    Text(ago).font(.system(size: 11)).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 6).frame(height: 39).contentShape(.rect)
            }
            .buttonStyle(Tile(quiet: true)).help(session.cwd)
            .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
            .accessibilityLabel("\(session.title), resting, \(session.project), \(ago)")
        }

        private var ago: String { let s = now.timeIntervalSince(session.last); return s < 60 ? "just now" : span(s) + " ago" }
    }

    // MARK: Settings

    private var settings: some View {
        VStack(spacing: 10) {
            card {
                signal(.working, "Claude is working", "Breathes softly")
                Divider()
                signal(.needs, "Claude needs you", "Winks twice until you answer")
                Divider()
                signal(.done, "Claude has finished", "One long glow")
                Divider()
                signal(.failed, "Something went wrong", "One long, two short")
            }
            card {
                line("Caps Lock light", model.light.available ? "⌃⌥L turns it on and off anywhere" : "This Mac’s keyboard light isn’t available. The menu bar shows the same signals.") { toggle("Caps Lock light", \.on) }
                if model.light.available {
                    Divider()
                    line("Soft breathing", "Turn off for a simple blink") { toggle("Soft breathing", \.smooth) }
                }
                Divider()
                line("Keep Mac awake", "Only while Claude is working and the lid is open") { toggle("Keep Mac awake", \.staysAwake) }
                Divider()
                line("Open at login", nil) { toggle("Open at login", \.opensAtLogin) }
            }
            card {
                line("Claude Code", model.connected ? "Connected" : "Not connected") {
                    Button(model.connected ? "Disconnect" : "Connect") { model.connected ? model.disconnect() : model.connect() }.controlSize(.small)
                }
            }
            card {
                line("Update automatically", "Checks GitHub once a day") { toggle("Update automatically", \.updatesItself) }
                Divider()
                UpdateRow(updater: model.updater)
            }
            HStack {
                Button("Watch intro", action: intro)
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
            .buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).padding(.horizontal, 4).padding(.top, 2)
        }
    }

    private func signal(_ m: Mood, _ title: String, _ note: String) -> some View {
        line(title, note) {
            Toggle(title, isOn: Binding(get: { model.signals.contains(m) }, set: { if $0 { model.signals.insert(m) } else { model.signals.remove(m) } }))
                .labelsHidden().toggleStyle(.switch).controlSize(.small).tint(Tint.light)
        }
    }

    private func toggle(_ name: String, _ k: ReferenceWritableKeyPath<Model, Bool>) -> some View {
        Toggle(name, isOn: Binding(get: { model[keyPath: k] }, set: { model[keyPath: k] = $0 })).labelsHidden().toggleStyle(.switch).controlSize(.small).tint(Tint.light)
    }

    private func card(@ViewBuilder _ c: () -> some View) -> some View {
        VStack(spacing: 0, content: c).padding(.horizontal, 12).background(.primary.opacity(0.06), in: .rect(cornerRadius: 13))
    }

    private func line(_ title: String, _ note: String?, @ViewBuilder _ end: () -> some View) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13))
                if let note { Text(note).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer()
            end()
        }
        .padding(.vertical, 7).frame(minHeight: 40)
    }
}

private struct UpdateRow: View {
    @ObservedObject var updater: Updater

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text("Version \(updater.version)").font(.system(size: 13))
                if let note { Text(note).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer()
            if case .ready = updater.state { Button("Update") { updater.install() }.controlSize(.small) } else {
                Button("Check") { updater.check() }.controlSize(.small).disabled(updater.state == .checking)
            }
        }
        .padding(.vertical, 7).frame(minHeight: 40)
    }

    private var note: String? {
        switch updater.state {
        case .idle: nil
        case .checking: "Checking…"
        case .current: "You have the newest version"
        case .ready(let v): "Version \(v) is ready"
        case .failed(let why): why
        }
    }
}

/// The key the light lives on, doing what the real one is doing.
private struct Key: View {
    let mood: Mood, start: Double
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: mood == .idle || calm)) { _ in
            let l = mood == .idle ? 0 : calm ? 1 : Pattern.level(mood, Light.now - start), glow = Color(red: 0.365, green: 1, blue: 0.627)
            let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
            ZStack(alignment: .topLeading) {
                shape.fill(LinearGradient(colors: [Color(red: 0.15, green: 0.2, blue: 0.19), Color(red: 0.08, green: 0.11, blue: 0.1)], startPoint: .top, endPoint: .bottom))
                RadialGradient(colors: [glow.opacity(0.75), glow.opacity(0.18), glow.opacity(0)], center: UnitPoint(x: 0.2, y: 0.27), startRadius: 0, endRadius: 48).opacity(l).clipShape(shape)
                Circle().fill(Color(red: 0.24, green: 0.32, blue: 0.29)).overlay(Circle().fill(Color(red: 0.85, green: 1, blue: 0.91)).opacity(l)).frame(width: 7, height: 7).offset(x: 10, y: 10)
                Text("caps lock").font(.system(size: 9, weight: .medium)).foregroundStyle(.white.opacity(0.5 + 0.4 * l)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing).padding(8)
                shape.strokeBorder(.white.opacity(0.13 + 0.2 * l), lineWidth: 1)
            }
            .shadow(color: glow.opacity(0.45 * l), radius: 9)
        }
        .accessibilityHidden(true)
    }
}

private func span(_ s: Double, exact: Bool = false) -> String {
    let s = max(0, Int(s))
    if s < 60 { return "\(s)s" }
    if s < 3600 { return "\(s / 60)m" }
    if s < 86400 { return exact ? "\(s / 3600)h \(s / 60 % 60)m" : "\(s / 3600)h" }
    return "\(s / 86400)d"
}

private struct Tile: ButtonStyle {
    var tint: Color?, quiet = false

    func makeBody(configuration c: Configuration) -> some View { Face(style: self, pressed: c.isPressed, label: c.label) }

    private struct Face<L: View>: View {
        let style: Tile, pressed: Bool, label: L
        let over = State(initialValue: false)

        var body: some View {
            let lift = pressed ? 0.09 : over.wrappedValue ? 0.05 : 0
            label.background((style.tint ?? .primary).opacity((style.quiet ? 0 : style.tint == nil ? 0.06 : 0.13) + lift), in: .rect(cornerRadius: style.quiet ? 8 : 13)).onHover { over.wrappedValue = $0 }
        }
    }
}

struct Round: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        c.label.foregroundStyle(.secondary).frame(width: 28, height: 28).background(.primary.opacity(c.isPressed ? 0.14 : 0.07), in: .circle).contentShape(.circle)
    }
}

struct Pill: ButtonStyle {
    var big = false
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.system(size: big ? 16 : 13, weight: .semibold)).foregroundStyle(Color(red: 0.01, green: 0.16, blue: 0.09)).padding(.horizontal, big ? 28 : 18).frame(height: big ? 48 : 32)
            .background(Color(red: 0.365, green: 1, blue: 0.627), in: .capsule).scaleEffect(c.isPressed ? 0.97 : 1)
    }
}
