import AppKit
import SwiftUI
import WinkCore

/// Small notes under the eyes in the menu bar. They never take the keyboard away from what you are typing in.
@MainActor
final class Popups: ObservableObject {
    struct Note: Identifiable { let session: Board.Session, until: Date; var id: String { session.id } }

    @Published private(set) var notes: [Note] = []
    var held = false
    let model: Model
    private(set) var window: NSPanel?
    private var timer: Timer?
    static let size = NSSize(width: 372, height: 252)

    init(model: Model) { self.model = model }

    func show(_ s: Board.Session, under eyes: NSRect?) {
        let w = window ?? make()
        window = w
        let screen = (NSScreen.screens.first { eyes.map($0.frame.intersects) ?? false } ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? .zero
        let mid = eyes?.midX ?? screen.maxX - Self.size.width / 2 - 8
        w.setFrame(NSRect(x: min(max(mid - Self.size.width / 2, screen.minX + 4), screen.maxX - Self.size.width - 4), y: screen.maxY - Self.size.height, width: Self.size.width, height: Self.size.height), display: false)
        w.appearance = model.theme.appearance
        w.orderFrontRegardless()
        withAnimation(.spring(duration: 0.45, bounce: 0.18)) {
            notes.removeAll { $0.id == s.id }
            notes.insert(Note(session: s, until: Date().addingTimeInterval(s.mood == .done ? 7 : 12)), at: 0)
            notes = Array(notes.prefix(3))
        }
        NSAccessibility.post(element: w, notification: .announcementRequested, userInfo: [.announcement: "\(s.title). \(s.doing)", .priority: NSAccessibilityPriorityLevel.medium.rawValue])
        guard timer == nil else { return }
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tidy() } }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// Drops notes that have had their time, were answered, or were seen somewhere else.
    func tidy() {
        guard !notes.isEmpty else { return }
        keep { n in (held || n.until > Date()) && model.board.sessions.contains { $0.id == n.id && $0.mood == n.session.mood && $0.since == n.session.since } }
    }

    func clear() { keep { _ in false } }
    func drop(_ n: Note) { keep { $0.id != n.id } }
    func open(_ n: Note) { drop(n); model.open(n.session) }

    private func keep(_ f: (Note) -> Bool) {
        let left = notes.filter(f)
        guard left.count != notes.count else { return }
        withAnimation(.spring(duration: 0.3, bounce: 0)) { notes = left }
        guard left.isEmpty else { return }
        held = false
        timer?.invalidate()
        timer = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in if let self, self.notes.isEmpty { self.window?.orderOut(nil) } }
    }

    private func make() -> NSPanel {
        let w = NSPanel(contentRect: NSRect(origin: .zero, size: Self.size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        w.level = .statusBar
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = false
        w.isReleasedWhenClosed = false
        w.hidesOnDeactivate = false
        w.contentView = Host(rootView: NoteStack(popups: self))
        return w
    }

    /// The first click should count, although WinkClaude is never the active app.
    private final class Host<V: View>: NSHostingView<V> {
        override func acceptsFirstMouse(for _: NSEvent?) -> Bool { true }
    }
}

struct NoteStack: View {
    @ObservedObject var popups: Popups
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        VStack(spacing: 8) {
            ForEach(popups.notes) { n in
                NoteCard(session: n.session, open: { popups.open(n) }, close: { popups.drop(n) })
                    .transition(calm ? .opacity : .move(edge: .top).combined(with: .scale(scale: 0.9, anchor: .top)).combined(with: .opacity))
            }
        }
        .onHover { popups.held = $0 }
        .padding(.top, 8).padding(.horizontal, 12)
        .frame(width: Popups.size.width, height: Popups.size.height, alignment: .top)
    }
}

struct NoteCard: View {
    let session: Board.Session, open: () -> Void, close: () -> Void
    var over = State(initialValue: false)
    let start = State(initialValue: Light.now)

    var body: some View {
        Button(action: open) {
            HStack(spacing: 13) {
                Face(em: 26) { .at(session.mood, Light.now - start.wrappedValue) }.frame(width: 58, height: 36)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Circle().fill(Tint.of(session.mood)).frame(width: 8, height: 8)
                        Text(session.title).font(.system(size: 13.5, weight: .semibold)).lineLimit(1)
                    }
                    Status(session: session).font(.system(size: 12)).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, 10).padding(.trailing, over.wrappedValue ? 50 : 16).frame(height: 64).contentShape(.rect(cornerRadius: 20))
        }
        .buttonStyle(.plain)
        .background(.regularMaterial, in: .rect(cornerRadius: 20))
        .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(.primary.opacity(0.12), lineWidth: 0.5) }
        .overlay(alignment: .trailing) {
            Button(action: close) { Image(systemName: "xmark").font(.system(size: 10.5, weight: .bold)).foregroundStyle(.primary.opacity(0.8)).frame(width: 26, height: 26).background(.primary.opacity(0.12), in: .circle).padding(.horizontal, 14).frame(height: 64).contentShape(.rect) }
                .buttonStyle(.plain).opacity(over.wrappedValue ? 1 : 0).accessibilityLabel("Close")
        }
        .shadow(color: .black.opacity(0.22), radius: 9, y: 4)
        .onHover { over.wrappedValue = $0 }
        .accessibilityLabel("\(session.title). \(session.doing). Opens the session")
    }
}
