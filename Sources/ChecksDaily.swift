import AppKit
import Carbon.HIToolbox
import SwiftUI

/// The parts for words, timers and colours. The entries of a dictionary are made up here, in the form macOS gives them, and no clock is waited for.
extension Checks {
    static func words() {
        for (typed,word,pair) in [("뜻 apple","apple",false),("apple 뜻","apple",false),("define take off","take off",false),("Emt tkrhk","tkrhk",false),("apple meaning","apple",false),("사과 영어로","사과",true),("tkrhk duddjfh","tkrhk",true),("뜻  산책 ","산책",false),("뜻 영어","영어",false)] {
            check(Words.asked(typed) == Words.Asked(word:word,pair:pair),"\(typed) asks for \(word), not \(String(describing:Words.asked(typed)))")
        }
        for typed in ["뜻","뜻 ","apple","emt training","EMT training","define","뜻밖의 일","영어로","뜻 123","사전 예약","undefined x","뜻 " + String(repeating:"가",count:61)] { check(Words.asked(typed) == nil,"\(typed.prefix(20)) asks for no word: \(String(describing:Words.asked(typed)))") }
        func reads(_ text: String, _ title: String) -> String { Words.sense(text,title:title).map { "\($0.word) | \($0.sound) | \($0.text)" } ?? "nothing" }
        for (text,title,wanted) in [
            ("dach·s | dæks | 명사1.땅굴을 파는 개 ▸ a small dachs작은 개. 2.긴 허리: long dachs, red dachs 등 ▸ dachs tree나무. 숙어 dachs of the day그날의 개.","dachs","dachs | dæks | 명사 땅굴을 파는 개 · 긴 허리: long dachs, red dachs 등"),
            ("사ː과 (沙果) 명사사과나무의 열매. 세는 단위는 개.","사과","사과 (沙果) |  | 명사 사과나무의 열매. 세는 단위는 개."),
            ("사과 （沙果） 〔열매〕 a fruit. ▸ 풋사과a green one.","사과","사과 (沙果) |  | 〔열매〕 a fruit."),
            ("달리다 1 동사(자동사) 〔√-[懸]＋이. ➙이다＞달리다〕 ① 붙어 있다. ② 속하다. 파생어 달림 명사","달리다","달리다 |  | 동사(자동사) 붙어 있다. · 속하다."),
            ("take(-)off | téikɔ̀(ː)f | 명사1.출발; 이륙. 2.흉내.","take(-)off","takeoff | téikɔ̀(ː)f | 명사 출발; 이륙. · 흉내."),
            ("New York\nNew York is a city.\n","New York","New York |  | New York is a city."),
            ("walk | wôk | verb 1 move on foot: ▸ she walked. 2 guide a dog.","walk","walk | wôk | verb 1 move on foot: "),
            ("시ː제품 (試製品) | -쩨- |명사{공업} 시험 삼아 만든 제품.","시제품","시제품 (試製品) | -쩨- | 명사 {공업} 시험 삼아 만든 제품.")] {
            check(reads(text,title) == wanted.trimmingCharacters(in:.whitespaces),"\(title): \(reads(text,title))")
        }
        check(reads("banana | x | 명사1.열매","apple") == "nothing" && reads("","apple") == "nothing" && reads("apple","apple") == "nothing" && reads("apple 1","") == "nothing","an entry of another word, or without a meaning, is none")
        check(Words.sense("긴말 " + String(repeating:"가나다 ",count:200),title:"긴말")!.text.count <= 241,"a long one is cut")
        check(Words.order(["com.apple.dictionary.ko.NewAce","com.apple.dictionary.Wikipedia","com.apple.dictionary.ko-en.NewAce","com.apple.dictionary.NOAD","com.apple.dictionary.OxfordFrench"])
              == ["com.apple.dictionary.ko-en.NewAce","com.apple.dictionary.OxfordFrench","com.apple.dictionary.ko.NewAce","com.apple.dictionary.NOAD"],"between two languages first, and nothing that is asked over the internet")
        check(!Words.isPair("com.apple.dictionary.it.Devoto-Oli") && Words.isPair("com.apple.dictionary.zh_CN-en.OCD"),"which are between two languages")
        check(Words.page("산책 a/b?c")?.absoluteString == "dict://%EC%82%B0%EC%B1%85%20a%2Fb%3Fc","the address of a word")

        let model = Demo.model()
        var answer: (([Words.Sense]) -> Void)?, asked = [Words.Asked](), looked = [String]()
        model.define = { asked.append($0); answer = $1 }
        model.find = { typed,_ in looked.append(typed) }
        let sense = [Words.Sense(word:"사과 (沙果)",sound:"",text:"명사 열매"),Words.Sense(word:"사과 (謝過)",sound:"",text:"명사 잘못을 빎")]
        model.search("뜻 사과")
        check(asked == [Words.Asked(word:"사과")] && looked.isEmpty && model.shown.first?.action == .word("사과","") && model.shown.dropFirst().first?.kind == .web,"asked once, and no file is looked for")
        answer?(sense)
        check(model.shown.map(\.title).prefix(2) == ["사과 (沙果)","사과 (謝過)"] && model.shown.dropFirst(2).first?.kind == .web && model.shown[0].action == .word("사과","명사 열매"),"every word that is written so, and the web last")
        check(model.acts(model.shown[0]) == [.open,.copy] && model.shown[0].text == "명사 열매" && model.name(.open,model.shown[0]) == "사전에서 보기" && model.spoken.contains("명사 열매"),"what can be done with it")
        let late = answer
        model.selected = 1; answer?(sense)
        check(model.selected == 1,"the chosen one stays when they come again")
        model.search("뜻 사과나"); late?([])
        check(model.shown[0].title == "사과 (沙果)" && model.shown[0].action == .word("사과나",""),"a late answer for another word is not taken, and the rows stay until the new one is in")
        answer?([])
        check(model.shown.first?.id == "word:none" && model.shown.first.map { model.acts($0) == [.open] && !$0.lasting } == true,"a word that is in none")
        model.search("메모")
        check(!model.shown.contains { $0.kind == .word || $0.id == "word:none" },"nothing of it is left")
        model.search("뜻 메")
        check(!model.shown.contains { $0.id == "word:none" },"nor when the next word is asked for")
        answer?(sense); model.show(); model.search("뜻 메")
        check(model.shown.first?.action == .word("메","") && model.shown.first?.kind == .link,"nor once the search was closed")
        model.prefs.asks = true
        model.prefs.spots = [Spot(names:"네이버",address:"https://search.naver.com/search.naver?query=" + Spot.slot)]
        model.search("네이버 산책 뜻")
        check(model.shown.first?.id.contains(model.prefs.spots[0].id) == true && model.shown.contains { $0.kind == .ask },"a place of one's own comes first, and there is one to ask")
        model.prefs.spots = []
        model.search("내용 계약 의미")
        check(looked.last == "내용 계약 의미" && !model.shown.contains { $0.id == "word:wait" },"what is inside of files is still looked for")
        model.search("사전")
        check(model.shown.first?.id == "command:words","the command is found")
        model.run()
        check(model.text == "뜻 ","and goes on in the search")
        // The dictionaries of this Mac, whichever they are. A word that is none has no entry in any.
        var found: [[Words.Sense]] = []
        let from = Date()
        for word in ["사과","apple","tkrhk","asdfghjkl"] { Words.find(Words.Asked(word:word)) { found.append($0) } }
        while found.count < 4, Date().timeIntervalSince(from) < 10 { RunLoop.main.run(until:Date()+0.01) }
        check(found.count == 4 && found[3].isEmpty && found[2] == found[0] && found.allSatisfy { $0.count <= Words.limit && $0.allSatisfy { !$0.word.isEmpty && !$0.text.isEmpty } },"the dictionaries of macOS answer")
        print("dictionary:",found.prefix(2).map { "\($0.count)" }.joined(separator:" and "),"entries in \(Int(Date().timeIntervalSince(from)*1000)) ms")
    }

    static func timers() {
        // 25 December 2026, a Friday, 9:00 in Seoul.
        let seoul = TimeZone(identifier:"Asia/Seoul")!, now = Date(timeIntervalSince1970:1_798_156_800)
        for (text,seconds) in [("10분",600),("1시간 30분",5400),("1시간 반",5400),("90초",90),("1.5시간",5400),("10m",600),("1h30m",5400),("2 hours",7200),("10분 뒤",600),("3분 후에",180),("45 sec",45),("1시간 5분 10초",3910)] {
            check(Bell.span(text) == seconds,"\(text) is \(seconds) seconds, not \(String(describing:Bell.span(text)))")
        }
        for text in ["","10","분","10분 5시간","10분 5분","101시간","0분","10분 회의","1..5분","반","30분 반","-5분","9999999초","1시간 뒤 후"] { check(Bell.span(text) == nil,"\(text) is no span: \(String(describing:Bell.span(text)))") }
        func said(_ typed: String) -> String {
            guard let wanted = Bell.read(typed,now:now,zone:seoul), let alarm = wanted.alarm(now) else { return "nothing" }
            return "\(alarm.name)|\(wanted.span.map(String.init) ?? Alarm.clock(alarm.due,now:now,zone:seoul))"
        }
        for (typed,wanted) in [("타이머 10분","|600"),("10분 타이머","|600"),("타이머 10","|600"),("타이머 1시간 30분 빨래","빨래|5400"),("타이머 라면 끓이기 3분","라면 끓이기|180"),("25분 뒤 알림 회의 준비","회의 준비|1500"),("알림 25분 후 회의","회의|1500"),
                               ("xkdlaj 10분","|600"),("timer 10 min tea","tea|600"),("set a timer for 5 minutes","|300"),("remind me to call in 10 minutes","call|600"),("timer 1 hour and 30 minutes","|5400"),("remind me in 10 minutes to call","call|600"),
                               ("알람 오후 3시 회의","회의|오후 3:00"),("알람 오후 3시에 회의","회의|오후 3:00"),("알람 3시","|오후 3:00"),("알람 10시","|오전 10:00"),("알람 8시","|오후 8:00"),("알람 08:00","|12월 26일 오전 8:00"),("알람 9시","|오후 9:00"),("알람 12시","|오후 12:00"),
                               ("알람 15:30 회의","회의|오후 3:30"),("alarm 3pm standup","standup|오후 3:00"),("알람 밤 11:30","|오후 11:30"),("알람 새벽 2:30","|12월 26일 오전 2:30"),("알람 오늘밤 11시","|오후 11:00"),("알람 내일 저녁 7:30 약","약|12월 26일 오후 7:30"),("알람 내일 밤 12시 마감","마감|12월 27일 오전 12:00"),("알람 오늘 밤 12시","|12월 26일 오전 12:00"),("알람 밤 12시","|12월 26일 오전 12:00"),
                               ("alarm tomorrow at 9am","|12월 26일 오전 9:00"),("remind me tomorrow at 9am to call mom","call mom|12월 26일 오전 9:00"),("alarm on monday at 9am","|12월 28일 오전 9:00"),("alarm at 9am tomorrow","|12월 26일 오전 9:00"),("알람 9시 내일","|12월 26일 오전 9:00"),
                               ("알람 오후 8시 저녁 약속","저녁 약속|오후 8:00"),("알람 19:00 저녁 약속","저녁 약속|오후 7:00"),("타이머 30분 아침 준비","아침 준비|1800"),("알람 새벽 2시","|12월 26일 오전 2:00"),
                               ("알람 내일 오전 9시 병원","병원|12월 26일 오전 9:00"),("알람 내일 3시","|12월 26일 오후 3:00"),("알람 3월 1일 9시 세금","세금|3월 1일 오전 9:00"),("병원 예약 내일 오전 9시 알람","병원 예약|12월 26일 오전 9:00"),
                               ("알람 월요일 오전 10시 회의","회의|12월 28일 오전 10:00"),("알람 금요일 오후 3시","|오후 3:00"),("알람 금요일 오전 8시","|1월 1일 오전 8:00"),("alarm monday 10am","|12월 28일 오전 10:00")] {
            check(said(typed) == wanted,"\(typed): \(said(typed))")
        }
        for typed in ["타이머","알람","타이머 빨래","알람 10","알람 회의","타이머 3시","10분","오후 3시 회의","알림 설정","타이머 0분","타이머 200시간","알람 어제 3시","알람 다음 주 월요일 9시","매일 9시 알람","알람 오늘 오전 8시","알람 25시","평일 오전 7시 알람","알람 3일 뒤 회의 9시","알람 11:30 밤","알람 11시 오늘밤","alarm 3:30 in the afternoon"] {
            check(said(typed) == "nothing","\(typed) sets nothing: \(said(typed))")
        }
        func alarm(_ seconds: Double, _ name: String = "", span: Int? = nil) -> Alarm { Alarm(name:name,span:span,due:now.addingTimeInterval(seconds)) }
        check(alarm(600,span:5400).title == "1시간 30분 타이머" && alarm(600,"빨래",span:600).title == "빨래" && Alarm.length(45) == "45초" && Alarm.length(0) == "0초","what it is called")
        check(alarm(600).left(now) == "10분 남음" && alarm(599.4).left(now) == "10분 남음" && alarm(59.5).left(now) == "1분 남음" && alarm(45).left(now) == "45초 남음" && alarm(3700).left(now) == "1시간 2분 남음" && alarm(-5).left(now) == "0초 남음","how long it takes")
        check(alarm(598).count(now) == "9:58" && alarm(3599).count(now) == "59:59" && alarm(3600).count(now) == nil && alarm(0.4).count(now) == "0:01" && alarm(-3).count(now) == "0:00","in the menu bar")

        // Waiting, ringing, once more, and over a restart.
        let store = Demo.store()
        var time = now, rang = [[String]]()
        let alarms = Alarms(store,now:{ time })
        alarms.rang = { rang.append($0.map(\.title)) }
        alarms.add(alarm(600,"나중")); alarms.add(alarm(60,"먼저")); alarms.add(alarm(60.5,"같이"))
        check(alarms.waiting.map(\.name) == ["먼저","같이","나중"] && alarms.ringing.isEmpty && alarms.busy,"the next one first")
        time = now+61; alarms.look()
        check(rang == [["먼저","같이"]] && alarms.waiting.map(\.name) == ["나중"] && alarms.ringing.map(\.name) == ["먼저","같이"],"those whose time has come ring at once")
        let later = Alarms(store,now:{ time })
        check(later.waiting.count == 3,"what was not seen is kept when the app closes")
        later.look(); check(later.ringing.count == 2,"and rings when it opens again")
        alarms.again(alarms.ringing[0].id)
        check(alarms.ringing.map(\.name) == ["같이"] && alarms.waiting.map(\.title) == ["먼저","나중"] && alarms.waiting[0].due == time+300,"once more in five minutes")
        check(alarms.remove(alarms.ringing[0].id)?.name == "같이" && alarms.ringing.isEmpty && alarms.remove("gone") == nil && !alarms.busy,"seen")
        alarms.waiting.forEach { alarms.remove($0.id) }
        check(store.data(forKey:"alarms") == nil && rang.count == 1,"nothing is left behind")
        for index in 0..<Alarms.most { check(alarms.add(alarm(1000+Double(index))),"\(index)") }
        check(!alarms.add(alarm(5000)) && alarms.waiting.count == Alarms.most,"not without end")

        // One that really rings, a moment from now.
        let real = Alarms(Demo.store()); var heard = 0
        real.rang = { _ in heard += 1 }; real.start(); real.add(Alarm(name:"곧",due:Date()+0.2))
        check(heard == 0,"not before its time")
        let from = Date(); while heard == 0, Date().timeIntervalSince(from) < 3 { RunLoop.main.run(until:Date()+0.02) }
        check(heard == 1 && Date().timeIntervalSince(from) < 1.5,"it rings by itself")

        let model = Demo.model()
        model.alarms = { [Alarm(id:"a",name:"빨래",span:600,due:Date()+300)] }
        model.search("타이머 10분 라면")
        check(model.shown.first?.title == "라면" && model.shown.first?.action == .alarm(Bell.Wanted(name:"라면",span:600)) && model.shown.first?.detail.hasPrefix("10분 · ") == true && model.shown.contains { $0.kind == .web },"a row that sets it")
        check(model.acts(model.shown[0]) == [.open] && !model.shown[0].lasting && model.name(.open,model.shown[0]) == "시작","and nothing else, and it is not remembered")
        model.search("타이머")
        check(model.shown.contains { $0.action == .unset("a") } && model.shown.first?.id == "command:timer","those that run are found by the word")
        model.search("빨래")
        check(model.shown.first?.action == .unset("a") && model.name(.open,model.shown[0]) == "끄기","and by their name")
        model.search("타이머 ")
        check(model.shown.last?.action == .unset("a") && model.shown[0].action == .alarm(Bell.Wanted(span:180)) && model.shown.count == 1+Bell.usual.count && Set(model.shown.map(\.id)).count == model.shown.count,"the usual lengths after the word")
        model.search("알림")
        check(model.shown.first?.title == "알림" && model.shown.first?.kind == .pane,"알림 is still a setting")
        model.search("")
        check(!model.shown.contains { $0.kind == .alarm },"none in the empty list, where ↩ would turn it off by mistake")
        var acted = [Entry.Action]()
        model.act = { entry,_ in acted.append(entry.action) }
        model.search("5분 타이머"); model.run()
        check(acted == [.alarm(Bell.Wanted(span:300))] && model.habits.isEmpty,"↩ sets it")

        let item = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName:"dog",accessibilityDescription:nil)
        DachsRun.count("9:58",on:item)
        let wide = item.button?.intrinsicContentSize.width ?? 0
        check(item.button?.title == "9:58" && item.length == NSStatusItem.variableLength && wide > 40 && wide < 90,"the time left beside the icon, \(wide) wide")
        DachsRun.count(nil,on:item)
        check(item.button?.title == "" && item.length == NSStatusItem.squareLength && item.button?.imagePosition == .imageOnly,"and the icon alone afterwards")
        NSStatusBar.system.removeStatusItem(item)

        // The panel: as tall as it needs to be, and a click works although another app is in use.
        let bells = Alarms(Demo.store())
        bells.add(Alarm(name:"빨래",span:600,due:Date()-1)); bells.add(Alarm(name:"아주 긴 이름이라서 한 줄에는 들어가지 않는 알림의 이름입니다",due:Date()-1))
        let panel = BellPanel(bells)
        panel.fit()
        let two = panel.frame.height
        check(bells.ringing.count == 2 && !panel.canBecomeKey && panel.contentView?.acceptsFirstMouse(for:nil) == true && two > 150 && two < 320,"both on one panel, \(two) high")
        bells.remove(bells.ringing[1].id); RunLoop.main.run(until:Date()+0.05); panel.fit()
        check(panel.frame.height < two*0.6,"and smaller with one, \(panel.frame.height)")
        // Off the screen, with a click made up for this window alone.
        panel.setFrameOrigin(CGPoint(x:-30000,y:-30000)); panel.orderBack(nil); RunLoop.main.run(until:Date()+0.1)
        func click(_ x: CGFloat) {
            for kind in [NSEvent.EventType.leftMouseDown,.leftMouseUp] {
                NSEvent.mouseEvent(with:kind,location:CGPoint(x:x,y:14+13),modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:panel.windowNumber,context:nil,eventNumber:0,clickCount:1,pressure:1).map(panel.sendEvent)
            }
            RunLoop.main.run(until:Date()+0.1)
        }
        click(BellView.width-14-80)
        check(bells.ringing.isEmpty && bells.waiting.map(\.title) == ["빨래"],"a click on the left button rings again later")
        bells.remove(bells.waiting[0].id); bells.add(Alarm(name:"끝",due:Date()-1)); RunLoop.main.run(until:Date()+0.1)
        click(BellView.width-14-20)
        check(bells.ringing.isEmpty && bells.waiting.isEmpty && !panel.isKeyWindow,"and one on the right button ends it, without taking the keys")
        panel.orderOut(nil)
    }

    static func colors() {
        func said(_ typed: String) -> [String] { Shade.entries(typed).map(\.title) }
        let orange = ["#FF8800","rgb(255, 136, 0)","hsl(32, 100%, 50%)"]
        for typed in ["#ff8800","#F80","rgb(255, 136, 0)","rgb(255 136 0)","RGB(255,136,0)","0xFF8800","색 ff8800","color #f80","hsl(32, 100%, 50%)","hsl(32deg 100% 50%)","#ff8800ff"] { check(said(typed) == orange || typed.hasPrefix("hsl") && said(typed)[1] == "rgb(255, 136, 0)","\(typed): \(said(typed))") }
        for (typed,wanted) in [("#000",["#000000","rgb(0, 0, 0)","hsl(0, 0%, 0%)"]),("#fff",["#FFFFFF","rgb(255, 255, 255)","hsl(0, 0%, 100%)"]),("#808080",["#808080","rgb(128, 128, 128)","hsl(0, 0%, 50%)"]),
                               ("#3366cc",["#3366CC","rgb(51, 102, 204)","hsl(220, 60%, 50%)"]),("#ff880080",["#FF880080","rgba(255, 136, 0, 0.5)","hsla(32, 100%, 50%, 0.5)"]),("rgba(255,136,0,.25)",["#FF880040","rgba(255, 136, 0, 0.25)","hsla(32, 100%, 50%, 0.25)"]),
                               ("rgb(255 136 0 / 50%)",["#FF880080","rgba(255, 136, 0, 0.5)","hsla(32, 100%, 50%, 0.5)"]),("#ff0001",["#FF0001","rgb(255, 0, 1)","hsl(360, 100%, 50%)"])] {
            check(said(typed) == wanted || typed == "#ff0001" && said(typed)[2] == "hsl(0, 100%, 50%)","\(typed): \(said(typed))")
        }
        for typed in ["ff8800","#ff88","#gggggg","rgb(256,0,0)","rgb(1,2)","rgb(1,2,3,4)","색","색 바꾸기","색 face책","hsl(400,1%,1%)","hsl(10,120%,1%)","0xff","#1","rgb()","# 1234","color"] where typed != "#ff88" { check(said(typed).isEmpty,"\(typed) is no colour: \(said(typed))") }
        // Every one of them comes back from its own numbers.
        for value in stride(from:UInt32(0),through:0xFFFFFF,by:65_793) { let code = NSColor(hex:value).code; check(said(said(code)[1])[0] == code,"\(code) there and back") }
        let model = Demo.model()
        var looked = 0
        model.find = { _,_ in looked += 1 }
        model.search("#ff8800")
        check(model.shown.prefix(3).map(\.action) == [.copy("#FF8800"),.copy("rgb(255, 136, 0)"),.copy("hsl(32, 100%, 50%)")] && looked == 0 && model.shown.contains { $0.kind == .web },"each is copied, and no file is looked for")
        model.search("#1234")
        check(looked == 1 && model.shown.first?.action == .copy("#11223344"),"a number may also be in a name")
    }
}
