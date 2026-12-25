import Foundation

/// Sums typed into the search. Knows 만, 억 and 조, since prices are read that way.
enum Calc {
    /// The result, or nil when the text is no sum. A number alone is not one, but 3만 5천 is.
    static func value(_ text: String) -> Decimal? {
        // 2026-12-25 is a date.
        guard text.count <= 200, text.range(of:#"^\s*\d{4}-\d{1,2}-\d{1,2}\s*$"#,options:.regularExpression) == nil else { return nil }
        if let share = share(text) { return share }
        var reader = Reader(text)
        guard let result = reader.sum(), reader.done, reader.worked, !result.number.isNaN else { return nil }
        return result.number
    }
    private static let shares: [(NSRegularExpression,Int?)] = ([(#"^(.+?)\s*의\s*([\d.]+)\s*[%％]$"#,0),(#"^([\d.]+)\s*[%％]\s*of\s+(.+)$"#,nil),(#"^(.+?)(?:\s+|\s*에서\s*)([\d.]+)\s*[%％]\s*(?:할인|세일|빼기|인하|감소|off)$"#,-1),
                                 (#"^(.+?)(?:\s+|\s*에서\s*)([\d.]+)\s*[%％]\s*(?:인상|추가|더하기|증가)$"#,1)] as [(String,Int?)]).map { (try! NSRegularExpression(pattern:$0.0,options:.caseInsensitive),$0.1) }
    /// Shares as they are said: 3만원의 20%, 15% of 80, 3만원 20% 할인.
    private static func share(_ text: String) -> Decimal? {
        let text = text.trimmingCharacters(in:.whitespaces)
        guard text.contains(where:{ "%％".contains($0) }) else { return nil }
        for (form,way) in shares {
            guard let match = form.firstMatch(in:text,range:NSRange(text.startIndex...,in:text)), let one = Range(match.range(at:1),in:text), let two = Range(match.range(at:2),in:text) else { continue }
            // In English the share comes first.
            var whole = Reader(String(text[way == nil ? two : one])), share = Reader(String(text[way == nil ? one : two]))
            guard let base = whole.sum(), whole.done, !base.percent, let rate = share.sum(), share.done else { continue }
            let some = base.number*rate.number/100
            guard let way, way != 0 else { return some }
            return way < 0 ? base.number-some : base.number+some
        }
        return nil
    }
    static func show(_ value: Decimal, grouped: Bool = true) -> String {
        let format = NumberFormatter()
        format.locale = Locale(identifier:"en_US_POSIX")
        format.numberStyle = .decimal
        format.usesGroupingSeparator = grouped
        format.maximumFractionDigits = 10
        format.minimumIntegerDigits = 1
        let text = format.string(from:value as NSDecimalNumber) ?? "\(value)"
        // Too small to show in ten places would read as nothing at all.
        return (text == "0" || text == "-0") && value != 0 ? "\(value)" : text
    }
    /// 1억 2,000만, for a whole number of 만 or more.
    static func korean(_ value: Decimal) -> String? {
        guard value >= 10_000, value < Decimal(sign:.plus,exponent:16,significand:1), value.exponent >= 0 || value == whole(value) else { return nil }
        var rest = (whole(value) as NSDecimalNumber).uint64Value, parts = [String]()
        for (unit,name) in [(1_0000_0000_0000,"조"),(1_0000_0000,"억"),(1_0000,"만"),(1,"")] as [(UInt64,String)] where rest >= unit {
            parts.append(show(Decimal(rest/unit)) + name)
            rest %= unit
        }
        return parts.joined(separator:" ")
    }
    private static func whole(_ value: Decimal) -> Decimal {
        var from = value, to = Decimal()
        NSDecimalRound(&to,&from,0,.down)
        return to
    }

    private struct Part { var number: Decimal; var percent = false }
    private struct Reader {
        private let letters: [Character]
        private var at = 0, depth = 0
        /// Something was worked out, so that the answer says more than what was typed.
        private(set) var worked = false
        var done: Bool { at == letters.count }
        init(_ text: String) {
            let same: [Character:Character] = ["×":"*","÷":"/","−":"-","–":"-","（":"(","）":")","＋":"+","％":"%"]
            letters = text.filter { !$0.isWhitespace }.map { same[$0] ?? $0 }
        }
        private mutating func take(_ wanted: String) -> Character? {
            guard at < letters.count, wanted.contains(letters[at]) else { return nil }
            defer { at += 1 }
            return letters[at]
        }
        mutating func sum() -> Part? {
            guard var left = product() else { return nil }
            while let sign = take("+-") {
                guard let right = product() else { return nil }
                // 30000 + 10% adds a tenth of the 30000, as on any calculator.
                let amount = right.percent && !left.percent ? left.number*right.number : right.number
                left = Part(number:sign == "+" ? left.number+amount : left.number-amount,percent:left.percent && right.percent)
                worked = true
            }
            return left
        }
        private mutating func product() -> Part? {
            guard var left = power() else { return nil }
            while let sign = take("*/") {
                guard let right = power(), sign == "*" || right.number != 0 else { return nil }
                left = Part(number:sign == "*" ? left.number*right.number : left.number/right.number)
                worked = true
            }
            return left
        }
        private mutating func power() -> Part? {
            if take("-") != nil {
                guard depth < 50 else { return nil }
                depth += 1
                defer { depth -= 1 }
                guard let part = power() else { return nil }
                return Part(number:-part.number,percent:part.percent)
            }
            guard var base = single() else { return nil }
            if take("^") != nil {
                guard let up = single(), up.number >= 0, up.number <= 200, up.number == Calc.whole(up.number) else { return nil }
                base = Part(number:pow(base.number,(up.number as NSDecimalNumber).intValue))
                worked = true
            }
            return base
        }
        private mutating func single() -> Part? {
            var part: Part
            if take("(") != nil {
                guard depth < 50 else { return nil }
                depth += 1
                defer { depth -= 1 }
                guard let inside = sum(), take(")") != nil else { return nil }
                part = inside
            } else {
                guard let number = number() else { return nil }
                part = Part(number:number)
            }
            if take("%") != nil { part = Part(number:part.number/100,percent:true); worked = true }
            return part
        }
        /// Digits, and the units that follow them: 1억 2천만 is (1)억 (2천)만.
        private mutating func number() -> Decimal? {
            var total = Decimal(0), section = Decimal(0), found = false
            let small: [Character:Decimal] = ["십":10,"백":100,"천":1000], large: [Character:Decimal] = ["만":10_000,"억":100_000_000,"조":1_000_000_000_000]
            var ceiling: Decimal?
            while let digits = digits() {
                found = true
                let named = at < letters.count ? small[letters[at]] : nil
                section += digits*(named ?? 1)
                if named != nil { at += 1; worked = true }
                guard at < letters.count, let unit = large[letters[at]] else {
                    // Only a unit joins one number to the next.
                    if named == nil { break }
                    continue
                }
                // 3만 2억 is no number.
                if let ceiling, unit >= ceiling { return nil }
                ceiling = unit
                total += section*unit
                section = 0
                at += 1
                worked = true
            }
            // 원 after a price says nothing new.
            if found, at < letters.count, letters[at] == "원" { at += 1 }
            return found ? total+section : nil
        }
        private mutating func digits() -> Decimal? {
            var text = "", point = false
            let start = at
            while at < letters.count {
                let c = letters[at]
                if c.isASCII, c.isNumber { text.append(c) }
                else if c == ".", !point { text.append(c); point = true }
                // A comma counts only between digits.
                else if c == ",", !text.isEmpty, !point, at+1 < letters.count, letters[at+1].isASCII, letters[at+1].isNumber {}
                else { break }
                at += 1
            }
            // 010-1234-5678 is a phone number.
            let phone = text.count > 1 && text.hasPrefix("0") && !text.hasPrefix("0.")
            guard text.contains(where:\.isNumber), !phone, let value = Decimal(string:text,locale:Locale(identifier:"en_US_POSIX")) else { at = start; return nil }
            return value
        }
    }
}
