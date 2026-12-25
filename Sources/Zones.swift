import Foundation

/// What time it is somewhere else: 뉴욕 시간, time in Tokyo. And when it is that time there: 뉴욕 오후 3시, 3pm new york. Worked out here, with nothing looked up.
enum Zones {
    struct Place { let name: String; let zone: TimeZone }
    /// macOS names one city for each zone. These are the others people ask for, and what they call a whole country.
    private static let called: [String:[(String,String)]] = [
        "America/New_York":[("워싱턴","washington"),("보스턴","boston"),("마이애미","miami"),("애틀랜타","atlanta"),("미국 동부","eastern")],
        "America/Chicago":[("댈러스","dallas"),("휴스턴","houston"),("오스틴","austin"),("미국 중부","central")],
        "America/Los_Angeles":[("LA","la"),("엘에이","los angeles"),("샌프란시스코","san francisco"),("시애틀","seattle"),("라스베이거스","las vegas"),("실리콘밸리","silicon valley"),("미국 서부","pacific")],
        "Pacific/Honolulu":[("하와이","hawaii"),("호놀룰루","honolulu")],"America/Toronto":[("몬트리올","montreal"),("오타와","ottawa")],
        "Europe/London":[("영국","uk"),("잉글랜드","england"),("런던","london")],"Europe/Paris":[("프랑스","france")],"Europe/Berlin":[("독일","germany"),("뮌헨","munich"),("프랑크푸르트","frankfurt")],
        "Europe/Rome":[("이탈리아","italy"),("밀라노","milan")],"Europe/Madrid":[("스페인","spain"),("바르셀로나","barcelona")],"Europe/Amsterdam":[("네덜란드","netherlands")],"Europe/Zurich":[("스위스","switzerland")],
        "Asia/Seoul":[("한국","korea"),("부산","busan"),("제주","jeju")],"Asia/Tokyo":[("일본","japan"),("오사카","osaka"),("후쿠오카","fukuoka"),("교토","kyoto"),("삿포로","sapporo")],
        "Asia/Shanghai":[("중국","china"),("베이징","beijing"),("북경","peking"),("선전","shenzhen"),("광저우","guangzhou")],"Asia/Hong_Kong":[("홍콩","hong kong"),("향항","hongkong")],"Asia/Taipei":[("대만","taiwan"),("타이베이","taipei")],
        "Asia/Kolkata":[("인도","india"),("뭄바이","mumbai"),("뉴델리","new delhi"),("델리","delhi"),("벵갈루루","bangalore")],"Asia/Ho_Chi_Minh":[("베트남","vietnam"),("호찌민","ho chi minh"),("하노이","hanoi"),("다낭","da nang")],
        "Asia/Bangkok":[("태국","thailand")],"Asia/Jakarta":[("인도네시아","indonesia")],"Asia/Makassar":[("발리","bali")],"Asia/Manila":[("필리핀","philippines"),("세부","cebu")],"Asia/Dubai":[("아부다비","abu dhabi")],
        "Australia/Sydney":[("호주","australia")],"Pacific/Auckland":[("뉴질랜드","new zealand")],"Pacific/Guam":[("괌","guam")],"UTC":[("협정 세계시","utc"),("그리니치","gmt")],
    ]
    /// By name as it is compared. What is called above comes before a small place of the same name.
    private static let places: [[UInt16]:Place] = {
        var all = [[UInt16]:Place]()
        func add(_ name: String, _ shown: String, _ zone: TimeZone) { let key = Search.normalize(name); if !key.isEmpty, all[key] == nil { all[key] = Place(name:shown,zone:zone) } }
        for (id,names) in called.sorted(by:{ $0.key < $1.key }) {
            guard let zone = TimeZone(identifier:id) else { continue }
            for (korean,english) in names { let shown = Tongue.english ? english.count <= 3 ? english.uppercased() : english.capitalized : korean; add(korean,shown,zone); add(english,shown,zone) }
        }
        let forms = ["ko_KR","en_US"].map { language -> DateFormatter in
            let form = DateFormatter()
            form.locale = Locale(identifier:language)
            form.dateFormat = "VVV"
            return form
        }
        for id in TimeZone.knownTimeZoneIdentifiers where id.contains("/") {
            guard let zone = TimeZone(identifier:id) else { continue }
            let names = forms.map { form -> String in form.timeZone = zone; return form.string(from:Date()) }
            for name in names { add(name,names[Tongue.english ? 1 : 0],zone) }
        }
        return all
    }()
    static func place(_ name: String) -> Place? { Names.forms(name.trimmingCharacters(in:.whitespaces)).lazy.compactMap { places[$0] }.first }

    enum Answer { case now(Place), then(Place,Date) }
    private static let hour = [#"^(오전|오후|아침|낮|저녁|밤|새벽)?\s*(\d{1,2})\s*시(?:\s*(?:(\d{1,2})\s*분|(반)))?$"#,#"^(오전|오후|아침|낮|저녁|밤|새벽)?\s*(\d{1,2}):(\d{2})()$"#,#"^()(\d{1,2})(?::(\d{2}))?\s*(am|pm|a\.m\.|p\.m\.)$"#].map { try! NSRegularExpression(pattern:$0) }
    /// Hours and minutes since midnight.
    static func clock(_ text: String) -> (Int,Int)? {
        for (index,form) in hour.enumerated() {
            guard let match = form.firstMatch(in:text,range:NSRange(text.startIndex...,in:text)) else { continue }
            func part(_ number: Int) -> String { Range(match.range(at:number),in:text).map { String(text[$0]) } ?? "" }
            guard var hours = Int(part(2)) else { return nil }
            let minutes = part(4) == "반" ? 30 : Int(part(3)) ?? 0, half = index == 2 ? part(4) : part(1)
            guard hours < 25, minutes < 60 else { return nil }
            if half.isEmpty { return hours < 24 ? (hours,minutes) : nil }
            guard (1...12).contains(hours) else { return nil }
            // 밤 12시 is midnight, 밤 11시 is not in the morning, and 새벽 12시 is again midnight.
            let late = half == "밤" ? (6...11).contains(hours) : half == "낮" ? hours < 7 || hours == 12 : ["오후","저녁"].contains(half) || half.hasPrefix("p")
            hours = hours%12 + (late ? 12 : 0)
            return (hours,minutes)
        }
        return nil
    }
    private static let after = ["지금 몇 시","지금 몇시","지금 시간","현재 시간","현재 시각","시간","시각","몇 시","몇시","time now","time"], before = ["time in ","time at ","what time is it in "]
    static func read(_ typed: String, now: Date = Date()) -> Answer? {
        let text = typed.trimmingCharacters(in:.whitespaces).lowercased().precomposedStringWithCanonicalMapping
        guard (3...60).contains(text.count) else { return nil }
        for start in before where text.hasPrefix(start) { return place(String(text.dropFirst(start.count))).map(Answer.now) }
        // The same keys while the other input source was on: sbdyr tlrks.
        for form in [text,text.utf8.allSatisfy { $0 < 128 } ? text.split(separator:" ").map { Hangul.fromKeys(String($0)) ?? String($0) }.joined(separator:" ") : ""] {
            for end in after where form.hasSuffix(" " + end) { if let place = place(String(form.dropLast(end.count+1))) { return .now(place) } }
        }
        let words = text.split(whereSeparator:\.isWhitespace).map(String.init)
        for cut in words.indices.dropFirst() {
            let first = words[..<cut].joined(separator:" "), second = words[cut...].joined(separator:" ")
            for (name,time) in [(first,second),(second,first)] {
                guard let clock = clock(time), let place = place(name) else { continue }
                var calendar = Calendar(identifier:.gregorian)
                calendar.timeZone = place.zone
                // On the day it is there now. In the hour that is skipped in spring there is no such time.
                guard let then = calendar.date(bySettingHour:clock.0,minute:clock.1,second:0,of:now), calendar.component(.hour,from:then) == clock.0 else { return nil }
                return .then(place,then)
            }
        }
        return nil
    }
    /// 14시간 느림, 3시간 30분 빠름.
    static func apart(_ there: TimeZone, _ here: TimeZone, _ now: Date) -> String {
        let minutes = (there.secondsFromGMT(for:now)-here.secondsFromGMT(for:now))/60, hours = abs(minutes)/60, rest = abs(minutes)%60
        guard minutes != 0 else { return t("시차 없음","Same time") }
        let span = Tongue.english ? [hours > 0 ? "\(hours) h" : "",rest > 0 ? "\(rest) min" : ""] : [hours > 0 ? "\(hours)시간" : "",rest > 0 ? "\(rest)분" : ""]
        return span.filter { !$0.isEmpty }.joined(separator:" ") + (minutes > 0 ? t(" 빠름"," ahead") : t(" 느림"," behind"))
    }
    static func entry(_ typed: String, now: Date = Date(), zone: TimeZone = .current) -> Entry? {
        guard let answer = read(typed,now:now) else { return nil }
        func shows(_ date: Date, _ zone: TimeZone, _ form: String) -> String {
            let format = DateFormatter()
            (format.locale,format.timeZone,format.dateFormat) = (Locale(identifier:t("ko_KR","en_US")),zone,form)
            return format.string(from:date)
        }
        let time = t("a h:mm","h:mm a"), day = t("M월 d일 EEEE","EEEE, MMMM d")
        func made(_ title: String, _ detail: String) -> Entry { Entry(id:"sum",kind:.sum,title:title,detail:detail,icon:.symbol("clock"),action:.copy(title)) }
        switch answer {
        case .now(let place): return made(shows(now,place.zone,time),[place.name,shows(now,place.zone,day),apart(place.zone,zone,now)].joined(separator:" · "))
        // The day matters here, since it is often another one.
        case .then(let place,let then): return made(shows(then,zone,day + " " + time),t("\(place.name) \(shows(then,place.zone,time))일 때 이곳 시각","Here, when it is \(shows(then,place.zone,time)) in \(place.name)"))
        }
    }
}
