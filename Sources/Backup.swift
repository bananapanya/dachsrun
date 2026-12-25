import AppKit
import CryptoKit

/// The settings as a file, to take to another Mac. Without what was opened, typed or copied.
enum Backup {
    private struct Book: Codable { var app = "DachsRun"; var version = UpdatePackage.current; var preferences: Preferences }
    static let name = "DachsRun.settings.json"
    static func write(_ prefs: Preferences) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted,.sortedKeys,.withoutEscapingSlashes]
        return try encoder.encode(Book(preferences:prefs))
    }
    /// Nil when the file is something else.
    static func read(_ data: Data) -> Preferences? {
        guard data.count < 8 << 20, let book = try? JSONDecoder().decode(Book.self,from:data), book.app == "DachsRun" else { return nil }
        return book.preferences
    }
}

/// Keeps the settings of several Macs the same through a file in a folder that is shared between them, such as one in iCloud Drive.
/// The file that was written last counts. Only a file that has changed since this Mac saw it is taken over.
final class Sync {
    private let store: UserDefaults
    private let queue = DispatchQueue(label:"DachsRun.sync",qos:.utility)
    private var turn = 0
    /// The settings that came from another Mac.
    var came: (Preferences) -> Void = { _ in }
    init(_ store: UserDefaults) { self.store = store }

    var folder: URL? {
        get { store.string(forKey:"syncFolder").map { URL(fileURLWithPath:$0,isDirectory:true) } }
        set { if let newValue { store.set(newValue.path,forKey:"syncFolder") } else { store.removeObject(forKey:"syncFolder") }; store.removeObject(forKey:"syncSeen") }
    }
    private var seen: String? { get { store.string(forKey:"syncSeen") } set { store.set(newValue,forKey:"syncSeen") } }
    private static func mark(_ data: Data) -> String { SHA256.hash(data:data).map { String(format:"%02x",$0) }.joined() }
    static func holds(_ folder: URL) -> Bool { FileManager.default.fileExists(atPath:folder.appendingPathComponent(Backup.name).path) }

    /// Writes a moment later, so that dragging or typing in the settings writes once.
    func changed(_ prefs: Preferences, after pause: Double = 1) {
        guard let folder else { return }
        turn += 1
        let mine = turn
        DispatchQueue.main.asyncAfter(deadline:.now()+pause) { [weak self] in
            guard let self, self.turn == mine, self.folder == folder, let data = try? Backup.write(prefs), Self.mark(data) != self.seen else { return }
            self.seen = Self.mark(data)
            self.queue.async {
                do { try data.write(to:folder.appendingPathComponent(Backup.name),options:.atomic) } catch { Log.note("sync write \((error as NSError).code)") }
            }
        }
    }
    /// Reads away from the main thread, since a file in the cloud may first have to come here.
    func look() {
        guard let folder else { return }
        queue.async { [weak self] in
            guard let data = try? Data(contentsOf:folder.appendingPathComponent(Backup.name)), let prefs = Backup.read(data) else { return }
            let mark = Self.mark(data)
            DispatchQueue.main.async {
                // What is about to be written here is newer.
                guard let self, self.folder == folder, self.seen != mark else { return }
                self.turn += 1
                self.seen = mark
                self.came(prefs)
            }
        }
    }
}
