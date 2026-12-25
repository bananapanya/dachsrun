import CoreServices
import Foundation

/// Files and folders by name, from the index Spotlight keeps of the home folder. Nothing leaves this Mac and nothing is written.
enum Files {
    /// One letter names too much.
    static let least = 2
    /// The search in Spotlight's own words, or nil when there is too little to look for.
    static func predicate(_ text: String) -> String? {
        if let inside = inside(text) { return contents(inside) }
        let words = text.precomposedStringWithCanonicalMapping.split(whereSeparator:\.isWhitespace).map(String.init)
        guard !words.isEmpty, words.count <= 6, text.count <= 200, Search.normalize(text).count >= least else { return nil }
        return words.map { word -> String in
            var forms = [word]
            // The same keys with the other input source on, as for apps.
            if word.count >= 2, let other = word.utf8.allSatisfy({ $0 < 128 }) ? Hangul.fromKeys(word) : Hangul.toKeys(word) { forms.append(other) }
            // The name on disk. The name as Finder shows it would find 문서 for Documents as well, but takes three times as long.
            return "(" + forms.map { "kMDItemFSName == \"*\(quoted($0))*\"cd" }.joined(separator:" || ") + ")"
        }.joined(separator:" && ")
    }
    private static func quoted(_ word: String) -> String {
        word.replacingOccurrences(of:"\\",with:"\\\\").replacingOccurrences(of:"\"",with:"\\\"").replacingOccurrences(of:"*",with:"\\*")
    }
    /// 내용 계약금: what to look for inside of files, or nil when names are meant.
    static func inside(_ text: String) -> String? {
        let words = text.precomposedStringWithCanonicalMapping.split(maxSplits:1,whereSeparator:\.isWhitespace)
        guard words.count == 2, ["내용","sodyd","inside"].contains(words[0].lowercased()) else { return nil }
        let rest = words[1].trimmingCharacters(in:.whitespaces)
        return Search.normalize(rest).count >= least ? rest : nil
    }
    /// Every word begins somewhere in the text. Spotlight knows words, not letters in the middle of one.
    private static func contents(_ text: String) -> String? {
        let words = text.split(whereSeparator:\.isWhitespace).map(String.init)
        guard !words.isEmpty, words.count <= 6, text.count <= 200 else { return nil }
        return words.map { "kMDItemTextContent == \"\(quoted($0))*\"cdw" }.joined(separator:" && ")
    }
    /// Apps come from the catalog, and what lies in hidden folders or in the Library was not put there by hand. iCloud Drive lives in the Library.
    /// With `drives` other disks count too, but nothing else outside the home folder.
    static func keeps(_ path: String, home: String, drives: Bool = false) -> Bool {
        let own = path.hasPrefix(home + "/")
        guard own || drives && path.hasPrefix("/Volumes/") else { return false }
        let inside = own ? path.dropFirst(home.count) : path.dropFirst("/Volumes".count)
        if inside.hasSuffix(".app") || inside.contains(".app/") || inside.contains("/.") || inside.contains("/node_modules/") { return false }
        return !own || !inside.hasPrefix("/Library/") || inside.hasPrefix("/Library/Mobile Documents/")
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
    /// The same search among what was opened here before. Of a name such as index there are more files than are read, nearly all of them parts of some program.
    static func used(_ predicate: String) -> String { "(\(predicate)) && kMDItemLastUsedDate > $time.iso(2001-01-02T00:00:00Z)" }
    private static func hits(_ predicate: String, _ drives: Bool, _ limit: Int) -> [MDItem] {
        guard let search = MDQueryCreate(kCFAllocatorDefault,predicate as CFString,nil,nil) else { return [] }
        MDQuerySetSearchScope(search,(drives ? [kMDQueryScopeHome,"/Volumes" as CFString] : [kMDQueryScopeHome]) as CFArray,0)
        MDQuerySetMaxCount(search,limit)
        guard MDQueryExecute(search,CFOptionFlags(kMDQuerySynchronous.rawValue)) else { return [] }
        return (0..<MDQueryGetResultCount(search)).compactMap { MDQueryGetResultAtIndex(search,$0).map { Unmanaged<MDItem>.fromOpaque($0).takeUnretainedValue() } }
    }
    /// The best first: a name that fits well, then what was opened lately. Spotlight hands over the first it finds, in no order.
    static func find(_ text: String, drives: Bool = false, most: Int = 8, among limit: Int = 300, now: Date = Date()) -> [Entry] {
        guard let predicate = predicate(text) else { return [] }
        var items = hits(predicate,drives,limit)
        // There are more than were read. The second search takes as long again, so it is left out when the first one was enough.
        if items.count >= limit { items = hits(used(predicate),drives,limit) + items }
        let home = NSHomeDirectory(), query = Query(text)
        var found = [(Entry,Double)](), seen = Set<String>()
        for item in items {
            guard let path = MDItemCopyAttribute(item,kMDItemPath) as? String, keeps(path,home:home,drives:drives), seen.insert(path).inserted else { continue }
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
    /// Whether other disks are looked through as well.
    var drives = false
    private func current(_ ticket: Int) -> Bool { lock.lock(); defer { lock.unlock() }; return latest == ticket }
    /// Answers on the main thread, and only for what was asked last.
    func find(_ text: String, after pause: Double = 0.12, _ done: @escaping ([Entry]) -> Void) {
        lock.lock(); latest += 1; let ticket = latest; lock.unlock()
        let drives = drives
        queue.asyncAfter(deadline:.now()+pause) { [weak self] in
            guard let self, self.current(ticket) else { return }
            let found = Files.find(text,drives:drives)
            DispatchQueue.main.async { if self.current(ticket) { done(found) } }
        }
    }
    func stop() { lock.lock(); latest += 1; lock.unlock() }
}
