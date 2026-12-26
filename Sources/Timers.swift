import AppKit
import SwiftUI

/// Something to be told of later: 타이머 10분, 25분 뒤 알림 회의, 알람 오후 3시. Kept until it was seen, also when DachsRun is closed in between.
struct Alarm: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var name = ""
    /// Seconds that were asked for. Nil for a time of day.
    var span: Int?
    var due: Date

    /// What it is called: its own name, or how long it was set for.
    var title: String { name.isEmpty ? span.map { t("\(Alarm.length($0)) 타이머","\(Alarm.length($0)) timer") } ?? t("\(Alarm.clock(due)) 알람","\(Alarm.clock(due)) alarm") : name }
    /// 1시간 30분, 45초.
    static func length(_ seconds: Int) -> String {
        let parts = [(seconds/3600,t("시간"," h")),(seconds%3600/60,t("분"," min")),(seconds%60,t("초"," s"))].filter { $0.0 > 0 }
        return parts.isEmpty ? t("0초","0 s") : parts.map { "\($0.0)\($0.1)" }.joined(separator:" ")
    }
    /// How long until it rings, as it is said: to the minute, and in the last minute to the second.
    func left(_ now: Date) -> String {
        let seconds = max(0,Int(due.timeIntervalSince(now).rounded(.up)))
        return Alarm.length(seconds < 60 ? seconds : (seconds+59)/60*60) + t(" 남음"," left")
    }
    /// 9:58 in the menu bar. Nil from an hour on, when nobody counts the seconds.
    func count(_ now: Date) -> String? {
        let seconds = max(0,Int(due.timeIntervalSince(now).rounded(.up)))
        return seconds < 3600 ? String(format:"%d:%02d",seconds/60,seconds%60) : nil
    }
    /// 오후 3:12, and the day when that is not today.
    static func clock(_ date: Date, now: Date = Date(), zone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier:.gregorian)
        calendar.timeZone = zone
        let format = DateFormatter()
        (format.calendar,format.timeZone,format.locale) = (calendar,zone,Locale(identifier:t("ko_KR","en_US")))
        format.dateFormat = (calendar.isDate(date,inSameDayAs:now) ? "" : t("M월 d일 ","MMM d, ")) + t("a h:mm","h:mm a")
        return format.string(from:date)
    }
}

/// Reads what is to be told of, and when.
enum Bell {
    /// What was asked for: so many seconds from now, or a time of day.
    struct Wanted: Equatable {
        var name = "", span: Int?, due: Date?
        func alarm(_ now: Date = Date()) -> Alarm? { (due ?? span.map { now.addingTimeInterval(Double($0)) }).map { Alarm(name:name,span:span,due:$0) } }
    }
    private static let timers: Set<String> = ["타이머","timer","xkdlaj"], alarms: Set<String> = ["알람","알림","alarm","remind","reminder","dkffka","dkffla"]
    private static let longest = 100*3600
    static let usual = [180,300,600,1500,3600]
    /// Whether a word alone asks for timers, for the rows of those that run.
    static func names(_ typed: String) -> Bool { let word = typed.trimmingCharacters(in:.whitespaces).lowercased(); return timers.contains(word) || alarms.contains(word) }
    /// The word and a space: the usual lengths are offered.
    static func opens(_ typed: String) -> Bool { typed.last?.isWhitespace == true && timers.contains(typed.trimmingCharacters(in:.whitespaces).lowercased()) }

    private static let parts: [(String,Int)] = [("시간",3600),("hours",3600),("hour",3600),("hrs",3600),("hr",3600),("h",3600),("분",60),("minutes",60),("minute",60),("mins",60),("min",60),("m",60),("초",1),("seconds",1),("second",1),("secs",1),("sec",1),("s",1)]
    /// 1시간 30분, 1시간 반, 90초, 10m, 1h30m, 1.5시간, 10분 뒤 in seconds. Nil when any of it is something else.
    static func span(_ text: String) -> Int? {
        var rest = text.lowercased().filter { !$0.isWhitespace }[...], total = 0.0, last = Int.max
        for end in ["뒤에","후에","뒤","후","later"] where rest.hasSuffix(end) { rest = rest.dropLast(end.count); break }
        guard !rest.isEmpty else { return nil }
        while !rest.isEmpty {
            // 1시간 반 is half an hour more.
            if rest == "반", last == 3600 { total += 1800; break }
            if last < .max, rest.hasPrefix("and") { rest = rest.dropFirst(3) }
            let digits = rest.prefix { $0.isASCII && $0.isNumber || $0 == "." }
            guard (1...6).contains(digits.count), let count = Double(digits), let (name,size) = parts.first(where:{ rest.dropFirst(digits.count).hasPrefix($0.0) }), size < last else { return nil }
            total += count*Double(size)
            last = size
            rest = rest.dropFirst(digits.count+name.count)
        }
        let seconds = Int(total.rounded())
        return (1...longest).contains(seconds) ? seconds : nil
    }
    /// The next time it is this late, or on the day that is named with it: 오후 3시, 내일 9시, 금요일 오전 10시, 3월 1일 9시.
    /// Without 오전 or 오후 the nearer of the two is meant: 3시 is in the night until it was, and in the afternoon after that. On another day it is by day.
    static func next(_ words: ArraySlice<String>, now: Date = Date(), zone: TimeZone = .current) -> Date? {
        var calendar = Calendar(identifier:.gregorian)
        calendar.timeZone = zone
        // 오늘밤 is 오늘 and 밤.
        let words = words.flatMap { word in joined.first { word.hasPrefix($0) && halves.contains(String(word.dropFirst($0.count))) }.map { [$0,String(word.dropFirst($0.count))] } ?? [word] }
        func plain(_ words: ArraySlice<String>, _ ends: [String]) -> String {
            var text = words.joined(separator:" ").lowercased()
            for end in ends where text.hasSuffix(end) { text = text.dropLast(end.count).trimmingCharacters(in:.whitespaces) }
            return text
        }
        if let clock = Zones.clock(plain(words[...],["에"])) {
            return (vague(plain(words[...],["에"])) ? [clock.0%12,clock.0%12+12] : [clock.0]).compactMap {
                calendar.nextDate(after:now,matching:DateComponents(hour:$0,minute:clock.1,second:0),matchingPolicy:.nextTime)
            }.min()
        }
        func day(_ named: String, _ text: String, _ clock: (Int,Int)) -> Date? {
            let hour = vague(text) && clock.0 < 7 ? clock.0+12 : clock.0
            // 밤 12시 ends the day that is named with it.
            let over = clock.0 == 0 && text.hasPrefix("밤") ? 1 : 0
            func at(_ day: Date) -> Date? { calendar.date(byAdding:.day,value:over,to:day).flatMap { calendar.date(bySettingHour:hour,minute:clock.1,second:0,of:$0) }.flatMap { $0 > now ? $0 : nil } }
            if let day = days[named] {
                return (0...7).lazy.compactMap { calendar.date(byAdding:.day,value:$0,to:calendar.startOfDay(for:now)) }.filter { calendar.component(.weekday,from:$0) == day }.compactMap(at).first
            }
            if case .date(let day)? = Dates.read(named,now:now,zone:zone) { return at(day) }
            return nil
        }
        for cut in words.indices.dropFirst() {
            // The day comes first, or the time does: 내일 9시, tomorrow at 9am, 9am tomorrow.
            for (named,text) in [(words[..<cut],words[cut...]),(words[cut...],words[..<cut])] {
                let text = plain(text,["에"])
                if let clock = Zones.clock(text), let found = day(plain(named,["에"," at"]),text,clock) { return found }
            }
        }
        return nil
    }
    private static let joined = ["오늘","내일","모레"], halves: Set<String> = ["새벽","아침","낮","저녁","밤"]
    /// Whether a time could be in either half of the day: 3시, 7:30.
    private static func vague(_ text: String) -> Bool { text.first?.isNumber == true && !text.hasPrefix("0") && !text.hasSuffix("m") && !text.hasSuffix("m.") && Zones.clock(text).map { (1...12).contains($0.0) } == true }
    private static let days: [String:Int] = {
        var all = [String:Int]()
        for (index,name) in ["일요일","월요일","화요일","수요일","목요일","금요일","토요일"].enumerated() { all[name] = index+1 }
        for (index,name) in ["sunday","monday","tuesday","wednesday","thursday","friday","saturday"].enumerated() { all[name] = index+1; all["on "+name] = index+1 }
        return all
    }()
    /// Words that say when. One that is left over was not understood, and a bell at the wrong time is worse than none.
    /// 저녁 and the like may belong to a name, as in 저녁 약속, but not when the time beside it could be in either half of the day.
    private static func isTime(_ words: [String], beside time: [String]) -> Bool {
        let all = words.map { $0.lowercased() }, text = all.joined()
        if time.contains(where:{ vague($0.hasSuffix("에") ? String($0.dropLast()) : $0) }), !time.contains(where:{ halves.contains($0) || ["오전","오후","am","pm"].contains($0.lowercased()) }),
           all.contains(where:{ halves.contains($0) || ["morning","afternoon","evening","night","noon"].contains($0) }) { return true }
        if all.contains(where:{ word in joined.contains { word.hasPrefix($0) && halves.contains(String(word.dropFirst($0.count))) } }) { return true }
        return all.contains { days[$0] != nil || ["매일","매주","매달","평일","주말","오전","오후","every","daily","weekly","tomorrow","tonight","next","am","pm"].contains($0) } || text.contains("다음주") || text.contains("이번주") || text.contains("다음달")
            || (1...all.count).contains { Dates.read(all[..<$0].joined()) != nil || Dates.read(all[(all.count-$0)...].joined()) != nil }
    }
    /// The words around 타이머 or 알람: a time at the beginning or the end, and a name in what is left.
    static func read(_ typed: String, now: Date = Date(), zone: TimeZone = .current) -> Wanted? {
        var words = typed.precomposedStringWithCanonicalMapping.split(whereSeparator:\.isWhitespace).map(String.init)
        guard typed.count <= 120, let place = words.firstIndex(where:{ timers.contains($0.lowercased()) || alarms.contains($0.lowercased()) }) else { return nil }
        let timer = timers.contains(words[place].lowercased())
        words.remove(at:place)
        // Set a timer for ten minutes, remind me to call.
        if place <= 2, words[..<place].allSatisfy({ ["set","a","an"].contains($0.lowercased()) }) { words.removeFirst(place) }
        if words.first?.lowercased() == "me" { words.removeFirst() }
        guard !words.isEmpty else { return nil }
        func time(_ part: ArraySlice<String>) -> Wanted? {
            var part = part
            if ["in","for","at"].contains(part.first?.lowercased() ?? ""), part.count > 1 { part = part.dropFirst() }
            let text = part.joined(separator:" ")
            if let seconds = span(text) { return Wanted(span:seconds) }
            // 타이머 10 is ten minutes. 알람 10 could be ten o'clock as well, so it is neither.
            if timer, part.count == 1, text.utf8.allSatisfy({ (48...57).contains($0) }), let minutes = Int(text), (1...longest/60).contains(minutes) { return Wanted(span:minutes*60) }
            return timer ? nil : next(part,now:now,zone:zone).map { Wanted(due:$0) }
        }
        // As many words as make a time, so that 1시간 30분 빨래 is not an hour for 30분 빨래.
        for count in stride(from:words.count,to:0,by:-1) {
            for (part,rest) in [(words[..<count],words[count...]),(words[(words.count-count)...],words[..<(words.count-count)])] {
                guard var made = time(part) else { continue }
                var name = Array(rest)
                if name.count > 1, name[0].lowercased() == "to" { name.removeFirst() }
                guard name.isEmpty || !isTime(name,beside:made.span == nil ? Array(part) : []) else { return nil }
                made.name = String(name.joined(separator:" ").prefix(60))
                return made
            }
        }
        return nil
    }

    // MARK: - Rows

    static let command = Entry(id:"command:timer",kind:.command,title:t("타이머 맞추기","Set a Timer"),detail:"DachsRun",icon:.symbol("timer"),action:.type(t("타이머 ","timer ")),
                               fields:(Tongue.both("타이머 맞추기","Set a Timer") + ["알람 맞추기","알림 맞추기","Alarm","Reminder"]).map(Field.init))
    static func entry(_ wanted: Wanted, now: Date = Date(), id: String = "alarm:new") -> Entry? {
        guard let alarm = wanted.alarm(now) else { return nil }
        let clock = Alarm.clock(alarm.due,now:now)
        return Entry(id:id,kind:.alarm,title:alarm.title,detail:(alarm.name.isEmpty ? "" : wanted.span.map { Alarm.length($0) + " · " } ?? "") + t("\(clock)에 알림","Rings at \(clock)"),icon:.symbol(wanted.span == nil ? "alarm" : "timer"),action:.alarm(wanted))
    }
    static func offers(now: Date = Date()) -> [Entry] { usual.compactMap { entry(Wanted(span:$0),now:now,id:"alarm:\($0)") } }
    /// One that runs already. ↩ turns it off.
    static func entry(_ alarm: Alarm, now: Date = Date()) -> Entry {
        Entry(id:"alarm:"+alarm.id,kind:.alarm,title:alarm.title,detail:alarm.left(now) + " · " + Alarm.clock(alarm.due,now:now),icon:.symbol("bell"),action:.unset(alarm.id),
              fields:([alarm.title] + ["타이머","알람","알림","timer","alarm"]).map(Field.init))
    }
}

/// Those that wait and those that ring. Their times are kept, so that an update or a restart of the Mac loses none.
final class Alarms: ObservableObject {
    @Published private(set) var waiting = [Alarm]()
    @Published private(set) var ringing = [Alarm]()
    private let store: UserDefaults, now: () -> Date
    private var timer: Timer?
    private var watched = [NSObjectProtocol]()
    /// Called when one begins to ring.
    var rang: ([Alarm]) -> Void = { _ in }
    static let most = 20

    init(_ store: UserDefaults, now: @escaping () -> Date = Date.init) {
        (self.store,self.now) = (store,now)
        waiting = Self.sorted(store.data(forKey:"alarms").flatMap { try? JSONDecoder().decode([Alarm].self,from:$0) } ?? [])
    }
    deinit { timer?.invalidate(); watched.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0); NotificationCenter.default.removeObserver($0) } }
    /// Begins to watch the time. A timer does not run while the Mac sleeps, so what was missed is looked for when it wakes, or when its clock is set.
    func start() {
        guard watched.isEmpty else { return }
        watched = [NSWorkspace.shared.notificationCenter.addObserver(forName:NSWorkspace.didWakeNotification,object:nil,queue:.main) { [weak self] _ in self?.look() },
                   NotificationCenter.default.addObserver(forName:.NSSystemClockDidChange,object:nil,queue:.main) { [weak self] _ in self?.look() }]
        look()
    }
    private static func sorted(_ alarms: [Alarm]) -> [Alarm] { alarms.sorted { $0.due < $1.due } }
    /// False when there are too many already.
    @discardableResult func add(_ alarm: Alarm) -> Bool {
        guard waiting.count < Self.most else { return false }
        waiting = Self.sorted(waiting + [alarm])
        save()
        look()
        return true
    }
    /// Turns off one that waits or rings.
    @discardableResult func remove(_ id: String) -> Alarm? {
        let found = (waiting + ringing).first { $0.id == id }
        waiting.removeAll { $0.id == id }
        ringing.removeAll { $0.id == id }
        save()
        look()
        return found
    }
    /// Once more in a few minutes.
    func again(_ id: String, _ seconds: Int = 300) {
        guard var alarm = ringing.first(where:{ $0.id == id }) else { return }
        ringing.removeAll { $0.id == id }
        // It keeps what it is called, although it was set for another time.
        (alarm.name,alarm.span,alarm.due) = (alarm.title,seconds,now().addingTimeInterval(Double(seconds)))
        waiting = Self.sorted(waiting + [alarm])
        save()
        look()
    }
    /// One that rings was not seen yet, so it is kept as well.
    private func save() {
        let all = waiting + ringing
        if all.isEmpty { store.removeObject(forKey:"alarms") } else { store.set(try? JSONEncoder().encode(all),forKey:"alarms") }
    }
    func look() {
        let time = now(), due = waiting.filter { $0.due <= time }
        if !due.isEmpty {
            waiting.removeAll { $0.due <= time }
            ringing += due
            rang(due)
        }
        timer?.invalidate()
        timer = nil
        guard !watched.isEmpty, let next = waiting.first else { return }
        let timer = Timer(timeInterval:max(0.05,next.due.timeIntervalSince(time)),repeats:false) { [weak self] _ in self?.look() }
        timer.tolerance = 0.1
        RunLoop.main.add(timer,forMode:.common)
        self.timer = timer
    }
    /// Whether one rings or soon will, when nothing else should come in between.
    var busy: Bool { !ringing.isEmpty || waiting.first.map { $0.due.timeIntervalSince(now()) < 120 } == true }
}

/// What rings, in a corner of the display. It stays until it was seen and takes no key from the app in use.
struct BellView: View {
    static let width: CGFloat = 320
    @ObservedObject var alarms: Alarms
    var body: some View {
        VStack(spacing:0) {
            ForEach(Array(alarms.ringing.enumerated()),id:\.element.id) { index,alarm in
                if index > 0 { Rule() }
                VStack(alignment:.leading,spacing:10) {
                    HStack(spacing:10) {
                        Image(systemName:"bell.fill").font(.system(size:15)).foregroundStyle(Color.accent).frame(width:34,height:34).background(Theme.skin.edge(9).fill(Color.accent.opacity(0.14))).accessibilityHidden(true)
                        VStack(alignment:.leading,spacing:2) {
                            Text(alarm.title).font(Theme.font(14,.semibold)).lineLimit(2).fixedSize(horizontal:false,vertical:true)
                            Text(Alarm.clock(alarm.due)).font(Theme.font(12)).foregroundStyle(Color.muted)
                        }
                        Spacer(minLength:0)
                    }.accessibilityElement(children:.combine)
                    HStack(spacing:8) {
                        Spacer(minLength:0)
                        button(t("5분 뒤 다시","Again in 5 min"),false) { alarms.again(alarm.id) }
                        button(t("확인","OK"),true) { alarms.remove(alarm.id) }
                    }
                }.padding(14)
            }
        }.frame(width:Self.width).sheet(12)
    }
    private func button(_ title: String, _ first: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action:action) {
            Text(title).font(Theme.font(12,.medium)).foregroundStyle(first ? Color.badge : Color.text).padding(.horizontal,12).frame(height:26)
                .background(Theme.skin.edge(6).fill(first ? Color.accent : Color.text.opacity(0.09))).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
final class BellPanel: NSPanel {
    /// A click does what it says at once, although another app is in use.
    private final class Host: NSHostingView<BellView> { override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true } }
    private let alarms: Alarms
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    init(_ alarms: Alarms) {
        self.alarms = alarms
        super.init(contentRect:CGRect(x:0,y:0,width:BellView.width,height:100),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        title = t("DachsRun 알림","DachsRun Alarm")
        isFloatingPanel = true
        isOpaque = false
        isReleasedWhenClosed = false
        backgroundColor = .clear
        hidesOnDeactivate = false
        hasShadow = true
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
        animationBehavior = .none
        let view = Host(rootView:BellView(alarms:alarms))
        view.sizingOptions = []
        contentView = view
    }
    /// As tall as what rings, below the menu bar on the right.
    func fit() {
        let size = NSHostingController(rootView:BellView(alarms:alarms)).sizeThatFits(in:CGSize(width:BellView.width,height:2000))
        let area = (isVisible ? screen : Screen.pointer)?.visibleFrame ?? CGRect(x:0,y:0,width:1200,height:800)
        let height = min(size.height.rounded(.up),area.height-24)
        setFrame(CGRect(x:area.maxX-BellView.width-14,y:area.maxY-height-12,width:BellView.width,height:height),display:true)
        invalidateShadow()
    }
}
