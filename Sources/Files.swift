import CoreServices
import Foundation

/// Files and folders by name, from the index Spotlight keeps of the home folder. Nothing leaves this Mac and nothing is written.
enum Files {
    /// One letter names too much.
    static let least = 2
    /// The search in Spotlight's own words, or nil when there is too little to look for.
    static func predicate(_ text: String) -> String? {
        let words = text.precomposedStringWithCanonicalMapping.split(whereSeparator:\.isWhitespace).map(String.init)
        guard !words.isEmpty, words.count <= 6, text.count <= 200, Search.normalize(text).count >= least else { return nil }
        func quoted(_ word: String) -> String {
            word.replacingOccurrences(of:"\\",with:"\\\\").replacingOccurrences(of:"\"",with:"\\\"").replacingOccurrences(of:"*",with:"\\*")
        }
        return words.map { word -> String in
            var forms = [word]
            // The same keys with the other input source on, as for apps.
            if word.count >= 2, let other = word.utf8.allSatisfy({ $0 < 128 }) ? Hangul.fromKeys(word) : Hangul.toKeys(word) { forms.append(other) }
            // The name on disk. The name as Finder shows it would find 문서 for Documents as well, but takes three times as long.
            return "(" + forms.map { "kMDItemFSName == \"*\(quoted($0))*\"cd" }.joined(separator:" || ") + ")"
        }.joined(separator:" && ")
    }
    /// Apps come from the catalog, and what lies in hidden folders or in the Library was not put there by hand. iCloud Drive lives in the Library.
    static func keeps(_ path: String, home: String) -> Bool {
        guard path.hasPrefix(home + "/") else { return false }
        let inside = path.dropFirst(home.count)
        if inside.hasSuffix(".app") || inside.contains(".app/") || inside.contains("/.") || inside.contains("/node_modules/") { return false }
        return !inside.hasPrefix("/Library/") || inside.hasPrefix("/Library/Mobile Documents/")
    }
    /// The folder as it is read aloud: ~/문서 for the home folder, iCloud Drive for its place in the Library.
    static func place(_ path: String, home: String) -> String {
        let folder = (path as NSString).deletingLastPathComponent, cloud = home + "/Library/Mobile Documents/com~apple~CloudDocs"
        if folder == cloud || folder.hasPrefix(cloud + "/") { return "iCloud Drive" + folder.dropFirst(cloud.count) }
        if folder == home || folder.hasPrefix(home + "/") { return "~" + folder.dropFirst(home.count) }
        return folder
    }
    static func entry(_ path: String, name: String, home: String) -> Entry {
        let file = (path as NSString).lastPathComponent
        return Entry(id:"file:"+path,kind:.file,title:name,detail:place(path,home:home),icon:.file(path),action:.file(URL(fileURLWithPath:path)),
                     fields:(name == file ? [name] : [name,file]).map(Field.init))
    }
    /// The best first: a name that fits well, then what was opened lately. Spotlight hands over the first it finds, in no order.
    static func find(_ text: String, most: Int = 8, among limit: Int = 300, now: Date = Date()) -> [Entry] {
        guard let predicate = predicate(text), let search = MDQueryCreate(kCFAllocatorDefault,predicate as CFString,nil,nil) else { return [] }
        MDQuerySetSearchScope(search,[kMDQueryScopeHome] as CFArray,0)
        MDQuerySetMaxCount(search,limit)
        guard MDQueryExecute(search,CFOptionFlags(kMDQuerySynchronous.rawValue)) else { return [] }
        let home = NSHomeDirectory(), query = Query(text)
        var found = [(Entry,Double)]()
        for index in 0..<MDQueryGetResultCount(search) {
            guard let raw = MDQueryGetResultAtIndex(search,index) else { continue }
            let item = Unmanaged<MDItem>.fromOpaque(raw).takeUnretainedValue()
            guard let path = MDItemCopyAttribute(item,kMDItemPath) as? String, keeps(path,home:home) else { continue }
            let entry = entry(path,name:MDItemCopyAttribute(item,kMDItemDisplayName) as? String ?? (path as NSString).lastPathComponent,home:home)
            let used = (MDItemCopyAttribute(item,kMDItemLastUsedDate) ?? MDItemCopyAttribute(item,kMDItemContentModificationDate)) as? Date
            let fresh = used.map { 20*pow(0.5,max(0,now.timeIntervalSince($0))/(30*86400)) } ?? 0
            found.append((entry,(Rank.score(query,entry.fields) ?? 40) + fresh))
        }
        return found.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.id < $1.0.id }.prefix(most).map(\.0)
    }
}

/// Looks on its own queue, one search at a time, and drops a search that typing has overtaken.
final class FileSearch {
    private let queue = DispatchQueue(label:"DachsRun.files",qos:.userInitiated)
    private let lock = NSLock()
    private var latest = 0
    private func current(_ ticket: Int) -> Bool { lock.lock(); defer { lock.unlock() }; return latest == ticket }
    /// Answers on the main thread, and only for what was asked last.
    func find(_ text: String, after pause: Double = 0.12, _ done: @escaping ([Entry]) -> Void) {
        lock.lock(); latest += 1; let ticket = latest; lock.unlock()
        queue.asyncAfter(deadline:.now()+pause) { [weak self] in
            guard let self, self.current(ticket) else { return }
            let found = Files.find(text)
            DispatchQueue.main.async { if self.current(ticket) { done(found) } }
        }
    }
    func stop() { lock.lock(); latest += 1; lock.unlock() }
}
