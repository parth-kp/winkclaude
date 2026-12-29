import SwiftUI
import WinkCore

enum Tint {
    static let light = dynamic(0x0B9A54, 0x5DFFA0), needs = dynamic(0xC96A00, 0xFFB547), failed = dynamic(0xD0342C, 0xFF7A70)
    static func of(_ m: Mood) -> Color { switch m { case .needs: needs; case .failed: failed; case .idle: .secondary.opacity(0.6); default: light } }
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
        VStack(spacing: 10) {
            header
            if let p = model.problem { Text(p).font(.system(size: 12)).foregroundStyle(Tint.failed).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true) }
            if model.settingsOpen { settings } else { home }
        }
        .padding(14)
        .frame(width: 310)
    }

    private var header: some View {
        HStack(spacing: 8) {
            if model.settingsOpen {
                Button { model.settingsOpen = false } label: { Image(systemName: "chevron.left").font(.system(size: 13, weight: .semibold)) }.buttonStyle(Round()).accessibilityLabel("Back")
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(model.settingsOpen ? "Settings" : "WinkClaude").font(.system(size: 15, weight: .semibold))
                if !model.settingsOpen { Text(model.summary).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer()
            if !model.settingsOpen {
                Button { model.settingsOpen = true } label: { Image(systemName: "gearshape.fill").font(.system(size: 13)) }.buttonStyle(Round()).accessibilityLabel("Settings")
            }
        }
        .frame(height: 36)
    }

    // MARK: Sessions

    @ViewBuilder private var home: some View {
        if !model.connected {
            VStack(spacing: 10) {
                Text("Connect Claude Code so the light knows when it’s working.").font(.system(size: 13)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                Button("Connect Claude Code") { model.connect() }.buttonStyle(Pill())
            }
            .padding(.vertical, 14).padding(.horizontal, 12).frame(maxWidth: .infinity).background(.background.opacity(0.6), in: .rect(cornerRadius: 13))
        }
        let list = model.board.sessions.sorted { ($0.mood.rawValue, $0.since) > ($1.mood.rawValue, $1.since) }
        if list.isEmpty {
            if model.connected {
                Text("Start Claude Code in any terminal and it shows up here.").font(.system(size: 12)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .padding(.vertical, 18).frame(maxWidth: .infinity).fixedSize(horizontal: false, vertical: true)
            }
        } else {
            TimelineView(.periodic(from: .now, by: 1)) { t in
                let rows = VStack(spacing: 0) {
                    ForEach(list) { s in
                        if s.id != list.first?.id { Divider().padding(.leading, 34) }
                        Row(session: s, now: t.date) { model.open(s) }
                    }
                }
                Group { if list.count > 7 { ScrollView { rows }.frame(height: 350) } else { rows } }
                    .background(.background.opacity(0.6), in: .rect(cornerRadius: 13))
            }
        }
    }

    private struct Row: View {
        let session: Board.Session, now: Date, open: () -> Void
        private let over = State(initialValue: false)

        var body: some View {
            Button(action: open) {
                HStack(spacing: 10) {
                    Dot(mood: session.mood, start: session.since).frame(width: 14, height: 14)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(session.project).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.middle)
                        Text(session.doing).font(.system(size: 12)).foregroundStyle(session.mood == .needs || session.mood == .failed ? AnyShapeStyle(Tint.of(session.mood)) : AnyShapeStyle(.secondary)).lineLimit(1).truncationMode(.middle)
                    }
                    Spacer(minLength: 4)
                    if let time { Text(time).font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary) }
                }
                .padding(.horizontal, 11).frame(height: 48).background(.primary.opacity(over.wrappedValue ? 0.06 : 0)).contentShape(.rect)
            }
            .buttonStyle(.plain).onHover { over.wrappedValue = $0 }
            .help(session.name.map { "\($0) in \(session.cwd)" } ?? session.cwd)
            .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
            .accessibilityLabel("\(session.project), \(session.doing)\(time.map { ", \($0)" } ?? "")")
        }

        private var time: String? {
            let from: Date? = switch session.mood { case .idle: nil; case .working: session.turn; default: session.since }
            guard let from else { return nil }
            let s = max(0, Int(now.timeIntervalSince(from)))
            return s < 60 ? "\(s)s" : s < 3600 ? "\(s / 60)m" : "\(s / 3600)h \(s / 60 % 60)m"
        }
    }

    private struct Dot: View {
        let mood: Mood, start: Date
        @Environment(\.accessibilityReduceMotion) private var calm

        var body: some View {
            TimelineView(.animation(minimumInterval: 1 / 30, paused: mood < .working || calm)) { t in
                let l = mood < .working || calm ? (mood == .idle ? 0 : 1) : Pattern.level(mood, max(0, t.date.timeIntervalSince(start)))
                Circle().fill(Tint.of(mood)).opacity(mood == .idle ? 0.55 : 0.3 + 0.7 * l).padding(3.5)
                    .shadow(color: Tint.of(mood).opacity(l * 0.8), radius: 4 * l)
            }
        }
    }

    // MARK: Settings

    private var settings: some View {
        VStack(spacing: 10) {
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
            HStack {
                Button("Watch intro", action: intro)
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
            .buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).padding(.horizontal, 4).padding(.top, 2)
        }
    }

    private func toggle(_ name: String, _ k: ReferenceWritableKeyPath<Model, Bool>) -> some View {
        Toggle(name, isOn: Binding(get: { model[keyPath: k] }, set: { model[keyPath: k] = $0 })).labelsHidden().toggleStyle(.switch).controlSize(.small).tint(Tint.light)
    }

    private func card(@ViewBuilder _ c: () -> some View) -> some View {
        VStack(spacing: 0, content: c).padding(.horizontal, 12).background(.background.opacity(0.6), in: .rect(cornerRadius: 13))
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
        .padding(.vertical, 9).frame(minHeight: 44)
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
