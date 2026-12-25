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
    /// In place of a file that is there. What a newer version keeps in it and this one does not know stays.
    static func write(_ prefs: Preferences, over old: Data?) throws -> Data {
        let new = try write(prefs)
        func book(_ data: Data) -> [String:Any]? { (try? JSONSerialization.jsonObject(with:data)) as? [String:Any] }
        guard let old, read(old) != nil, var made = book(new), var own = made["preferences"] as? [String:Any], let there = book(old)?["preferences"] as? [String:Any] else { return new }
        let more = there.filter { own[$0.key] == nil }
        guard !more.isEmpty else { return new }
        own.merge(more) { mine,_ in mine }
        made["preferences"] = own
        return try JSONSerialization.data(withJSONObject:made,options:[.prettyPrinted,.sortedKeys,.withoutEscapingSlashes])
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
    /// What the file and this Mac last agreed on. Compared as settings: another version writes the same ones with other bytes.
    private var known: Preferences?
    /// What is on its way into the file, and what could not be written.
    private var pending: Preferences?, unsent: Preferences?
    /// The settings that came from another Mac.
    var came: (Preferences) -> Void = { _ in }
    init(_ store: UserDefaults) { self.store = store }

    var folder: URL? {
        get { store.string(forKey:"syncFolder").map { URL(fileURLWithPath:$0,isDirectory:true) } }
        set { if let newValue { store.set(newValue.path,forKey:"syncFolder") } else { store.removeObject(forKey:"syncFolder") }; store.removeObject(forKey:"syncSeen")
              turn += 1; (known,pending,unsent) = (nil,nil,nil) }
    }
    private var seen: String? { get { store.string(forKey:"syncSeen") } set { store.set(newValue,forKey:"syncSeen") } }
    private static func mark(_ data: Data) -> String { SHA256.hash(data:data).map { String(format:"%02x",$0) }.joined() }
    static func holds(_ folder: URL) -> Bool { FileManager.default.fileExists(atPath:folder.appendingPathComponent(Backup.name).path) }

    /// Writes a moment later, so that dragging or typing in the settings writes once.
    func changed(_ prefs: Preferences, after pause: Double = 1) {
        guard let folder else { return }
        // What has just come from there does not go back.
        guard prefs != pending ?? known else { unsent = nil; return }
        turn += 1
        let mine = turn
        (pending,unsent) = (prefs,nil)
        DispatchQueue.main.asyncAfter(deadline:.now()+pause) { [weak self] in
            guard let self, self.turn == mine, self.folder == folder else { return }
            self.queue.async {
                let mark = Self.put(prefs,folder)
                DispatchQueue.main.async {
                    guard self.folder == folder else { return }
                    if let mark { (self.seen,self.known) = (mark,prefs) }
                    // A newer change is already on its way.
                    guard self.turn == mine else { return }
                    (self.pending,self.unsent) = (nil,mark == nil ? prefs : nil)
                }
            }
        }
    }
    /// The mark of what was written, or nil when it could not be.
    private static func put(_ prefs: Preferences, _ folder: URL) -> String? {
        let file = folder.appendingPathComponent(Backup.name)
        do {
            let data = try Backup.write(prefs,over:try? Data(contentsOf:file))
            try data.write(to:file,options:.atomic)
            return mark(data)
        } catch { Log.note("sync write \((error as NSError).code)"); return nil }
    }
    /// Writes what still waits before the app is gone. A folder that does not answer holds nobody up.
    func settle() {
        guard let folder, let prefs = pending ?? unsent else { return }
        turn += 1
        (pending,unsent) = (nil,nil)
        let written = DispatchSemaphore(value:0)
        queue.async { [self] in if let mark = Self.put(prefs,folder) { seen = mark }; written.signal() }
        if written.wait(timeout:.now()+2) == .success { known = prefs }
    }
    /// Reads away from the main thread, since a file in the cloud may first have to come here.
    func look() {
        guard let folder else { return }
        queue.async { [weak self] in
            guard let data = try? Data(contentsOf:folder.appendingPathComponent(Backup.name)), let prefs = Backup.read(data) else { return }
            let mark = Self.mark(data)
            DispatchQueue.main.async {
                // What is about to be written here is newer.
                guard let self, self.folder == folder, self.pending == nil else { return }
                guard self.seen != mark else { if let unsent = self.unsent { self.changed(unsent,after:0) }; return }
                (self.seen,self.known,self.unsent) = (mark,prefs,nil)
                self.came(prefs)
            }
        }
    }
}
