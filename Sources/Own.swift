import Foundation

/// The user's own names for things. Several are written with commas between them.
enum Names {
    static func split(_ text: String) -> [String] {
        text.split(whereSeparator:{ ",，、".contains($0) }).map { $0.trimmingCharacters(in:.whitespacesAndNewlines) }.filter { !Search.normalize($0).isEmpty }
    }
    /// A text as it is compared: as typed, and with the other input source on.
    static func forms(_ text: String) -> [[UInt16]] {
        let other = text.count < 2 ? nil : text.utf8.allSatisfy { $0 < 128 } ? Hangul.fromKeys(text) : Hangul.toKeys(text.precomposedStringWithCanonicalMapping)
        return ([text] + (other.map { [$0] } ?? [])).map(Search.normalize).filter { !$0.isEmpty }
    }
}

/// Another name for an app, a setting or a command.
struct Nick: Codable, Equatable, Identifiable {
    /// The entry it names.
    var id: String
    /// What that is called without it, for when it is not installed.
    var title: String
    var names = ""
}

/// A place on the web under a name of one's own. With a slot in the address, what is typed after the name goes there.
struct Spot: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var names = ""
    var address = ""

    static var slot: String { t("{검색어}","{query}") }
    /// %s is what Chrome writes in its own list of searches, so that an address from there can be used as it is.
    private static let slots = ["{검색어}","{query}","%s"]
    /// To begin with. Each was seen to answer.
    static var samples: [Spot] { [
        Spot(names:t("지도, 네이버 지도","Naver Map"),address:"https://map.naver.com/p/search/" + slot),
        Spot(names:t("카카오맵","Kakao Map"),address:"https://map.kakao.com/?q=" + slot),
        Spot(names:t("네이버","Naver"),address:"https://search.naver.com/search.naver?query=" + slot),
        Spot(names:t("유튜브","YouTube"),address:"https://www.youtube.com/results?search_query=" + slot),
        Spot(names:t("깃허브","GitHub"),address:"https://github.com/search?q=" + slot),
    ] }

    var titles: [String] { Names.split(names) }
    var seeks: Bool { Self.slots.contains(where:address.contains) }
    private func filled(_ text: String) -> URL? { Address.url(Self.slots.reduce(address.trimmingCharacters(in:.whitespacesAndNewlines)) { $0.replacingOccurrences(of:$1,with:text) }) }
    /// Letters, digits and four marks stay as they are, so that the text cannot become another part of the address.
    private static let plain = CharacterSet(charactersIn:"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
    /// The address with a text in its slot.
    func url(_ text: String) -> URL? {
        guard problem == nil, seeks, let text = text.addingPercentEncoding(withAllowedCharacters:Self.plain) else { return nil }
        return filled(text)
    }
    /// What the name alone opens: the address, or the front page of a place that is searched.
    var home: URL? {
        guard problem == nil, let url = filled("x") else { return nil }
        guard seeks, var parts = URLComponents(url:url,resolvingAgainstBaseURL:false) else { return url }
        (parts.percentEncodedPath,parts.percentEncodedQuery,parts.percentEncodedFragment) = ("/",nil,nil)
        return parts.url
    }
    /// Why it cannot be used, or nil when it can.
    var problem: String? {
        if titles.isEmpty { return t("이름을 적으세요.","Enter a name.") }
        if address.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty { return t("주소를 적으세요.","Enter an address.") }
        guard let one = filled("x"), let two = filled("y"), one.host?.isEmpty == false else { return t("https://로 시작하는 주소나 github.com 같은 주소를 적으세요.","Enter an address that begins with https://, or one like github.com.") }
        // What is typed must not choose the site.
        guard one.host == two.host, one.port == two.port, one.user == two.user, one.password == two.password else { return t("\(Self.slot)는 사이트 이름 뒤에 넣으세요.","Put \(Self.slot) after the name of the site.") }
        return nil
    }
    /// The row that opens it by its name.
    var entry: Entry? {
        guard let home, let title = titles.first else { return nil }
        let host = home.host ?? ""
        return Entry(id:"spot:"+id,kind:.spot,title:title,detail:seeks ? host + t(" · 뒤에 찾을 말"," · then what to look for") : host,icon:.symbol("bookmark"),action:.open(home),
                     fields:titles.map(Field.init),own:seeks ? [] : titles.map(Search.normalize))
    }
    /// The row that looks something up there: 지도 강남역. The name has to be whole, but may be typed with the wrong input source on.
    func entry(_ typed: String) -> Entry? {
        guard seeks, let title = titles.first else { return nil }
        let words = typed.split(whereSeparator:\.isWhitespace), own = titles.map(Search.normalize)
        // The longest name first, so that 네이버 지도 is not read as 지도 in 네이버.
        for count in stride(from:words.count-1,to:0,by:-1) {
            guard Names.forms(words[..<count].joined(separator:" ")).contains(where:own.contains) else { continue }
            let rest = String(typed[words[count].startIndex...]).trimmingCharacters(in:.whitespacesAndNewlines)
            guard let url = url(rest) else { return nil }
            return Entry(id:"seek:"+id,kind:.web,title:t("‘\(rest)’ 검색","Search for “\(rest)”"),detail:title,icon:.symbol("magnifyingglass"),action:.open(url))
        }
        return nil
    }
}

extension Entry {
    /// Rows that can be given another name.
    var nameable: Bool { [.app,.pane,.command,.script].contains(kind) }
    /// Rows that can have a key of their own, and are remembered when they are opened.
    var lasting: Bool { nameable || kind == .spot || kind == .snip }
    func named(_ names: [String]) -> Entry {
        guard let first = names.first else { return self }
        // The name goes beside the row, so that it is clear why it was found.
        return Entry(id:id,kind:kind,title:title,detail:detail + " · " + first,icon:icon,action:action,fields:fields + names.map(Field.init),own:names.map(Search.normalize))
    }
}
extension Preferences {
    /// The catalog with the names and places of the user.
    func own(_ found: [Entry]) -> [Entry] {
        let names = Dictionary(nicks.map { ($0.id,Names.split($0.names)) },uniquingKeysWith:+)
        return found.map { entry in names[entry.id].map(entry.named) ?? entry } + spots.compactMap(\.entry) + snips.compactMap(\.entry)
    }
}
