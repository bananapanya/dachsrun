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
        return best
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
    static func load(_ store: UserDefaults) -> Habits {
        store.data(forKey:"habits").flatMap { try? JSONDecoder().decode(Habits.self,from:$0) } ?? Habits()
    }
    func save(_ store: UserDefaults) {
        if isEmpty { store.removeObject(forKey:"habits") } else { store.set(try? JSONEncoder().encode(self),forKey:"habits") }
    }
}
