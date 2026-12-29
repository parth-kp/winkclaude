import AppKit
import CryptoKit

/// Fetches updates from GitHub. Only files listed in a manifest signed with our own key are ever opened.
@MainActor
final class Updater: ObservableObject {
    enum State: Equatable { case idle, checking, current, ready(String), failed(String) }

    struct Mac: Decodable, Equatable { var version: String, build: Int, url: URL, sha256: String }
    private struct Manifest: Decodable { var mac: Mac }
    private struct Envelope: Decodable { var payload: String, sig: String }
    struct Problem: Error { var text: String; init(_ t: String) { text = t } }

    nonisolated static let key = "U3dp7QAiozTULKRUfxyIP91fpfLPPGBpQVwUAMsW8vY="
    nonisolated static let id = "app.winkclaude.mac"

    @Published private(set) var state = State.idle
    var auto: Bool { UserDefaults.standard.bool(forKey: "update") }
    /// Asked before restarting on our own, so an update never closes the panel or interrupts a wink.
    var isIdle: () -> Bool = { false }

    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Development"
    private let build = (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String).flatMap(Int.init)
    private let feed = ProcessInfo.processInfo.environment["WINK_FEED"].flatMap(URL.init)
        ?? URL(string: "https://github.com/parth-kp/winkclaude/releases/latest/download/update.json")!
    private var staged: URL?
    private var checked = Date.distantPast
    private var timer: Timer?

    func start() {
        guard build != nil, Bundle.main.bundleIdentifier == Self.id else { return }
        let t = Timer(timeInterval: 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        t.tolerance = 30
        RunLoop.main.add(t, forMode: .common)
        timer = t
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in self?.tick() }
    }

    private func tick() {
        guard auto else { return }
        if staged != nil { if isIdle() { install() } } else if Date().timeIntervalSince(checked) > 86_400 { check() }
    }

    func check() {
        guard state != .checking, staged == nil, let build else { return }
        checked = Date()
        state = .checking
        Task {
            do {
                let new = try Self.open(try await Self.get(feed))
                guard new.build > build else { state = .current; return }
                staged = try await Self.stage(new)
                state = .ready(new.version)
                tick()
            } catch {
                state = .failed((error as? Problem)?.text ?? "Couldn't check. Try again later.")
            }
        }
    }

    func install() {
        guard let staged else { return }
        self.staged = nil
        let app = Bundle.main.bundleURL
        do { _ = try FileManager.default.replaceItemAt(app, withItemAt: staged) } catch {
            state = .failed("Couldn't replace the app. Download the new version instead.")
            return
        }
        let sh = Process()
        sh.executableURL = URL(fileURLWithPath: "/bin/sh")
        // Test settings have to survive the restart, or a test copy would come back as the real app.
        let env = ProcessInfo.processInfo.environment.filter { $0.key.hasPrefix("WINK_") || $0.key == "CLAUDE_CONFIG_DIR" }.flatMap { ["--env", "\($0.key)=\($0.value)"] }
        sh.arguments = ["-c", "p=$1; a=$2; shift 2; while kill -0 $p 2>/dev/null; do sleep 0.2; done; exec /usr/bin/open -n \"$@\" \"$a\" --args --updated", "sh", "\(getpid())", app.path] + env
        do { try sh.run() } catch { return }
        NSApp.terminate(nil)
    }

    nonisolated static func open(_ data: Data, key: String = Updater.key) throws -> Mac {
        let e = try JSONDecoder().decode(Envelope.self, from: data)
        guard let k = Data(base64Encoded: key), let sig = Data(base64Encoded: e.sig),
              try Curve25519.Signing.PublicKey(rawRepresentation: k).isValidSignature(sig, for: Data(e.payload.utf8)) else { throw Problem("The update isn't signed by WinkClaude, so it was ignored.") }
        return try JSONDecoder().decode(Manifest.self, from: Data(e.payload.utf8)).mac
    }

    private nonisolated static func get(_ url: URL) async throws -> Data {
        let (data, r) = try await URLSession(configuration: .ephemeral).data(from: url)
        guard (r as? HTTPURLResponse).map({ $0.statusCode == 200 }) ?? url.isFileURL else { throw Problem("Couldn't check. Try again later.") }
        return data
    }

    private nonisolated static func stage(_ m: Mac) async throws -> URL {
        let fm = FileManager.default, app = Bundle.main.bundleURL
        guard fm.isWritableFile(atPath: app.deletingLastPathComponent().path), !app.path.contains("/AppTranslocation/") else {
            throw Problem("Move WinkClaude to Applications to get updates.")
        }
        let data = try await get(m.url)
        guard SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == m.sha256 else { throw Problem("The download was damaged. Try again.") }
        // On the app's own disk, because the swap has to be a rename.
        let dir = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true)
        let dmg = dir.appendingPathComponent("w.dmg"), disk = dir.appendingPathComponent("disk"), new = dir.appendingPathComponent("WinkClaude.app")
        try data.write(to: dmg)
        try run("/usr/bin/hdiutil", "attach", "-quiet", "-nobrowse", "-readonly", "-mountpoint", disk.path, dmg.path)
        defer { try? run("/usr/bin/hdiutil", "detach", "-quiet", "-force", disk.path); try? fm.removeItem(at: dmg) }
        try run("/usr/bin/ditto", disk.appendingPathComponent("WinkClaude.app").path, new.path)
        try run("/usr/bin/codesign", "--verify", "--strict", new.path)
        let info = NSDictionary(contentsOf: new.appendingPathComponent("Contents/Info.plist"))
        guard info?["CFBundleIdentifier"] as? String == id, info?["CFBundleVersion"] as? String == "\(m.build)" else { throw Problem("The update doesn't match its description, so it was ignored.") }
        return new
    }

    private nonisolated static func run(_ tool: String, _ args: String...) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw Problem("Couldn't open the update. Try again later.") }
    }
}
