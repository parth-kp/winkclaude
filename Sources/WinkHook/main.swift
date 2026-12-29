import Foundation
import WinkCore

/// Claude Code runs this through a shell, so its own process is a few steps up.
func claude() -> Int32? {
    var pid = getppid()
    for _ in 0..<5 where pid > 1 {
        var i = proc_bsdinfo()
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &i, Int32(MemoryLayout<proc_bsdinfo>.size)) > 0 else { return nil }
        let name = withUnsafeBytes(of: i.pbi_comm) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        if !["sh", "bash", "zsh", "dash", "fish", "env"].contains(name) { return pid }
        pid = Int32(i.pbi_ppid)
    }
    return nil
}

if access(Place.socket, F_OK) == 0, let s = Signal(hook: FileHandle.standardInput.readDataToEndOfFile(), pid: claude()) { Place.send(s) }
