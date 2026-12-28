import AppKit
import os

/// What went wrong, for a report the user may send. Never a name of a file, a window or anything that was typed.
enum Log {
    private static let out = Logger(subsystem:"com.bananapanya.dachsrun",category:"app")
    private static let lock = NSLock()
    private static var lines = [String]()
    static let most = 50
    static func note(_ text: String, now: Date = Date()) {
        out.error("\(text,privacy:.public)")
        let time = ISO8601DateFormatter().string(from:now)
        lock.lock(); defer { lock.unlock() }
        lines.append(time + "  " + text)
        if lines.count > most { lines.removeFirst(lines.count-most) }
    }
    static var recent: [String] { lock.lock(); defer { lock.unlock() }; return lines }

    private static let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/DiagnosticReports",isDirectory:true)
    /// The reports macOS wrote when DachsRun ended by itself, the newest first.
    static func crashes(_ folder: URL = folder) -> [URL] {
        func date(_ url: URL) -> Date { (try? url.resourceValues(forKeys:[.contentModificationDateKey]))?.contentModificationDate ?? .distantPast }
        return ((try? FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:[.contentModificationDateKey])) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("DachsRun-") && $0.pathExtension == "ips" }.sorted { date($0) > date($1) }
    }
    /// Whether there is a report that this Mac was not told of yet. The first run only remembers what is there.
    static func fresh(_ store: UserDefaults, _ folder: URL = folder) -> Bool {
        let last = crashes(folder).first?.lastPathComponent ?? "", known = store.string(forKey:"crashSeen")
        if known != last { store.set(last,forKey:"crashSeen") }
        return known != nil && !last.isEmpty && known != last
    }
    /// What helps to find a fault, and nothing that tells who somebody is or what they do.
    static func report(_ prefs: Preferences) -> String {
        let system = ProcessInfo.processInfo.operatingSystemVersion
        #if arch(arm64)
        let chip = "arm64"
        #else
        let chip = "x86_64"
        #endif
        func state(_ on: Bool) -> String { on ? "on" : "off" }
        return (["DachsRun \(UpdatePackage.current)","macOS \(system.majorVersion).\(system.minorVersion).\(system.patchVersion) \(chip)","language \(Tongue.english ? "en" : "ko")",
                 "displays \(NSScreen.screens.count)","control \(Reach.grant == .some ? "some apps" : state(Reach.control)), screen recording \(state(Reach.pictures))",
                 "files \(state(prefs.files)), tabs \(state(prefs.tabs)), clipboard \(state(prefs.clips)), theme \(prefs.skin.rawValue)",
                 "aliases \(prefs.nicks.count), places \(prefs.spots.count), snippets \(prefs.snips.count), item keys \(prefs.hots.count)",
                 "crash reports \(crashes().count)"] + (recent.isEmpty ? [] : ["",t("최근 오류","Recent errors")] + recent)).joined(separator:"\n")
    }
}

/// Speaks what changed in a list whose keys stay in the search field, where VoiceOver does not follow by itself.
enum Voice {
    private static var turn = 0
    static func say(_ text: String, after pause: Double = 0) {
        turn += 1
        let mine = turn
        guard !text.isEmpty, NSWorkspace.shared.isVoiceOverEnabled else { return }
        DispatchQueue.main.asyncAfter(deadline:.now()+pause) {
            guard turn == mine else { return }
            NSAccessibility.post(element:NSApp as Any,notification:.announcementRequested,userInfo:[.announcement:text,.priority:NSAccessibilityPriorityLevel.high.rawValue])
        }
    }
}
