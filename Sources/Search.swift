import Foundation

/// Hangul as numbers: a syllable is 0xAC00 + (initial*21 + vowel)*28 + final.
enum Hangul {
    static let initials = Array("ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ".utf16)
    private static let vowels = Array("ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ".utf16)
    private static let finals = [0] + Array("ㄱㄲㄳㄴㄵㄶㄷㄹㄺㄻㄼㄽㄾㄿㅀㅁㅂㅄㅅㅆㅇㅈㅊㅋㅌㅍㅎ".utf16)
    /// Finals of two letters, as the final that comes first and the letter that follows.
    private static let pairs: [Int:(Int,UInt16)] = {
        let raw: [(Int,Int,String)] = [(3,1,"ㅅ"),(5,4,"ㅈ"),(6,4,"ㅎ"),(9,8,"ㄱ"),(10,8,"ㅁ"),(11,8,"ㅂ"),(12,8,"ㅅ"),(13,8,"ㅌ"),(14,8,"ㅍ"),(15,8,"ㅎ"),(18,17,"ㅅ")]
        return Dictionary(uniqueKeysWithValues:raw.map { ($0.0,($0.1,$0.2.utf16.first!)) })
    }()
    /// Vowels that are still open while typing: ㅗ may become ㅘ, ㅙ or ㅚ.
    private static let wider: [Int:[Int]] = [8:[9,10,11],13:[14,15,16],18:[19]]

    /// Whether any syllable or letter of Hangul is in it.
    static func has(_ text: String) -> Bool { text.unicodeScalars.contains { (0xAC00...0xD7A3).contains($0.value) || (0x1100...0x11FF).contains($0.value) || (0x3131...0x318E).contains($0.value) } }
    /// Every syllable taken apart: 계산 is ㄱㅖㅅㅏㄴ. What is no syllable stays as it is.
    static func jamo(_ units: ArraySlice<UInt16>) -> [UInt16] {
        units.flatMap { c -> [UInt16] in
            guard isSyllable(c) else { return [c] }
            let place = Int(c - 0xAC00), final = finals[place%28]
            return [initials[place/588],vowels[place%588/28]] + (final == 0 ? [] : [final])
        }
    }
    static func isSyllable(_ c: UInt16) -> Bool { c >= 0xAC00 && c <= 0xD7A3 }
    static func isConsonant(_ c: UInt16) -> Bool { c >= 0x3131 && c <= 0x314E }
    static func isVowel(_ c: UInt16) -> Bool { c >= 0x314F && c <= 0x3163 }
    @inline(__always) static func initial(_ c: UInt16) -> UInt16 { isSyllable(c) ? initials[Int(c - 0xAC00)/588] : c }

    /// One typed letter against one letter of the text. A lone consonant stands for every syllable it starts.
    @inline(__always) static func same(_ typed: UInt16, _ c: UInt16) -> Bool {
        typed == c || (isConsonant(typed) && isSyllable(c) && initial(c) == typed)
    }
    /// The last typed syllable may be unfinished: 깋 is on the way to 기획. Returns how many letters it covers.
    static func open(_ typed: UInt16, _ c: UInt16, _ next: UInt16?) -> Int? {
        if same(typed,c) { return 1 }
        guard isSyllable(typed), isSyllable(c) else { return nil }
        let a = Int(typed - 0xAC00), b = Int(c - 0xAC00)
        let final = a%28
        if final == 0 {
            guard a/588 == b/588 else { return nil }
            let typedVowel = a/28%21, vowel = b/28%21
            return typedVowel == vowel || wider[typedVowel]?.contains(vowel) == true ? 1 : nil
        }
        guard a/28 == b/28 else { return nil }
        if let pair = pairs[b%28], pair.0 == final { return 1 }
        guard let next else { return nil }
        if b%28 == 0, initial(next) == finals[final] { return 2 }
        if let pair = pairs[final], pair.0 == b%28, initial(next) == pair.1 { return 2 }
        return nil
    }
    /// Input methods may join ㄱㅅ into ㄳ while initials are typed.
    static func split(_ c: UInt16) -> [UInt16] {
        guard isConsonant(c), let index = finals.firstIndex(of:c), let pair = pairs[index] else { return [c] }
        return [finals[pair.0],pair.1]
    }

    /// 로 after a vowel or ㄹ and 으로 after any other letter: 라이트로, 자동으로, 데스크탑 3으로. A digit counts as it is read.
    static func toward(_ text: String) -> String {
        guard let last = text.precomposedStringWithCanonicalMapping.utf16.last else { return "로" }
        return isSyllable(last) && ![0,8].contains(Int(last - 0xAC00)%28) || "036".utf16.contains(last) ? "으로" : "로"
    }

    // Two-set keyboard, for a word typed while the wrong input source was on.
    private static let keys: [Character:UInt16] = Dictionary(uniqueKeysWithValues:zip(
        Array("rRseEfaqQtTdwWczxvgkoiOjpuPhynbml"),Array("ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎㅏㅐㅑㅒㅓㅔㅕㅖㅗㅛㅜㅠㅡㅣ".utf16)))
    private static let letters = Dictionary(uniqueKeysWithValues:keys.map { ($1,String($0)) })
    private static let blends: [[Int]:Int] = [[8,0]:9,[8,1]:10,[8,20]:11,[13,4]:14,[13,5]:15,[13,20]:16,[18,20]:19]

    static func fromKeys(_ typed: String) -> String? {
        let jamo = typed.map { keys[$0] ?? keys[Character($0.lowercased())] ?? $0.utf16.first ?? 0 }
        var out = [UInt16](), i = 0
        func vowel(_ at: Int) -> Int? { at < jamo.count ? vowels.firstIndex(of:jamo[at]) : nil }
        while i < jamo.count {
            guard let start = initials.firstIndex(of:jamo[i]), var middle = vowel(i+1) else { out.append(jamo[i]); i += 1; continue }
            i += 2
            if let next = vowel(i), let both = blends[[middle,next]] { middle = both; i += 1 }
            var end = 0
            if i < jamo.count, isConsonant(jamo[i]), vowel(i+1) == nil, let one = finals.firstIndex(of:jamo[i]) {
                end = one
                i += 1
                if i < jamo.count, vowel(i+1) == nil, let two = pairs.first(where:{ $0.value.0 == one && $0.value.1 == jamo[i] }) { end = two.key; i += 1 }
            }
            out.append(UInt16(0xAC00 + (start*21 + middle)*28 + end))
        }
        guard out.contains(where:isSyllable), !out.contains(where:isVowel) else { return nil }
        return String(utf16CodeUnits:out,count:out.count)
    }
    static func toKeys(_ typed: String) -> String? {
        var out = ""
        func add(_ c: UInt16) {
            if let key = letters[c] { out += key; return }
            if let index = finals.firstIndex(of:c), let pair = pairs[index] { add(finals[pair.0]); add(pair.1); return }
            if let index = vowels.firstIndex(of:c), let pair = blends.first(where:{ $0.value == index }) { pair.key.forEach { add(vowels[$0]) } }
        }
        var found = false
        for c in typed.utf16 {
            if isSyllable(c) {
                let n = Int(c - 0xAC00)
                add(initials[n/588]); add(vowels[n/28%21])
                if n%28 > 0 { add(finals[n%28]) }
                found = true
            } else if isConsonant(c) || isVowel(c) { add(c); found = true }
            else if c < 128 { out.append(Character(UnicodeScalar(UInt8(c)))) }
            else { return nil }
        }
        return found ? out : nil
    }
}

/// One word of a search.
struct Term {
    let units: [UInt16]
    /// The same as they are pressed on the keyboard, to be compared letter by letter.
    var letters: [UInt16] { Hangul.jamo(units[...]) }
    let hangul: Bool
    init(_ word: String) {
        units = Search.normalize(word).flatMap(Hangul.split)
        hangul = units.contains { Hangul.isSyllable($0) || Hangul.isConsonant($0) }
    }
    /// The first place where the word is found.
    func find(in text: [UInt16]) -> Range<Int>? { find(in:text,from:0,exact:true) }
    /// Every place where the word is found, one after another.
    func all(in text: [UInt16]) -> [Range<Int>] {
        var found = [Range<Int>](), from = 0
        // Hangul is read letter by letter here, since 기 names 긴 as well and the letters as typed would step over it.
        while let hit = find(in:text,from:from,exact:!hangul) { found.append(hit); from = hit.upperBound }
        return found
    }
    private func find(in text: [UInt16], from: Int, exact: Bool) -> Range<Int>? {
        let count = units.count
        guard count > 0, from < text.count else { return nil }
        return text.withUnsafeBufferPointer { text in
            units.withUnsafeBufferPointer { word in
                if exact, let hit = Self.exact(word,text,from) { return hit }
                guard hangul else { return nil }
                let last = count-1
                var start = from
                while start + last < text.count {
                    var i = 0
                    while i < last && Hangul.same(word[i],text[start+i]) { i += 1 }
                    if i == last {
                        let at = start+last
                        if let covered = Hangul.open(word[last],text[at],at+1 < text.count ? text[at+1] : nil) { return start..<at+covered }
                    }
                    start += 1
                }
                return nil
            }
        }
    }
    private static func exact(_ word: UnsafeBufferPointer<UInt16>, _ text: UnsafeBufferPointer<UInt16>, _ start: Int) -> Range<Int>? {
        var from = start
        while from + word.count <= text.count {
            let base = UnsafeRawPointer(text.baseAddress! + from)
            guard let hit = memmem(base,(text.count-from)*2,word.baseAddress!,word.count*2) else { return nil }
            let offset = UnsafeRawPointer(hit) - base
            if offset%2 == 0 { return from+offset/2..<from+offset/2+word.count }
            // Half of one letter and half of the next looked like a match.
            from += offset/2+1
        }
        return nil
    }
}

struct Query {
    let terms: [Term]
    /// The same words typed with the other input source on.
    let other: [Term?]
    var isEmpty: Bool { terms.isEmpty }
    init(_ text: String) {
        let all = text.precomposedStringWithCanonicalMapping.split(whereSeparator:\.isWhitespace).map(String.init)
        // The mark in Privacy & Security names nothing by itself.
        let spoken = all.filter { $0.contains { $0.isLetter || $0.isNumber } }, words = spoken.isEmpty ? all : spoken
        terms = words.map(Term.init)
        other = words.map { word in
            guard word.count >= 2 else { return nil }
            let ascii = word.utf8.allSatisfy { $0 < 128 }
            return (ascii ? Hangul.fromKeys(word) : Hangul.toKeys(word)).map(Term.init)
        }
    }
}

enum Search {
    /// Without spaces, so that 시스템설정 finds 시스템 설정.
    static func normalize(_ text: String) -> [UInt16] {
        text.precomposedStringWithCanonicalMapping.lowercased().utf16.filter { !isSpace($0) }
    }
    static func isSpace(_ c: UInt16) -> Bool {
        c == 32 || (c >= 9 && c <= 13) || c == 0xA0 || c == 0x3000 || (c >= 0x2000 && c <= 0x200B) || c == 0x2028 || c == 0x2029
    }
    /// Every part of a text that the search words name, as character offsets.
    static func marks(_ query: Query, in text: String) -> [Range<Int>] {
        guard !query.isEmpty else { return [] }
        var units = [UInt16](), places = [Int]()
        for (offset,c) in text.enumerated() {
            for unit in normalize(String(c)) { units.append(unit); places.append(offset) }
        }
        var joined = [Range<Int>]()
        // The other input source counts only for a word that is not there as typed.
        let found = zip(query.terms,query.other).flatMap { term,other -> [Range<Int>] in
            let direct = term.all(in:units)
            return direct.isEmpty ? other?.all(in:units) ?? [] : direct
        }.map { places[$0.lowerBound]..<places[$0.upperBound-1]+1 }.sorted { $0.lowerBound < $1.lowerBound }
        for range in found {
            if let last = joined.last, range.lowerBound <= last.upperBound {
                joined[joined.count-1] = last.lowerBound..<max(last.upperBound,range.upperBound)
            } else { joined.append(range) }
        }
        return joined
    }
}
