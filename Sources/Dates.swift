import Foundation

/// Days counted from a date, or left until one: 100일 뒤, 3주 전, 3월 1일, 2027-03-01까지, 12월 25일 ~ 1월 3일. Worked out here, with nothing looked up.
enum Dates {
    enum Unit { case day, week, month, year }
    enum Answer: Equatable {
        case date(Date)
        /// Days left until a date, or gone since.
        case until(Date)
        case between(Date,Date)
    }
    private static let units: [(String,Unit)] = [("주일",.week),("개월",.month),("일",.day),("주",.week),("달",.month),("년",.year)]
    private static let near: [String:Int] = ["그저께":-2,"그제":-2,"어제":-1,"오늘":0,"내일":1,"모레":2,"글피":3]
    private static func calendar(_ zone: TimeZone) -> Calendar { var calendar = Calendar(identifier:.gregorian); calendar.timeZone = zone; return calendar }

    /// What the text asks for, or nil when it is something else. Spaces say nothing here.
    static func read(_ text: String, now: Date = Date(), zone: TimeZone = .current) -> Answer? {
        let calendar = calendar(zone), today = calendar.startOfDay(for:now), text = text.filter { !$0.isWhitespace }
        guard (2...40).contains(text.count) else { return nil }
        for mark in ["~","부터"] {
            guard let cut = text.range(of:mark), let first = date(String(text[..<cut.lowerBound]),today,calendar) else { continue }
            var rest = String(text[cut.upperBound...])
            if mark == "부터", let day = span(rest,"째") {
                // The first day counts as one, as for the hundredth day of a child or a couple.
                guard day.0 > 0, let made = moved(first.0,day.0,day.1,calendar) else { return nil }
                return calendar.date(byAdding:.day,value:-1,to:made).map(Answer.date)
            }
            if rest.hasSuffix("까지") { rest.removeLast(2) }
            guard let second = date(rest,today,calendar) else { return nil }
            // A day without a year is the next one after the first.
            let last = !second.1 && second.0 < first.0 ? calendar.date(byAdding:.year,value:1,to:second.0) ?? second.0 : second.0
            return .between(first.0,last)
        }
        if text.hasSuffix("까지"), let last = date(String(text.dropLast(2)),today,calendar) { return .until(last.0) }
        if let one = date(text,today,calendar) { return .date(one.0) }
        // 100일 뒤 from today, or 3월 1일 100일 뒤.
        for (word,way) in [("이후",1),("뒤",1),("후",1),("전",-1)] where text.hasSuffix(word) {
            let rest = String(text.dropLast(word.count))
            if let far = span(rest) { return moved(today,far.0*way,far.1,calendar).map(Answer.date) }
            for cut in rest.indices.dropFirst() {
                guard let first = date(String(rest[..<cut]),today,calendar), let far = span(String(rest[cut...])) else { continue }
                return moved(first.0,far.0*way,far.1,calendar).map(Answer.date)
            }
        }
        for (sign,way) in [("+",1),("-",-1)] {
            guard let cut = text.range(of:sign,options:.backwards), let first = date(String(text[..<cut.lowerBound]),today,calendar), let far = span(String(text[cut.upperBound...])) else { continue }
            return moved(first.0,far.0*way,far.1,calendar).map(Answer.date)
        }
        return nil
    }
    private static func span(_ text: String, _ end: String = "") -> (Int,Unit)? {
        guard text.hasSuffix(end) else { return nil }
        let text = String(text.dropLast(end.count))
        for (name,unit) in units where text.hasSuffix(name) {
            let digits = text.dropLast(name.count).replacingOccurrences(of:",",with:"")
            guard (1...6).contains(digits.count), digits.utf8.allSatisfy({ (48...57).contains($0) }), let count = Int(digits) else { return nil }
            return (count,unit)
        }
        return nil
    }
    private static func moved(_ date: Date, _ count: Int, _ unit: Unit, _ calendar: Calendar) -> Date? {
        let made: Date?
        switch unit {
        case .day: made = calendar.date(byAdding:.day,value:count,to:date)
        case .week: made = calendar.date(byAdding:.day,value:count*7,to:date)
        case .month: made = calendar.date(byAdding:.month,value:count,to:date)
        case .year: made = calendar.date(byAdding:.year,value:count,to:date)
        }
        return made.flatMap { calendar.component(.era,from:$0) == 1 && calendar.component(.year,from:$0) <= 9999 ? $0 : nil }
    }
    /// A date, and whether its year was given. One without a year is today or the next to come.
    private static func date(_ text: String, _ today: Date, _ calendar: Calendar) -> (Date,Bool)? {
        if let days = near[text] { return calendar.date(byAdding:.day,value:days,to:today).map { ($0,true) } }
        func made(_ year: Int, _ month: Int, _ day: Int) -> Date? {
            guard let date = calendar.date(from:DateComponents(year:year,month:month,day:day)) else { return nil }
            // 2월 30일 would become a day in March.
            let parts = calendar.dateComponents([.year,.month,.day],from:date)
            return parts.year == year && parts.month == month && parts.day == day ? date : nil
        }
        func numbers(_ pattern: String) -> [Int]? {
            guard let match = try? NSRegularExpression(pattern:pattern).firstMatch(in:text,range:NSRange(text.startIndex...,in:text)) else { return nil }
            return (1..<match.numberOfRanges).compactMap { Range(match.range(at:$0),in:text).flatMap { Int(text[$0]) } }
        }
        if let full = numbers(#"^(\d{4})([-./])(\d{1,2})\2(\d{1,2})\.?$"#) ?? numbers(#"^(\d{4})년(\d{1,2})월(\d{1,2})일$"#), full.count == 3 {
            return full[0] > 0 ? made(full[0],full[1],full[2]).map { ($0,true) } : nil
        }
        guard let short = numbers(#"^(\d{1,2})월(\d{1,2})일$"#) else { return nil }
        let year = calendar.component(.year,from:today)
        // 29 February may be up to eight years away.
        return (year...year+8).lazy.compactMap { made($0,short[0],short[1]) }.first { $0 >= today }.map { ($0,false) }
    }

    /// 66일 남음, 3일 지남.
    static func distance(_ days: Int) -> String { days == 0 ? "오늘" : "\(Calc.show(Decimal(abs(days))))일 " + (days > 0 ? "남음" : "지남") }
    static func entry(_ text: String, now: Date = Date(), zone: TimeZone = .current) -> Entry? {
        guard let answer = read(text,now:now,zone:zone) else { return nil }
        let calendar = calendar(zone), today = calendar.startOfDay(for:now)
        func days(_ from: Date, _ to: Date) -> Int { calendar.dateComponents([.day],from:from,to:to).day ?? 0 }
        func shown(_ date: Date, _ form: String = "y년 M월 d일 EEEE") -> String {
            let format = DateFormatter()
            (format.calendar,format.timeZone,format.locale,format.dateFormat) = (calendar,zone,Locale(identifier:form == "yyyy-MM-dd" ? "en_US_POSIX" : "ko_KR"),form)
            return format.string(from:date)
        }
        func made(_ title: String, _ detail: String, _ copies: String) -> Entry {
            Entry(id:"sum",kind:.sum,title:title,detail:detail,icon:.symbol("calendar"),action:.copy(copies))
        }
        switch answer {
        case .date(let date): return made(shown(date),distance(days(today,date)),shown(date,"yyyy-MM-dd"))
        case .until(let date): return made(distance(days(today,date)),shown(date),"\(days(today,date))")
        case .between(let first,let last):
            let count = days(first,last), weeks = abs(count)/7, rest = abs(count)%7
            return made("\(Calc.show(Decimal(count)))일",weeks == 0 ? "첫날 포함 \(abs(count)+1)일" : "\(weeks)주" + (rest > 0 ? " \(rest)일" : "") + " · 첫날 포함 \(Calc.show(Decimal(abs(count)+1)))일","\(count)")
        }
    }
}
