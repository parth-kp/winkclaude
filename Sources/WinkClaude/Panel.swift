import SwiftUI
import WinkCore

/// One colour for each state. The words beside it always say the same thing.
enum Tint {
    static func of(_ m: Mood) -> Color { switch m { case .needs: needs; case .working: working; case .done: done; case .failed: failed; case .idle: .secondary } }
    private static let needs = shade(0xB85300, 0xFF9F0A), working = shade(0x0A60C2, 0x4DA3FF), done = shade(0x1B7A36, 0x32D35B), failed = shade(0xC42B22, 0xFF6961)
    private static func shade(_ l: Int, _ d: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { a in
            let v = a.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? d : l
            return NSColor(srgbRed: Double(v >> 16) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255, alpha: 1)
        })
    }
}

/// "Finished · twining", with the first part in its colour.
struct Status: View {
    let session: Board.Session
    var time: String?

    var body: some View {
        let rest = [session.title == session.project ? nil : session.project, time].compactMap { $0 }
        (Text(session.doing).foregroundStyle(Tint.of(session.mood)).fontWeight(session.mood == .idle ? .regular : .medium) + Text(rest.map { " · " + $0 }.joined()).foregroundStyle(.secondary))
    }
}

struct Panel: View {
    @ObservedObject var model: Model
    let intro: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            if model.settingsOpen { settings } else { TimelineView(.periodic(from: .now, by: 1)) { t in home(t.date) } }
        }
        .padding(14)
        .frame(width: 340)
    }

    // MARK: Now

    private var live: [Board.Session] { model.board.sessions.filter { $0.mood != .idle }.sorted { ($0.mood.rawValue, $0.since) > ($1.mood.rawValue, $1.since) } }
    private var resting: [Board.Session] { model.board.sessions.filter { $0.mood == .idle }.sorted { $0.last > $1.last } }

    /// The one session the big words are about, if there is one.
    private var lead: Board.Session? {
        guard let s = live.first, s.mood != .working, model.board.count(s.mood) == 1 else { return nil }
        return s
    }

    @ViewBuilder private func home(_ now: Date) -> some View {
        let lead = lead, rest = live.filter { $0.id != lead?.id }, unread = rest.filter(\.unread), rows = rest.filter { !$0.unread }
        VStack(spacing: 0) {
            Face(em: 66) { model.connected ? model.eyes() : .awake(Light.now) }.frame(height: 116)
            Text(title).font(.system(size: 23, weight: .semibold)).tracking(-0.4).lineLimit(2).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            Group { if let s = lead, model.connected { Status(session: s, time: span(now.timeIntervalSince(s.since))) } else { Text(note).foregroundStyle(.secondary) } }.font(.system(size: 13)).multilineTextAlignment(.center).lineLimit(2).fixedSize(horizontal: false, vertical: true).padding(.top, 5)
            if !model.connected { Button("Connect Claude Code") { model.connect() }.buttonStyle(Pill(wide: true)).padding(.top, 18) } else if let s = lead ?? (model.board.mood == .needs ? live.first : nil) {
                Button("Open session") { model.open(s) }.buttonStyle(Pill(wide: true)).padding(.top, 18).keyboardShortcut(.defaultAction)
            }
            trouble.padding(.top, 10)
        }
        .padding(.horizontal, 8).padding(.bottom, 14)
        VStack(spacing: 0) {
            if !unread.isEmpty {
                HStack {
                    Text("\(unread.count) to read").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                    Spacer()
                    Button("Mark as read") { model.seen(Set(unread.map(\.id))) }.buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 10).frame(height: 30)
                list(unread, now)
                if !rows.isEmpty { Text("Still going").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10).frame(height: 30) }
            }
            list(rows, now)
            if !resting.isEmpty { self.rest(now, alone: rest.isEmpty && lead == nil) }
        }
        foot
    }

    @ViewBuilder private func list(_ all: [Board.Session], _ now: Date) -> some View {
        let rows = VStack(spacing: 0) { ForEach(all) { s in Row(session: s, now: now) { model.open(s) } } }
        if all.count > 4 { ScrollView { rows }.frame(height: 220) } else { rows }
    }

    @ViewBuilder private var trouble: some View {
        if let p = model.problem { Text(p).font(.system(size: 12)).foregroundStyle(.red).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true) }
    }

    private var title: String {
        guard model.connected else { return "Hello there" }
        guard let s = lead else { return model.summary }
        return switch s.mood { case .needs: "\(s.title) needs you"; case .failed: "\(s.title) hit a problem"; default: "\(s.title) is done" }
    }

    private var note: String {
        guard model.connected else { return "Connect Claude Code, and these eyes will tell you how it’s doing." }
        switch model.board.mood {
        case .needs: return "Winking until you answer"
        case .working: return "Nothing needs you right now"
        case .failed: return "Open a session to see why"
        case .done: return "Ready for what’s next"
        case .idle: return model.board.sessions.isEmpty ? "Start Claude Code in any terminal" : "Nothing is running"
        }
    }

    private func rest(_ now: Date, alone: Bool) -> some View {
        let open = model.showsResting || alone
        return VStack(spacing: 0) {
            Button { model.showsResting.toggle() } label: {
                HStack(spacing: 6) {
                    Text(resting.count == 1 ? "1 resting session" : "\(resting.count) resting sessions").font(.system(size: 12, weight: .medium))
                    Spacer()
                    if !alone { Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).rotationEffect(.degrees(open ? 90 : 0)) }
                }
                .foregroundStyle(.secondary).padding(.horizontal, 10).frame(height: 32).contentShape(.rect)
            }
            .buttonStyle(.plain).disabled(alone)
            if open {
                let rows = VStack(spacing: 0) { ForEach(resting) { s in Row(session: s, now: now) { model.open(s) } } }
                if resting.count > 4 { ScrollView { rows }.frame(height: 198) } else { rows }
            }
        }
    }

    private var foot: some View {
        HStack {
            if model.light.available {
                Button { model.on.toggle() } label: {
                    HStack(spacing: 7) { Image(systemName: model.on ? "lightbulb.fill" : "lightbulb.slash"); Text(model.on ? "Light on" : "Light off") }.font(.system(size: 12, weight: .medium)).padding(.horizontal, 12)
                }
                .buttonStyle(Soft()).help("Turn the Caps Lock light on or off, or press ⌃⌥L anywhere")
            }
            Spacer()
            Button { model.settingsOpen = true } label: { Image(systemName: "gearshape.fill").font(.system(size: 13)).frame(width: 32) }.buttonStyle(Soft()).accessibilityLabel("Settings")
        }
        .padding(.top, 8)
    }

    private struct Row: View {
        let session: Board.Session, now: Date, open: () -> Void

        var body: some View {
            Button(action: open) {
                HStack(spacing: 12) {
                    dot.frame(width: 9, height: 9)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(session.title).font(.system(size: 13.5, weight: .medium)).lineLimit(1)
                        Status(session: session).font(.system(size: 12)).lineLimit(1).truncationMode(.middle)
                    }
                    Spacer(minLength: 4)
                    Text(time).font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary)
                }
                .padding(.horizontal, 10).frame(height: 49).contentShape(.rect)
            }
            .buttonStyle(Tile()).help(session.cwd)
            .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
            .accessibilityLabel("\(session.title), \(session.doing)\(session.unread ? ", not read yet" : ""), \(session.project), \(time)")
        }

        @ViewBuilder private var dot: some View {
            if session.mood == .idle { Circle().strokeBorder(.primary.opacity(0.4), lineWidth: 1.5) } else { Circle().fill(Tint.of(session.mood)) }
        }

        private var time: String { span(now.timeIntervalSince(session.mood == .working ? session.turn ?? session.since : session.mood == .idle ? session.last : session.since), exact: session.mood == .working) }
    }

    // MARK: Settings

    private var settings: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button { model.settingsOpen = false } label: { Image(systemName: "chevron.left").font(.system(size: 13, weight: .semibold)).frame(width: 32) }.buttonStyle(Soft()).accessibilityLabel("Back")
                Text("Settings").font(.system(size: 17, weight: .semibold))
                Spacer()
            }
            trouble
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
                signal(.working, "Working", "Breathes softly")
                signal(.needs, "Needs you", "Winks twice")
                signal(.done, "Finished", "One long glow")
                signal(.failed, "Went wrong", "One long, two short")
            }
            HStack(spacing: 8) { ForEach(Theme.allCases, id: \.self) { theme($0) } }
            card {
                if model.light.available {
                    line("Caps Lock light", nil) { toggle("Caps Lock light", \.on) }
                    Divider()
                    line("Soft breathing", nil) { toggle("Soft breathing", \.smooth) }.help("Turn off for a simple blink")
                } else {
                    line("Caps Lock light", "Not available on this Mac. The eyes in the menu bar show the same signals.") { EmptyView() }
                }
                Divider()
                line("Pop-ups", nil) { toggle("Pop-ups", \.popsUp) }.help("A small note under the eyes when Claude finishes or needs you")
                Divider()
                line("Keep Mac awake", nil) { toggle("Keep Mac awake", \.staysAwake) }.help("Only while Claude is working and the lid is open")
                Divider()
                line("Open at login", nil) { toggle("Open at login", \.opensAtLogin) }
                Divider()
                line("Update automatically", nil) { toggle("Update automatically", \.updatesItself) }.help("Checks GitHub once a day")
            }
            card {
                line("Claude Code", model.connected ? "Connected" : "Not connected") {
                    Button(model.connected ? "Disconnect" : "Connect") { model.connected ? model.disconnect() : model.connect() }.controlSize(.small)
                }
                Divider()
                UpdateRow(updater: model.updater)
            }
            HStack {
                Button("Watch intro", action: intro)
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
            .buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).padding(.horizontal, 6).padding(.top, 2)
        }
    }

    private func signal(_ m: Mood, _ title: String, _ note: String) -> some View {
        let on = model.signals.contains(m), loop = m == .done ? 3.0 : 1e9
        return Button { if on { model.signals.remove(m) } else { model.signals.insert(m) } } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Face(em: 21, live: on) { on ? .at(m, Light.now.truncatingRemainder(dividingBy: loop)) : .still(m) }.frame(width: 50, height: 26).opacity(on ? 1 : 0.35)
                    Spacer()
                    Text(on ? "On" : "Off").font(.system(size: 11, weight: .semibold)).foregroundStyle(on ? .primary : .secondary)
                }
                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    Circle().fill(on ? Tint.of(m) : .secondary.opacity(0.5)).frame(width: 7, height: 7)
                    Text(title).font(.system(size: 13.5, weight: .semibold))
                }
                Text(note).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading).frame(height: 88).contentShape(.rect)
        }
        .buttonStyle(Tile(rest: on ? 0.11 : 0.045, radius: 15))
        .accessibilityElement(children: .ignore).accessibilityLabel("\(title). \(note)").accessibilityValue(on ? "On" : "Off").accessibilityAddTraits([.isButton, .isToggle])
    }

    private func theme(_ t: Theme) -> some View {
        let on = model.theme == t
        return Button { model.theme = t } label: {
            VStack(spacing: 5) {
                ZStack {
                    HStack(spacing: 0) {
                        if t != .dark { Color(white: 0.97) }
                        if t != .light { Color(white: 0.16) }
                    }
                    Face(em: 15, live: false) { Eyes() }.foregroundStyle(t == .auto ? AnyShapeStyle(LinearGradient(stops: [.init(color: Color(white: 0.12), location: 0.5), .init(color: .white, location: 0.5)], startPoint: .leading, endPoint: .trailing)) : AnyShapeStyle(Color(white: t == .light ? 0.12 : 1)))
                }
                .frame(height: 40).clipShape(.rect(cornerRadius: 11))
                .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(.primary.opacity(on ? 0.9 : 0.15), lineWidth: on ? 2 : 1) }
                Text(t.rawValue.capitalized).font(.system(size: 11, weight: on ? .semibold : .regular)).foregroundStyle(on ? .primary : .secondary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityLabel("\(t.rawValue.capitalized) theme").accessibilityAddTraits(on ? .isSelected : [])
    }

    private func toggle(_ name: String, _ k: ReferenceWritableKeyPath<Model, Bool>) -> some View {
        Toggle(name, isOn: Binding(get: { model[keyPath: k] }, set: { model[keyPath: k] = $0 })).labelsHidden().toggleStyle(.switch).controlSize(.small).tint(.blue)
    }

    private func card(@ViewBuilder _ c: () -> some View) -> some View {
        VStack(spacing: 0, content: c).padding(.horizontal, 12).background(.primary.opacity(0.055), in: .rect(cornerRadius: 15))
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
        .padding(.vertical, 4).frame(minHeight: 35).contentShape(.rect)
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
        .padding(.vertical, 4).frame(minHeight: 35)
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

/// The eyes, as tall as `em`.
struct Face: View {
    let em: Double
    var live = true
    let eyes: () -> Eyes
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        TimelineView(.animation(minimumInterval: calm ? 1 : 1 / 60, paused: !live)) { _ in
            Outline(em: em, eyes: calm ? settled(eyes()) : eyes()).fill(.foreground)
        }
        .accessibilityHidden(true)
    }

    /// Keeps the look and drops the movement. The wink stays, held.
    private func settled(_ e: Eyes) -> Eyes {
        var s = e
        s.x = 0; s.y = 0
        if live, e.shape == .open, e.tilt == 0 { s.left = 1; s.right = e.right < e.left ? 0 : 1 }
        return s
    }

    private struct Outline: Shape {
        let em: Double, eyes: Eyes
        func path(in r: CGRect) -> Path { Path(eyes.path).applying(CGAffineTransform(translationX: r.midX, y: r.midY).scaledBy(x: em, y: em)) }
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
    var rest = 0.0, radius = 12.0

    func makeBody(configuration c: Configuration) -> some View { Surface(style: self, pressed: c.isPressed, label: c.label) }

    private struct Surface<L: View>: View {
        let style: Tile, pressed: Bool, label: L
        let over = State(initialValue: false)

        var body: some View {
            label.background(.primary.opacity(style.rest + (pressed ? 0.09 : over.wrappedValue ? 0.05 : 0)), in: .rect(cornerRadius: style.radius))
                .scaleEffect(pressed ? 0.985 : 1).animation(.spring(duration: 0.25, bounce: 0), value: pressed)
                .onHover { over.wrappedValue = $0 }
        }
    }
}

private struct Soft: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        c.label.foregroundStyle(.primary.opacity(0.8)).frame(height: 32).background(.primary.opacity(c.isPressed ? 0.15 : 0.075), in: .capsule).contentShape(.capsule)
    }
}

/// The one button that matters: black on light, white on dark.
struct Pill: ButtonStyle {
    var big = false, wide = false
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.system(size: big ? 16 : 14, weight: .semibold)).foregroundStyle(scheme == .dark ? Color(white: 0.08) : .white).padding(.horizontal, big ? 28 : 18).frame(maxWidth: wide ? .infinity : nil).frame(height: big ? 48 : 40)
            .background(Color(white: scheme == .dark ? 0.96 : 0.11), in: .capsule).contentShape(.capsule).scaleEffect(c.isPressed ? 0.97 : 1).animation(.spring(duration: 0.25, bounce: 0), value: c.isPressed)
    }
}
