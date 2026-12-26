import Foundation

/// How well an entry answers what was typed, from 0 to about 100.
enum Rank {
    static func score(_ query: Query, _ fields: [Field]) -> Double? {
        guard !query.isEmpty else { return nil }
        var total = 0.0
        for (term,other) in zip(query.terms,query.other) {
            var best = 0.0
            for (index,field) in fields.enumerated() {
                // The name shown counts a little more than the other names.
                let less = index == 0 ? 0.0 : 4
                if let value = value(term,field) { best = max(best,value-less) }
                // The keys as typed come first, then the same keys with the other input source on.
                if let other, let value = value(other,field) { best = max(best,value-less-10) }
            }
            guard best > 0 else { return nil }
            total += best
        }
        return total/Double(query.terms.count)
    }
    private static func value(_ term: Term, _ field: Field) -> Double? {
        let units = field.units
        guard !term.units.isEmpty, !units.isEmpty else { return nil }
        var best: Double?
        for hit in term.all(in:units) {
            var value: Double
            if hit.lowerBound == 0 { value = hit.count == units.count ? 100 : 82 }
            else if field.starts.contains(hit.lowerBound) { value = 66 }
            // One letter somewhere inside a word says nothing.
            else if term.units.count > 1 { value = 46 }
            else { continue }
            // ㅅㅈ names 설정, but 설정 as typed names it better.
            if !units[hit].elementsEqual(term.units) { value -= 6 }
            value += 4*Double(hit.count)/Double(units.count)
            best = max(best ?? 0,value)
        }
        // vsc for Visual Studio Code.
        if term.units.count > 1, !term.hangul, field.starts.count >= term.units.count {
            let initials = field.initials
            if initials.starts(with:term.units) { best = max(best ?? 0,initials.count == term.units.count ? 74 : 62) }
        }
        if best == nil, chain(term.units,field) || shortened(term.units,field) { best = 56 }
        return best
    }
    /// vscode for Visual Studio Code and gchrome for Google Chrome: the beginnings of words, one after another, from the first word on.
    /// One of them has to be longer, or any three letters would name some title.
    private static func chain(_ typed: [UInt16], _ field: Field) -> Bool {
        let units = field.units, starts = field.starts
        guard typed.count >= 4, typed.count <= 24, starts.count > 1, starts.count <= 6, starts[0] == 0 else { return false }
        func fits(_ at: Int, _ word: Int, _ long: Bool) -> Bool {
            if at == typed.count { return long }
            for next in word..<starts.count where at > 0 || next == 0 {
                let end = next+1 < starts.count ? starts[next+1] : units.count
                var count = 0
                while at+count < typed.count, starts[next]+count < end, typed[at+count] == units[starts[next]+count] { count += 1 }
                while count > 0 { if fits(at+count,next+1,long || count >= 3) { return true }; count -= 1 }
            }
            return false
        }
        return fits(0,0,false)
    }
    /// 카톡 for 카카오톡 and 포샵 for 포토샵: whole syllables left out of one word, but not the first.
    private static func shortened(_ typed: [UInt16], _ field: Field) -> Bool {
        guard typed.count >= 2, typed.count <= 4, typed.allSatisfy(Hangul.isSyllable) else { return false }
        for (index,start) in field.starts.enumerated() {
            let word = field.units[start..<(index+1 < field.starts.count ? field.starts[index+1] : field.units.count)]
            guard word.count > typed.count, word.count <= 7, word.first == typed[0], word.allSatisfy(Hangul.isSyllable) else { continue }
            var rest = typed[...]
            for unit in word where unit == rest.first { rest.removeFirst() }
            if rest.isEmpty { return true }
        }
        return false
    }

    // MARK: - Slips of the finger

    /// How well an entry answers a search with a letter wrong, left out, added or swapped. Asked only when nothing fits as typed.
    static func near(_ query: Query, _ fields: [Field]) -> Double? {
        guard !query.isEmpty else { return nil }
        var total = 0.0
        for (term,other) in zip(query.terms,query.other) {
            var best = 0.0
            for field in fields {
                // The other words of the search may be right.
                for form in [term,other].compactMap({ $0 }) { best = max(best,value(form,field) ?? 0,slip(form.letters,field)) }
            }
            guard best > 0 else { return nil }
            total += best
        }
        return total/Double(query.terms.count)
    }
    /// One slip in five letters or more, two in ten. 계선기 has seven: ㄱㅖㅅㅓㄴㄱㅣ.
    /// Hangul needs six, since a word of two syllables is soon another word: 크림 is no 크롬.
    private static func slip(_ typed: [UInt16], _ field: Field) -> Double {
        guard typed.count >= (Hangul.isConsonant(typed.first ?? 0) ? 6 : 5), typed.count <= 40 else { return 0 }
        let most = typed.count >= 10 ? 2 : 1
        var best = 0.0
        for start in field.starts {
            let word = Array(Hangul.jamo(field.units[start...]).prefix(typed.count+most))
            // Nearly everyone gets the first letter right, and without it too much looks alike.
            guard word.count+most >= typed.count, word.first == typed[0] else { continue }
            let (slips,whole) = distance(typed,word)
            guard slips <= most else { continue }
            best = max(best,(whole ? 44 : 38)-6*Double(slips)-(start == 0 ? 0 : 3))
        }
        return best
    }
    /// The fewest slips between what was typed and the word or its beginning, and whether the whole word was typed.
    /// Two letters that changed places are one slip.
    private static func distance(_ a: [UInt16], _ b: [UInt16]) -> (Int,Bool) {
        var before = [Int](), last = Array(0...b.count)
        for i in 1...a.count {
            var row = [i]
            for j in stride(from:1,through:b.count,by:1) {
                var cost = min(last[j]+1,row[j-1]+1,last[j-1]+(a[i-1] == b[j-1] ? 0 : 1))
                if i > 1, j > 1, a[i-1] == b[j-2], a[i-2] == b[j-1] { cost = min(cost,before[j-2]+1) }
                row.append(cost)
            }
            (before,last) = (last,row)
        }
        let least = last.min() ?? a.count
        return (least,last[b.count] == least)
    }
}

/// What was opened before. A count loses half its weight every two weeks, so that old habits fade.
struct Habits: Codable, Equatable {
    struct Use: Codable, Equatable { var weight: Double; var last: Date }
    struct Pick: Codable, Equatable { var id: String; var last: Date }
    private(set) var uses = [String:Use]()
    /// The entry that was chosen last for what was typed.
    private(set) var picks = [String:Pick]()
    static let half = 14.0*86400
    static let limit = 300
    var isEmpty: Bool { uses.isEmpty && picks.isEmpty }

    static func key(_ text: String) -> String { String(decoding:Search.normalize(text),as:UTF16.self) }
    func weight(_ id: String, now: Date = Date()) -> Double {
        guard let use = uses[id] else { return 0 }
        return use.weight*pow(0.5,max(0,now.timeIntervalSince(use.last))/Self.half)
    }
    func bonus(_ id: String, _ text: String, now: Date = Date()) -> Double {
        min(22,8*log2(1+weight(id,now:now))) + (picks[Self.key(text)]?.id == id ? 45 : 0)
    }
    mutating func note(_ id: String, _ text: String, now: Date = Date()) {
        uses[id] = Use(weight:weight(id,now:now)+1,last:now)
        let key = Self.key(text)
        if !key.isEmpty, key.utf16.count <= 40 { picks[key] = Pick(id:id,last:now) }
        if uses.count > Self.limit, let old = uses.min(by:{ $0.value.last < $1.value.last })?.key { uses[old] = nil }
        if picks.count > Self.limit, let old = picks.min(by:{ $0.value.last < $1.value.last })?.key { picks[old] = nil }
    }
    func knows(_ id: String) -> Bool { uses[id] != nil || picks.values.contains { $0.id == id } }
    mutating func forget(_ id: String) {
        uses[id] = nil
        picks = picks.filter { $0.value.id != id }
    }
    static func load(_ store: UserDefaults) -> Habits {
        store.data(forKey:"habits").flatMap { try? JSONDecoder().decode(Habits.self,from:$0) } ?? Habits()
    }
    func save(_ store: UserDefaults) {
        if isEmpty { store.removeObject(forKey:"habits") } else { store.set(try? JSONEncoder().encode(self),forKey:"habits") }
    }
}
