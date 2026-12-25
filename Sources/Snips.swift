import AppKit

/// A text of one's own that is pasted by its name.
struct Snip: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var names = ""
    var text = ""
    var titles: [String] { Names.split(names) }
    var problem: String? {
        if titles.isEmpty { return t("이름을 적으세요.","Give it a name.") }
        return text.isEmpty ? t("붙여넣을 글을 적으세요.","Write the text to paste.") : nil
    }
    var entry: Entry? {
        guard problem == nil, let title = titles.first else { return nil }
        let line = text.split(whereSeparator:\.isNewline).first.map(String.init) ?? ""
        return Entry(id:"snip:"+id,kind:.snip,title:title,detail:line.count > 60 ? line.prefix(60) + "…" : line,icon:.symbol("text.quote"),action:.paste(text),
                     fields:titles.map(Field.init),own:titles.map(Search.normalize))
    }
    /// What stands in the text for something that is only known when it is pasted.
    static let slots = [("{날짜}","{date}"),("{시간}","{time}"),("{요일}","{weekday}"),("{클립보드}","{clipboard}")]
    /// The text as it is pasted. What was copied goes in last, so that a slot in it stays as it was written.
    static func filled(_ text: String, copied: String?, now: Date = Date(), zone: TimeZone = .current) -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier:Tongue.english ? "en_US" : "ko_KR")
        format.timeZone = zone
        func shows(_ form: String) -> String { format.dateFormat = form; return format.string(from:now) }
        let values: [String] = [shows(Tongue.english ? "MMMM d, yyyy" : "yyyy년 M월 d일"),shows("HH:mm"),shows("EEEE"),copied ?? ""]
        var out = text
        for (slot,value) in zip(slots,values) {
            out = out.replacingOccurrences(of:slot.0,with:value).replacingOccurrences(of:slot.1,with:value)
        }
        return out
    }
}

/// Emoji by name. macOS has their names in Korean and English, so none are kept here.
enum Emoji {
    struct One { let text: String; let name: String; let fields: [Field] }
    private static let folder = "/System/Library/PrivateFrameworks/CoreEmoji.framework/Resources"
    /// What people call them, which is seldom what they are named.
    static let usual: [(String,[String])] = [
        ("👍",["좋아요","최고","따봉","ok","like","thumbs up"]),("❤️",["하트","사랑","love","heart"]),("😂",["ㅋㅋ","웃겨","폭소","lol"]),("😊",["미소","스마일","smile"]),("🙏",["감사","부탁","기도","thanks","please"]),
        ("🎉",["축하","파티","congrats","party"]),("😭",["ㅠㅠ","눈물","오열","슬픔","cry"]),("🔥",["불","핫","fire"]),("👏",["박수","짝짝","clap"]),("✅",["체크","완료","확인","done","check"]),("🤔",["생각","고민","흠","thinking"]),
        ("😅",["땀","머쓱","sweat"]),("👀",["눈","봐","구경","eyes"]),("💪",["힘","파이팅","화이팅","근육","strong"]),("🚀",["로켓","출시","배포","ship","rocket"]),("🐶",["강아지","개","멍멍이","닥스","dog"]),("🎂",["생일","케이크","birthday"]),
        ("😍",["반함","최애","love eyes"]),("😎",["멋짐","선글라스","cool"]),("🥲",["웃픈"]),("💯",["백점","만점","100"]),("✨",["반짝","sparkles"]),("⚠️",["경고","주의","warning"]),("❌",["엑스","취소","아니","no","x"]),("🙌",["만세","야호"]),("👋",["안녕","인사","hi","bye"]),
        ("🙇",["죄송","사과","꾸벅","sorry"]),("☕️",["커피","coffee"]),("🍻",["건배","맥주","회식","beer"]),("💡",["아이디어","전구","idea"]),("📌",["고정","압정","pin"]),("🐛",["버그","벌레","bug"]),
    ]
    static let all: [One] = {
        func names(_ language: String) -> [String:String] {
            (try? Data(contentsOf:URL(fileURLWithPath:"\(folder)/\(language).lproj/AppleName.strings"))).flatMap { try? PropertyListSerialization.propertyList(from:$0,format:nil) as? [String:String] } ?? [:]
        }
        let korean = names("ko"), english = names("en"), called = Dictionary(usual,uniquingKeysWith:+), first = usual.map(\.0)
        // Without the names of macOS, those above are left.
        let rest: [String] = Set(korean.keys).union(english.keys).subtracting(first).sorted()
        return (first + rest).map { text -> One in
            let one = korean[text], two = english[text], words = called[text] ?? []
            let own: String? = Tongue.english ? two ?? one : one ?? two
            let name: String = own ?? words.first ?? text
            var others: [String] = [name]
            for other in [one,two] { if let other, other != name { others.append(other) } }
            return One(text:text,name:name,fields:(others + words).map { Field($0) })
        }
    }()
    /// What is asked for after 이모지 or a colon, or nil when emoji are not asked for.
    static func asked(_ typed: String) -> String? {
        if typed.hasPrefix(":") { return typed.dropFirst().trimmingCharacters(in:.whitespaces) }
        let words = typed.split(maxSplits:1,whereSeparator:\.isWhitespace)
        guard let first = words.first, ["이모지","emoji","dlahwl"].contains(first.lowercased()), words.count == 2 || typed.last?.isWhitespace == true else { return nil }
        return words.count == 2 ? words[1].trimmingCharacters(in:.whitespaces) : ""
    }
    static func find(_ word: String, most: Int = 40) -> [Entry] {
        let query = Query(word)
        guard !query.isEmpty else { return all.prefix(usual.count).map(entry) }
        var found = [(one: One, score: Double, place: Int)]()
        for (place,one) in all.enumerated() { if let score = Rank.score(query,one.fields) { found.append((one,score,place)) } }
        found.sort { $0.score != $1.score ? $0.score > $1.score : $0.place < $1.place }
        return found.prefix(most).map { entry($0.one) }
    }
    private static func entry(_ one: One) -> Entry {
        Entry(id:"emoji:"+one.text,kind:.emoji,title:one.name,detail:"",icon:.text(one.text),action:.paste(one.text),fields:one.fields)
    }
    static let command = Entry(id:"command:emoji",kind:.command,title:t("이모지 찾기","Find Emoji"),detail:"DachsRun",icon:.symbol("face.smiling"),action:.type(t("이모지 ","emoji ")),
                               fields:["이모지 찾기","이모티콘","Find Emoji"].map(Field.init))
}
