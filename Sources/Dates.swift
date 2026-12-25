import Foundation

/// Days counted from a date, or left until one: 100일 뒤, 3주 전, 3월 1일, 3월 1일부터 오늘까지, 2027-03-01까지, 12월 25일 ~ 1월 3일. Worked out here, with nothing looked up.
enum Dates {
    enum Unit { case day, week, month, year }
    enum Answer: Equatable {
        case date(Date)
        /// Days left until a date, or gone since.
        case until(Date)
        case between(Date,Date)
    }
    private static let units: [(String,Unit)] = [("days",.day),("day",.day),("weeks",.week),("week",.week),("months",.month),("month",.month),("years",.year),("year",.year),("주일",.week),("개월",.month),("일",.day),("주",.week),("달",.month),("년",.year)]
    private static let near: [String:Int] = ["그저께":-2,"그제":-2,"어제":-1,"오늘":0,"내일":1,"모레":2,"글피":3,"yesterday":-1,"today":0,"tomorrow":1]
    /// Which way a span goes from a day.
    private static let ways = [("이후",1),("뒤",1),("후",1),("전",-1),("fromnow",1),("later",1),("after",1),("ago",-1),("before",-1)]
    private static let full = [#"^(\d{4})([-./])(\d{1,2})\2(\d{1,2})\.?$"#,#"^(\d{4})년(\d{1,2})월(\d{1,2})일$"#].map { try! NSRegularExpression(pattern:$0) }
    private static let short = try! NSRegularExpression(pattern:#"^(\d{1,2})월(\d{1,2})일$"#)
    private static func calendar(_ zone: TimeZone) -> Calendar { var calendar = Calendar(identifier:.gregorian); calendar.timeZone = zone; return calendar }

    /// What the text asks for, or nil when it is something else. Spaces say nothing here.
    static func read(_ text: String, now: Date = Date(), zone: TimeZone = .current) -> Answer? {
        let calendar = calendar(zone), today = calendar.startOfDay(for:now), text = text.lowercased().filter { !$0.isWhitespace }
        guard (2...40).contains(text.count) else { return nil }
        for mark in ["~","부터"] {
            guard let cut = text.range(of:mark), let first = date(String(text[..<cut.lowerBound]),today,calendar) else { continue }
            var rest = String(text[cut.upperBound...])
            if mark == "부터", let day = span(rest,"째") {
                // The first day counts as one, as for the hundredth day of a child or a couple.
                guard day.0 > 0, let made = moved(first.0,day.0,day.1,calendar) else { return nil }
                return calendar.date(byAdding:.day,value:-1,to:made).map(Answer.date)
            }
            // 3월 1일부터 100일 뒤.
            if mark == "부터", let far = away(rest) { return moved(first.0,far.0,far.1,calendar).map(Answer.date) }
            if rest.hasSuffix("까지") { rest.removeLast(2) }
            guard let second = date(rest,today,calendar) else { return nil }
            guard second.0 < first.0 else { return .between(first.0,second.0) }
            // A day without a year is the next one after the first, and in 3월 1일부터 오늘까지 the last one before the second.
            if !second.1 { return turn(second.0,1,first.0,calendar).map { .between(first.0,$0) } }
            return first.1 ? .between(first.0,second.0) : turn(first.0,-1,second.0,calendar).map { .between($0,second.0) }
        }
        if text.hasSuffix("까지"), let last = date(String(text.dropLast(2)),today,calendar) { return .until(last.0) }
        if let one = date(text,today,calendar) { return .date(one.0) }
        // 100일 뒤 from today, or 3월 1일 100일 뒤.
        if let far = away(text) ?? (text.hasPrefix("in") ? span(String(text.dropFirst(2))) : nil) { return moved(today,far.0,far.1,calendar).map(Answer.date) }
        for cut in text.indices.dropFirst() {
            guard let far = away(String(text[cut...])), let first = date(String(text[..<cut]),today,calendar) else { continue }
            return moved(first.0,far.0,far.1,calendar).map(Answer.date)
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
    /// 100일 뒤 as 100 days, 3주 전 as three weeks back.
    private static func away(_ text: String) -> (Int,Unit)? {
        for (word,way) in ways where text.hasSuffix(word) { if let far = span(String(text.dropLast(word.count))) { return (far.0*way,far.1) } }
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
    private static func made(_ year: Int, _ month: Int, _ day: Int, _ calendar: Calendar) -> Date? {
        guard let date = calendar.date(from:DateComponents(year:year,month:month,day:day)) else { return nil }
        // 2월 30일 would become a day in March.
        let parts = calendar.dateComponents([.year,.month,.day],from:date)
        return parts.year == year && parts.month == month && parts.day == day ? date : nil
    }
    /// The nearest day of a year on or after another, or on or before it. 29 February may be up to eight years away.
    private static func turn(_ month: Int, _ day: Int, _ way: Int, _ from: Date, _ calendar: Calendar) -> Date? {
        let year = calendar.component(.year,from:from)
        return (0...8).lazy.compactMap { made(year+$0*way,month,day,calendar) }.first { way > 0 ? $0 >= from : $0 <= from }
    }
    /// The same day of the year as another date.
    private static func turn(_ date: Date, _ way: Int, _ from: Date, _ calendar: Calendar) -> Date? {
        turn(calendar.component(.month,from:date),calendar.component(.day,from:date),way,from,calendar)
    }
    /// A date, and whether its year was given. One without a year is today or the next to come.
    private static func date(_ text: String, _ today: Date, _ calendar: Calendar) -> (Date,Bool)? {
        if let days = near[text] { return calendar.date(byAdding:.day,value:days,to:today).map { ($0,true) } }
        // Every form begins with a digit, and most of what is typed does not.
        guard text.first?.isNumber == true else { return nil }
        func numbers(_ form: NSRegularExpression) -> [Int]? {
            guard let match = form.firstMatch(in:text,range:NSRange(text.startIndex...,in:text)) else { return nil }
            return (1..<match.numberOfRanges).compactMap { Range(match.range(at:$0),in:text).flatMap { Int(text[$0]) } }
        }
        if let full = full.lazy.compactMap(numbers).first, full.count == 3 {
            return full[0] > 0 ? made(full[0],full[1],full[2],calendar).map { ($0,true) } : nil
        }
        guard let short = numbers(short) else { return nil }
        return turn(short[0],short[1],1,today,calendar).map { ($0,false) }
    }

    /// 66일 남음, 3일 지남.
    static func distance(_ days: Int) -> String {
        let count = Calc.show(Decimal(abs(days)))
        return days == 0 ? t("오늘","Today") : t("\(count)일 " + (days > 0 ? "남음" : "지남"),"\(count) \(abs(days) == 1 ? "day" : "days") " + (days > 0 ? "left" : "ago"))
    }
    static func entry(_ text: String, now: Date = Date(), zone: TimeZone = .current) -> Entry? {
        guard let answer = read(text,now:now,zone:zone) else { return nil }
        let calendar = calendar(zone), today = calendar.startOfDay(for:now)
        func days(_ from: Date, _ to: Date) -> Int { calendar.dateComponents([.day],from:from,to:to).day ?? 0 }
        func shown(_ date: Date, _ form: String = t("y년 M월 d일 EEEE","EEEE, MMMM d, y")) -> String {
            let format = DateFormatter()
            (format.calendar,format.timeZone,format.locale,format.dateFormat) = (calendar,zone,Locale(identifier:form == "yyyy-MM-dd" ? "en_US_POSIX" : t("ko_KR","en_US")),form)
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
            if Tongue.english {
                func some(_ count: Int, _ unit: String) -> String { "\(Calc.show(Decimal(count))) \(unit)\(abs(count) == 1 ? "" : "s")" }
                return made(some(count,"day"),(weeks == 0 ? "" : some(weeks,"week") + (rest > 0 ? " " + some(rest,"day") : "") + " · ") + "\(Calc.show(Decimal(abs(count)+1))) with the first day","\(count)")
            }
            return made("\(Calc.show(Decimal(count)))일",weeks == 0 ? "첫날 포함 \(abs(count)+1)일" : "\(weeks)주" + (rest > 0 ? " \(rest)일" : "") + " · 첫날 포함 \(Calc.show(Decimal(abs(count)+1)))일","\(count)")
        }
    }
}
