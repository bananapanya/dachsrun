import AppKit
import CoreServices

/// What a word means, from the dictionaries of macOS: 뜻 apple, serendipity 뜻, 사과 영어로. They lie on this Mac, so nothing is sent.
enum Words {
    /// What was asked, and whether only a dictionary between two languages answers it.
    struct Asked: Equatable { let word: String; var pair = false }
    /// One entry of a dictionary: the word, how it is said, and what it means without the examples.
    struct Sense: Equatable {
        /// With its Chinese letters, which tell it from others that are written alike: 사과 (沙果).
        let word: String, sound: String, text: String
        /// What the Dictionary app is asked for.
        var name: String { word.range(of:" (").map { String(word[..<$0.lowerBound]) } ?? word }
    }

    private static let before = ["뜻","Emt","define"], after = ["뜻","뜻은","뜻이","의미","Emt","meaning"], pair = ["영어로","duddjfh"]
    static func asked(_ typed: String) -> Asked? {
        let words = typed.precomposedStringWithCanonicalMapping.split(whereSeparator:\.isWhitespace).map(String.init)
        // Emt is 뜻 with the other input source on, but EMT and emt are words of their own.
        func names(_ word: String, _ names: [String]) -> Bool { names.contains(word) || word != "emt" && word != "EMT" && names.contains(word.lowercased()) }
        guard words.count >= 2, let first = words.first, let last = words.last else { return nil }
        let asked = names(last,pair) ? Asked(word:words.dropLast().joined(separator:" "),pair:true)
            : names(first,before) ? Asked(word:words.dropFirst().joined(separator:" "))
            : names(last,after) ? Asked(word:words.dropLast().joined(separator:" ")) : nil
        return asked.flatMap { $0.word.count <= 60 && $0.word.contains(where:\.isLetter) ? $0 : nil }
    }
    static let command = Entry(id:"command:words",kind:.command,title:t("단어 뜻 찾기","Define a Word"),detail:"DachsRun",icon:.symbol("character.book.closed"),action:.type(t("뜻 ","define ")),
                               fields:(Tongue.both("단어 뜻 찾기","Define a Word") + ["영어 사전","국어 사전","Dictionary"]).map(Field.init))

    // MARK: - Rows

    /// The word is known already, so its row says what it means. ↩ opens all of it in the Dictionary app.
    static func entries(_ found: [Sense]) -> [Entry] {
        found.enumerated().map { place,sense in
            Entry(id:"word:\(place)",kind:.word,title:sense.word,detail:sense.text,icon:.symbol("character.book.closed"),action:.word(sense.name,sense.text),note:sense.sound)
        }
    }
    /// For a word that is in none of them. The app may have more of them to turn on.
    static func missing(_ asked: Asked) -> Entry {
        Entry(id:"word:none",kind:.link,title:t("‘\(asked.word)’ 뜻을 찾지 못했습니다","No definition of “\(asked.word)”"),detail:t("사전 앱에서 찾기","Look in Dictionary"),icon:.symbol("character.book.closed"),action:.word(asked.word,""))
    }
    /// While the dictionaries are read, so that ↩ does not send the word to the web.
    static func waiting(_ asked: Asked) -> Entry {
        Entry(id:"word:wait",kind:.link,title:t("‘\(asked.word)’ 뜻","Definition of “\(asked.word)”"),detail:t("사전 앱에서 찾기","Look in Dictionary"),icon:.symbol("character.book.closed"),action:.word(asked.word,""))
    }
    /// Opens the Dictionary app at a word.
    static func page(_ word: String) -> URL? {
        // A slash would begin the name of another part of the address.
        word.addingPercentEncoding(withAllowedCharacters:.alphanumerics).flatMap { URL(string:"dict://" + $0) }
    }

    // MARK: - Reading an entry

    /// Kinds of words as the Korean dictionaries write them, right against what follows.
    private static let kind = try! NSRegularExpression(pattern:#"^((?:의존 명사|대명사|명사|수사|관형사|부사|감탄사|조사|자동사|타동사|조동사|동사|보조 형용사|형용사|접두사|접미사|전치사|접속사|관사|어미)(?:\s?[\[(（][^\])）]{1,24}[\])）])*)\s*(?=\S)"#)
    private static let number = try! NSRegularExpression(pattern:#"(?:^|(?<=[\s.)\]]))\d{1,2}\.(?=\D)\s*|\s*[①-⑳]\s*"#)
    private static let extra = try! NSRegularExpression(pattern:#"^〔√[^〕]*〕\s*"#)
    /// Where the examples of a meaning begin.
    private static let examples = ["▸","숙어","관용구","파생어"]
    private static let most = 240
    /// The text of an entry begins with the word itself, often with marks in it: ap·ple | ǽpl | 명사1.사과. The title is that word without marks.
    static func sense(_ text: String, title: String) -> Sense? {
        let text = text.split(whereSeparator:\.isWhitespace).joined(separator:" ")
        var rest = text[...], word = "", sound = ""
        // The letters of the title, whatever stands between them.
        var wanted = Search.normalize(title).filter { c in UnicodeScalar(c).map { CharacterSet.alphanumerics.contains($0) } ?? true }[...]
        while !wanted.isEmpty, let c = rest.first {
            // The mark for a long vowel counts as a letter otherwise.
            let mark = "·ː-‐•()†ˈˌ".contains(c)
            if !mark, c.isLetter || c.isNumber { let units = Search.normalize(String(c)); guard wanted.starts(with:units) else { return nil }; wanted.removeFirst(units.count) }
            rest.removeFirst()
            if !mark { word.append(c) }
        }
        guard wanted.isEmpty, !word.isEmpty else { return nil }
        func trim() { rest = rest.drop(while:\.isWhitespace) }
        trim()
        // The number of words that are written alike, and the Chinese letters of one: 달리다 1, 사과 (沙果).
        if let c = rest.first, c.isNumber, c.isASCII, rest.dropFirst().first == " " { rest.removeFirst(); trim() }
        if let open = rest.first, "(（".contains(open), let close = rest.firstIndex(where:{ ")）".contains($0) }), rest.distance(from:rest.startIndex,to:close) <= 40 {
            word += " (" + rest[rest.index(after:rest.startIndex)..<close].trimmingCharacters(in:.whitespaces) + ")"
            rest = rest[rest.index(after:close)...]
            trim()
        }
        if rest.first == "|", let close = rest.dropFirst().firstIndex(of:"|"), rest.distance(from:rest.startIndex,to:close) <= 80 {
            sound = rest[rest.index(after:rest.startIndex)..<close].trimmingCharacters(in:.whitespaces)
            rest = rest[rest.index(after:close)...]
            trim()
        }
        var body = String(rest), type = ""
        func range(_ form: NSRegularExpression) -> NSTextCheckingResult? { form.firstMatch(in:body,range:NSRange(body.startIndex...,in:body)) }
        if let match = range(kind), let named = Range(match.range(at:1),in:body), let all = Range(match.range,in:body) { type = String(body[named]); body = String(body[all.upperBound...]) }
        if let match = range(extra), let all = Range(match.range,in:body) { body = String(body[all.upperBound...]) }
        // Each meaning up to its first example.
        var parts = [String](), from = body.startIndex
        func add(_ to: String.Index) {
            var part = body[from..<to]
            for mark in examples { if let cut = part.range(of:mark) { part = part[..<cut.lowerBound] } }
            let kept = part.trimmingCharacters(in:.whitespaces)
            if kept.contains(where:\.isLetter) { parts.append(kept) }
        }
        for match in number.matches(in:body,range:NSRange(body.startIndex...,in:body)) { if let mark = Range(match.range,in:body) { add(mark.lowerBound); from = mark.upperBound } }
        add(body.endIndex)
        var meaning = parts.joined(separator:" · ")
        // An entry that is all example is better than none.
        if meaning.isEmpty { meaning = body }
        guard !meaning.isEmpty else { return nil }
        if meaning.count > most { meaning = meaning.prefix(most).trimmingCharacters(in:.whitespaces) + "…" }
        return Sense(word:word,sound:sound,text:type.isEmpty ? meaning : type + " " + meaning)
    }

    // MARK: - The dictionaries

    // macOS tells apps only of the first entry of the first dictionary: for 사과 that is a word from Buddhism, and the fruit is the fifth.
    // The calls the Dictionary app uses itself give all of them. Without them the first one has to do.
    private typealias Get = @convention(c) () -> UnsafeRawPointer?
    private typealias Part = @convention(c) (UnsafeRawPointer) -> UnsafeRawPointer?
    private typealias Records = @convention(c) (UnsafeRawPointer,UnsafeRawPointer,Int,Int) -> UnsafeRawPointer?
    private typealias Data = @convention(c) (UnsafeRawPointer,Int) -> UnsafeRawPointer?
    private struct Calls { let active: Get, name: Part, records: Records, headword: Part, data: Data }
    private static let calls: Calls? = {
        guard let lib = dlopen("/System/Library/Frameworks/CoreServices.framework/Frameworks/DictionaryServices.framework/DictionaryServices",RTLD_LAZY) else { return nil }
        func call<T>(_ name: String, _ type: T.Type) -> T? { dlsym(lib,name).map { unsafeBitCast($0,to:type) } }
        guard let active = call("DCSGetActiveDictionaries",Get.self), let name = call("DCSDictionaryGetIdentifier",Part.self), let records = call("DCSCopyRecordsForSearchString",Records.self),
              let headword = call("DCSRecordGetHeadword",Part.self), let data = call("DCSRecordCopyData",Data.self) else { return nil }
        return Calls(active:active,name:name,records:records,headword:headword,data:data)
    }()
    private static func string(_ place: UnsafeRawPointer?, owned: Bool = false) -> String? {
        guard let place else { return nil }
        let object = Unmanaged<AnyObject>.fromOpaque(place)
        return (owned ? object.takeRetainedValue() : object.takeUnretainedValue()) as? String
    }
    /// Those between two languages come first, as they answer in the language that was not asked in. Wikipedia would be asked over the internet, so it is left out.
    static func order(_ names: [String]) -> [String] {
        let names = names.filter { !$0.lowercased().contains("wikipedia") }
        return names.filter(isPair) + names.filter { !isPair($0) }
    }
    static func isPair(_ name: String) -> Bool { name.range(of:#"\.[A-Za-z_]{2,6}-[a-z]{2,3}(\.|$)"#,options:.regularExpression) != nil || name.range(of:#"\.Oxford(French|German|Italian|Russian|Spanish)$"#,options:.regularExpression) != nil }
    /// Dictionaries are read one word at a time, and the first time they take a moment to open.
    private static let queue = DispatchQueue(label:"DachsRun.words",qos:.userInitiated)
    static let limit = 12

    private static func read(_ word: String, pair: Bool) -> [Sense] {
        guard let calls, let place = calls.active() else {
            guard !pair, let text = DCSCopyTextDefinition(nil,word as CFString,CFRange(location:0,length:word.utf16.count))?.takeRetainedValue() as String? else { return [] }
            return sense(text,title:word).map { [$0] } ?? []
        }
        let list = Unmanaged<CFArray>.fromOpaque(place).takeUnretainedValue()
        var known = [String:UnsafeRawPointer](), names = [String]()
        for index in 0..<CFArrayGetCount(list) {
            guard let one = CFArrayGetValueAtIndex(list,index), let name = string(calls.name(one)), known[name] == nil else { continue }
            known[name] = one
            names.append(name)
        }
        var found = [Sense]()
        for name in order(names) where !pair || isPair(name) {
            guard let one = known[name], let place = withExtendedLifetime(word as CFString,{ calls.records(one,Unmanaged.passUnretained($0).toOpaque(),0,0) }) else { continue }
            let records = Unmanaged<CFArray>.fromOpaque(place).takeRetainedValue()
            for index in 0..<min(CFArrayGetCount(records),limit) {
                // 3 is the text without the marks of a web page.
                guard let record = CFArrayGetValueAtIndex(records,index), let headword = string(calls.headword(record)), let text = string(calls.data(record,3),owned:true) else { continue }
                // The Chinese letters in 사과 (沙果) are read from the text. In take(-)off the mark belongs to the word.
                let title = headword.range(of:" (").map { String(headword[..<$0.lowerBound]) } ?? headword
                if let sense = sense(text,title:title), !found.contains(sense) { found.append(sense) }
            }
        }
        return Array(found.prefix(limit))
    }
    /// Answers on the main thread. A word typed with the other input source on is tried as it was meant.
    static func find(_ asked: Asked, _ done: @escaping ([Sense]) -> Void) {
        queue.async {
            var found = read(asked.word,pair:asked.pair)
            if found.isEmpty, let other = asked.word.utf8.allSatisfy({ $0 < 128 }) ? Hangul.fromKeys(asked.word) : Hangul.toKeys(asked.word) { found = read(other,pair:asked.pair) }
            DispatchQueue.main.async { done(found) }
        }
    }
}
