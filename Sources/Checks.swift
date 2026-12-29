import AppKit
import Carbon.HIToolbox
import CryptoKit
import Quartz

/// Run with `--check`. Uses made-up apps and its own settings. Nothing is opened, copied or sent.
enum Checks {
    private static var count = 0
    static func check(_ value: Bool, _ label: String) {
        guard value else { print("FAIL: " + label); exit(1) }
        count += 1
    }
    private static let parts: [(String,() -> Void)] = [("search",search),("calc",calc),("units",units),("web",web),("ask",ask),("files",files),("habits",habits),("keys",keys),("acts",acts),("clips",clips),
                                                     ("update",update),("typing",typing),("shape",shape),("spread",spread),("themes",themes),("own",own),("tabs",tabs),("windows",windows),("dates",dates),("zones",zones),("words",words),("timers",timers),("colors",colors),("snips",snips),("controls",controls),("captures",captures),("scripts",scripts),("work",work),("hots",hots),("backup",backup),("inputs",inputs),("grants",grants),("english",english),("mac",mac),("look",look),("reach",reach),("shoot",shoot)]
    /// Shows something on the screen for a moment, so it runs only when asked for by name.
    private static let asked = ["look","reach","english"]
    static func run(_ name: String?) {
        let chosen = parts.filter { name == nil ? !asked.contains($0.0) : $0.0 == name }
        guard !chosen.isEmpty else { print("No such part"); exit(2) }
        // The parts are written for the Korean app, whatever the language of this Mac.
        Tongue.english = name == "english"
        chosen.forEach { $0.1() }
        print("\(name ?? "all"): \(count) checks passed")
    }
    private static func first(_ typed: String, _ model: RunModel) -> String? { model.search(typed); return model.shown.first?.title }

    private static func search() {
        let model = Demo.model()
        for (typed,wanted) in [("ㄱㅅㄱ","계산기"),("계ㅅ","계산기"),("rPtksrl","계산기"),("calc","계산기"),("ㅊ미ㅊ","계산기"),("ㅋㄹ","Google Chrome"),("크롬","Google Chrome"),
                               ("zmfha","Google Chrome"),("chrome","Google Chrome"),("메","메모"),("vsc","Visual Studio Code"),("vs code","Visual Studio Code"),("dd","DachsDeck"),("닥스덱","DachsDeck"),
                               ("와이파이","Wi‑Fi"),("wifi","Wi‑Fi"),("ㅂㄹㅌㅅ","Bluetooth"),("한영","키보드"),("시스템설정","시스템 설정"),("saf","Safari"),("ㄴㅁㄹㅁ","Safari")] {
            check(first(typed,model) == wanted,"\(typed) finds \(wanted), not \(model.shown.first?.title ?? "nothing")")
        }
        // Shortened, and with a letter wrong, left out, added or swapped.
        for (typed,wanted) in [("사파리","Safari"),("ㅅㅍㄹ","Safari"),("vscode","Visual Studio Code"),("gchrome","Google Chrome"),("chorme","Google Chrome"),("crome","Google Chrome"),("chrrome","Google Chrome"),
                               ("계선기","계산기"),("rPtjsrl","계산기"),("시스템 셜정","시스템 설정"),("calculater","계산기"),("비주얼 스튜디어","Visual Studio Code"),("safsri","Safari")] {
            check(first(typed,model) == wanted,"\(typed) finds \(wanted), not \(model.shown.first?.title ?? "nothing")")
        }
        for (typed,name) in [("카톡","KakaoTalk"),("카카오톡","KakaoTalk"),("포샵","포토샵"),("디코","디스코드"),("스랙","Slack"),("포토숍","포토샵")] {
            let fields = ([name] + Catalog.names("",[name])).map(Field.init)
            check((Rank.score(Query(typed),fields) ?? Rank.near(Query(typed),fields)) != nil,"\(typed) names \(name)")
        }
        for typed in ["네모","크림","보고서","report","hello","apple pie","산책하는 날","크림"] {
            model.search(typed)
            check(!model.shown.contains { [.app,.pane].contains($0.kind) },"\(typed) is taken for \(model.shown.first?.title ?? "")")
        }
        check(Rank.score(Query("포장"),[Field("포토샵")]) == nil && Rank.score(Query("vsco"),[Field("Visual Studio Code")]) == nil && Rank.score(Query("vscod"),[Field("Visual Studio Code")]) != nil,"letters that are not there name nothing")
        check(Catalog.called.values.allSatisfy { !$0.isEmpty } && Hangul.jamo(Array("계산a".utf16)[...]) == Array("ㄱㅖㅅㅏㄴa".utf16),"syllables taken apart")
        model.search("ㅅㅈ")
        check(model.shown.contains { $0.title == "사진" } && model.shown.contains { $0.title == "시스템 설정" },"initials name several")
        check(Rank.score(Query("a"),[Field("Safari")]) == nil,"one letter inside a word finds nothing")
        check(Rank.score(Query("없는말"),[Field("메모")]) == nil && Rank.score(Query(""),[Field("메모")]) == nil,"no match, no search")
        check(Rank.score(Query("메모"),[Field("메모")])! > Rank.score(Query("메모"),[Field("스티커 메모")])!,"the whole name comes first")
        for (word,wanted) in [("라이트","로"),("다크","로"),("자동","으로"),("서울","로"),("데스크탑 1","로"),("데스크탑 2","로"),("데스크탑 3","으로"),("데스크탑 6","으로"),("데스크탑 10","으로"),("","로")] {
            check(Hangul.toward(word) == wanted,"\(word)\(wanted), not \(Hangul.toward(word))")
        }
        check(Field("Visual Studio Code").starts == [0,6,12] && Field("DachsRun").starts == [0,5] && Field("Wi-Fi").starts == [0,3],"where words begin")
        model.search("없는 말입니다")
        check(model.shown.map(\.id) == ["web:google","web:naver","web:youtube","ask:chatgpt","ask:claude","ask:gemini"],"every engine and assistant when nothing fits")
        model.search("메모")
        check(model.shown.count <= RunModel.most && model.shown.suffix(2).map(\.id) == ["web:google","ask:chatgpt"] && model.shown.filter { [.web,.ask].contains($0.kind) }.count == 2,
              "one engine and one assistant after what fits")
        model.prefs.asks = false
        check(model.shown.last?.id == "web:google" && !model.shown.contains { $0.kind == .ask },"no assistant while that is off")
        model.search("없는 말입니다")
        check(model.shown.map(\.id) == ["web:google","web:naver","web:youtube"],"only the engines then")
        model.prefs.asks = true
        model.search("   ")
        check(model.shown.isEmpty,"spaces search for nothing")
        for letter in "ㅅabcdefghijklmnopqrstuvwxyz" { model.search(String(letter)); check(model.shown.count <= RunModel.most,"never more than fits") }
    }
    private static func calc() {
        func shows(_ text: String) -> String? { Calc.value(text).map { Calc.show($0) } }
        for (text,wanted) in [("1+2","3"),("2+3*4","14"),("(2+3)*4","20"),("0.1+0.2","0.3"),("10/4","2.5"),("-3+5","2"),("2^10","1,024"),("-2^2","-4"),("1,200*3","3,600"),
                              ("6×7","42"),("9÷3","3"),("30000+10%","33,000"),("30000*10%","3,000"),("50%","0.5"),("3만","30,000"),("3만 5천","35,000"),("1억 2천만","120,000,000"),
                              ("1억2,000만 / 12","10,000,000"),("3만원 * 12","360,000"),("1.5만","15,000"),("2--3","5"),("10-20","-10"),("5백","500"),
                              ("3만원의 20%","6,000"),("50000의 7.5%","3,750"),("15% of 80","12"),("3만원 20% 할인","24,000"),("30000 20% 할인","24,000"),("12,000원에서 10% 할인","10,800"),("80 25% off","60"),("5만원 10% 추가","55,000"),("20000+10000 10% 인상","33,000")] {
            check(shows(text) == wanted,"\(text) is \(wanted), not \(shows(text) ?? "nothing")")
        }
        for text in ["","2026","3.14","010-1234-5678","2026-12-25","1+","*3","1/0","(1+2","1+2)","메모","1password","만","3만 2억","1..2+1","2^1000","2^0.5","-5","1,2,","커피 20% 할인","20% 할인","3만원 할인","의 20%","of 80","15% of","10% 20% 할인"] {
            check(Calc.value(text) == nil,"\(text) is no sum")
        }
        check(Calc.value(String(repeating:"(",count:200)) == nil && Calc.value(String(repeating:"-",count:199) + "1") == nil,"deep nesting ends")
        check(Calc.korean(420_000) == "42만" && Calc.korean(120_005_000) == "1억 2,000만 5,000","amounts in words")
        check(Calc.korean(9_999) == nil && Calc.korean(Decimal(string:"12345.5")!) == nil,"no words for small or broken amounts")
        let model = Demo.model()
        model.search("3만*12")
        check(model.shown.first?.action == .copy("360000") && model.shown.first?.detail == "36만","a result is copied without commas")
    }
    private static func web() {
        check(Engine.google.url("a+b & c=d #1").absoluteString == "https://www.google.com/search?q=a%2Bb%20%26%20c%3Dd%20%231","marks are escaped")
        check(Engine.naver.url("닥스").absoluteString == "https://search.naver.com/search.naver?query=%EB%8B%A5%EC%8A%A4","Hangul is escaped")
        check(Address.url("github.com/bananapanya")?.absoluteString == "https://github.com/bananapanya" && Address.url("HTTPS://a.co")?.host == "a.co"
              && Address.url("localhost:3000")?.absoluteString == "http://localhost:3000","addresses")
        check(Address.url("192.168.0.1")?.absoluteString == "http://192.168.0.1" && Address.url("10.0.0.7:8080/a?b=1")?.absoluteString == "http://10.0.0.7:8080/a?b=1","a machine nearby by its number")
        for text in ["192.168.0","192.168.0.256","1.2.3.4.5","1.2.3.4a","1..2.3","hello","a b.com","1.5","file:///etc/passwd","javascript:alert(1)","https://","-a.com"] { check(Address.url(text) == nil,"\(text) is no address") }
        let model = Demo.model()
        check(first("naver.com",model) == "https://naver.com","an address comes first")
    }
    /// Where addresses and questions go. Worked out only: no browser and no app is opened.
    private static func ask() {
        check(Assistant.chatgpt.page("a+b & 닥스").absoluteString == "https://chatgpt.com/?q=a%2Bb%20%26%20%EB%8B%A5%EC%8A%A4" && Assistant.claude.page("닥스 산책").absoluteString == "https://claude.ai/new?q=%EB%8B%A5%EC%8A%A4%20%EC%82%B0%EC%B1%85"
              && Assistant.gemini.page("닥스").absoluteString == "https://gemini.google.com/app" && !Assistant.gemini.carries,"pages that take a question, and one that takes none")
        check(Assistant.link("com.anthropic.claudefordesktop","a b&c")?.absoluteString == "claude://claude.ai/new?q=a%20b%26c" && Assistant.link("com.openai.codex","a b")?.absoluteString == "codex://new?prompt=a%20b"
              && Assistant.link("com.openai.chat","a") == nil,"links into the apps")
        check(Browsers.flags["com.google.Chrome"] == "--incognito" && Browsers.flags["com.microsoft.edgemac"] == "--inprivate" && Browsers.flags["org.mozilla.firefox"] == "--private-window"
              && Browsers.flags["com.apple.Safari"] == nil && Browsers.known.contains("com.apple.Safari"),"how each browser is told to open a private window")
        let chrome = "com.google.Chrome", claude = "com.anthropic.claudefordesktop", outside = Demo.outside()
        var prefs = Preferences()
        let link = Address.entry("naver.com")!, search = Engine.naver.entry("닥스"), page = URL(string:"https://naver.com")!
        func does(_ entry: Entry, _ how: Act = .open) -> Errand? { outside.errand(entry,how,prefs) }
        check(prefs.browser.isEmpty && !prefs.secret && prefs.asks && prefs.assistant == .chatgpt && prefs.via == .app,"the usual browser, an ordinary window, the app first")
        check(does(link) == Errand(url:page) && does(search)?.url == Engine.naver.url("닥스") && does(link,.copy) == nil && does(link,.other) == nil && does(Demo.catalog()[0]) == nil,"an address goes to the browser of macOS")
        check(does(link,.secret)?.url == nil && does(link,.secret)?.problem?.contains("Safari") == true && !outside.hides(prefs),"Safari opens no private window when told, and nothing is opened in its place")
        check(does(link,.secret)?.problem?.contains("설정 › \(Pane.web.name)에서") == true,"with the name of the page where another browser is chosen")
        prefs.browser = chrome
        check(does(link) == Errand(url:page,app:chrome) && does(link,.secret) == Errand(url:page,app:chrome,flag:"--incognito") && outside.hides(prefs),"a chosen browser, and its private window")
        prefs.secret = true
        check(does(link) == Errand(url:page,app:chrome,flag:"--incognito") && does(search)?.flag == "--incognito" && does(link,.secret) == Errand(url:page,app:chrome),"private as the usual way, and the key for the other")
        prefs.browser = "org.mozilla.firefox"
        check(outside.browser(prefs) == "com.apple.Safari" && does(link)?.problem != nil && does(link,.secret) == Errand(url:page),"a browser that is gone leaves it to macOS")
        prefs = Preferences(); prefs.browser = chrome
        let asked = Assistant.claude.entry("닥스 산책"), other = Assistant.chatgpt.entry("닥스"), third = Assistant.gemini.entry("닥스")
        check(does(asked) == Errand(url:URL(string:"claude://claude.ai/new?q=%EB%8B%A5%EC%8A%A4%20%EC%82%B0%EC%B1%85"),app:claude),"a question goes to the app that is here")
        check(does(asked,.other) == Errand(url:Assistant.claude.page("닥스 산책"),app:chrome) && does(asked,.secret)?.flag == "--incognito" && does(asked,.secret)?.url?.host == "claude.ai","or to the web, in a private window too")
        check(does(other) == Errand(url:Assistant.chatgpt.page("닥스"),app:chrome) && does(other,.other) == nil,"without an app the web is the only way")
        check(does(third) == Errand(url:Assistant.gemini.page("닥스"),app:chrome,copies:"닥스") && does(third,.secret)?.copies == "닥스","a question that no address carries goes by the clipboard")
        prefs.via = .web
        check(does(asked)?.url?.scheme == "https" && does(asked,.other)?.app == claude,"the web first, and the key for the app")
        var old = outside
        old.helpers[.chatgpt] = "com.openai.chat"; prefs.via = .app
        check(old.errand(other,.open,prefs) == Errand(url:nil,app:"com.openai.chat",copies:"닥스"),"an app that takes no link is opened with the question on the clipboard")
        prefs.browser = ""; prefs.secret = true
        check(does(third)?.problem != nil && does(third)?.copies == nil,"nothing is copied when nothing is opened")

        let model = Demo.model()
        var acted = [(String,Act)]()
        model.act = { acted.append(($0.id,$1)) }
        model.search("없는 말입니다")
        check(model.acts(model.shown[0]) == [.open] && model.acts(model.shown[4]) == [.open,.other] && model.name(.open,model.shown[4]) == "앱에서 묻기" && model.name(.other,model.shown[4]) == "웹에서 묻기"
              && model.name(.open,model.shown[3]) == "웹에서 묻기" && model.name(.open,model.shown[0]) == "검색","what can be done depends on what is installed")
        check(model.key(kVK_Return,[.command,.shift]) && acted.isEmpty,"no key for a private window where there is none")
        model.prefs.browser = chrome
        check(model.acts(model.shown[0]) == [.open,.secret] && model.acts(model.shown[4]) == [.open,.other,.secret] && model.name(.secret,model.shown[0]) == "시크릿 창에서 검색"
              && model.name(.secret,model.shown[4]) == "시크릿 창에서 묻기","a private window where the browser has one")
        check(model.key(kVK_Return,[.command,.shift]) && acted.last! == ("web:google",.secret),"⇧⌘↩ opens it")
        model.search("없는 말입니다"); model.selected = 4
        check(model.key(kVK_Return,[.command,.option]) && acted.last! == ("ask:claude",.other),"⌥⌘↩ takes the other of app and web")
        model.search("없는 말입니다"); model.selected = 3
        let count = acted.count
        check(model.key(kVK_Return,[.command,.option]) && acted.count == count,"which an assistant without an app has not")
        model.search("naver.com")
        check(model.acts(model.shown[0]) == [.open,.secret,.copy,.nick],"an address can be copied as before")
        model.prefs.secret = true
        check(model.name(.open,model.shown[0]) == "시크릿 창에서 열기" && model.name(.secret,model.shown[0]) == "일반 창에서 열기","the names follow the usual way")
        model.search("없는 말입니다"); model.selected = 3; model.run()
        check(acted.last! == ("ask:chatgpt",.open) && model.habits.isEmpty,"a question is not kept")
        model.prefs.assistant = .gemini
        model.search("메모")
        check(model.shown.last?.id == "ask:gemini","the chosen assistant is the one offered")

        // How it looks.
        for rows in Preferences.rows {
            model.prefs.rows = rows
            for text in ["ㅅ","없는 말입니다","dachs","메모"] { model.search(text); check(model.shown.count <= rows && !model.shown.isEmpty,"\(rows) rows at most for \(text)") }
        }
        let saved = try! JSONDecoder().decode(Preferences.self,from:Data(#"{"rows":40,"tint":"neon","scale":"large","place":"middle","browser":"a.b","secret":true,"assistant":"hal","via":"web"}"#.utf8))
        check(saved.rows == 9 && saved.tint == .system && saved.scale == .large && saved.place == .middle && saved.browser == "a.b" && saved.secret && saved.assistant == .chatgpt && saved.via == .web,
              "settings that are not known fall back one by one")
        let again = try! JSONDecoder().decode(Preferences.self,from:try! JSONEncoder().encode(saved))
        check(again == saved && Preferences().rows == RunModel.most && Preferences.rows.contains(RunModel.most),"and are kept")
        let before = RootView.height(8,false)
        Theme.use(saved)
        check(Theme.sized(640) == 736 && RootView.width == 736 && RootView.height(8,false) > before && Row.height == 51,"a larger window has larger rows")
        Theme.use(Preferences())
        check(RootView.width == 640 && RootView.height(8,false) == before && Tint.allCases.filter { $0.color(Preferences.ownColor) == nil } == [.system],"and the usual one is as it was")
        check(Pane.allCases.contains(.look) && Pane.allCases.contains(.web),"the settings have pages for both")
        // A window that is lower than what it shows cuts off the round corners.
        for scale in Scale.allCases {
            model.prefs.scale = scale; Theme.use(model.prefs)
            func fits(_ what: String) {
                let rows = model.menu?.count ?? min(model.shown.count,model.prefs.rows), wanted = RootView.height(rows,model.menu != nil)
                let drawn = Demo.tall(model)
                check(abs(drawn-wanted) < 0.5,"the window is as tall as its content, \(what), \(scale.rawValue): \(wanted) for \(drawn)")
            }
            model.search(""); fits("empty")
            model.search("ㅅㅈ"); fits("with rows")
            model.toggleMenu(); fits("with acts"); model.toggleMenu()
        }
        model.search(""); Theme.use(Preferences())
    }
    private static func themes() {
        // Every theme can be read, by day and by night.
        for skin in Skin.allCases where !skin.system {
            for dark in [false,true] {
                let own = skin.palette(dark), name = "\(skin.rawValue) \(dark ? "dark" : "light")"
                check((own.paper.luminance < 0.2) == dark,"\(name) is \(dark ? "dark" : "light")")
                for paper in [own.paper,own.far] {
                    check(own.text.contrast(paper) >= 7,"\(name): text \(own.text.contrast(paper))")
                    check(own.muted.contrast(paper) >= 4.5,"\(name): muted \(own.muted.contrast(paper))")
                    check(own.accent.contrast(paper) >= 4.5,"\(name): accent \(own.accent.contrast(paper))")
                }
                for row in [own.chosen,own.beyond] { check(own.ink.contrast(row) >= 4.5,"\(name): chosen row \(own.ink.contrast(row))") }
                check(own.badge.contrast(own.accent) >= 3,"\(name): badge \(own.badge.contrast(own.accent))")
            }
        }
        // The tinted row, with its letters, its quiet letters and what was found, and every small picture on its tile. In each theme and with each accent.
        for skin in Skin.allCases where !skin.solid {
            for dark in [false,true] {
                for (tint,code) in Tint.allCases.filter({ $0 != .custom }).map({ ($0,"") }) + ["#FFFFFF","#000000","#FFFF00","#0000FF","#808080"].map({ (Tint.custom,$0) }) {
                    let own = Theme.palette(skin,dark,tint,code), name = "\(skin.rawValue) \(dark ? "dark" : "light") \(tint.rawValue) \(code)"
                    for row in [own.soft,own.softer] {
                        let text = row.blended(withFraction:own.text.alphaComponent,of:own.text.withAlphaComponent(1)) ?? own.text, quiet = row.blended(withFraction:Palette.hush,of:text) ?? text
                        check(text.contrast(row) >= 7 && quiet.contrast(row) >= 4.5,"\(name): letters on the tinted row \(text.contrast(row)), \(quiet.contrast(row))")
                        check(own.softMark.contrast(row) >= 4.5,"\(name): found letters on the tinted row \(own.softMark.contrast(row))")
                    }
                    for hue in Hue.allCases where hue != .plain {
                        for ground in [own.paper,own.soft] {
                            let tile = own.base(hue).flatMap { ground.blended(withFraction:Hue.tile(dark),of:$0) } ?? ground
                            check(own.glyph(hue).contrast(tile) >= 3,"\(name): \(hue) picture \(own.glyph(hue).contrast(tile))")
                        }
                    }
                }
            }
        }
        // So can a colour of one's own, whichever it is.
        for code in ["#FFFFFF","#000000","#FFFF00","#0000FF","#808080","#FF9500","#34C759","#BCBCBC"] {
            for skin in Skin.allCases {
                let made = Theme.palette(skin,false,.custom,code)
                check(made.ink.contrast(made.chosen) >= 4.5 && made.mark.contrast(made.paper) >= 3 && made.badge.contrast(made.accent) >= 3,"\(code) on \(skin.rawValue)")
            }
        }
        for tint in Tint.allCases where tint != .system { check(Theme.palette(.plain,true,tint,Preferences.ownColor).ink.contrast(Theme.palette(.plain,true,tint,Preferences.ownColor).chosen) >= 4.5,"\(tint.rawValue) row") }
        check(NSColor(code:"#1a2B3c")?.code == "#1A2B3C" && NSColor(code:"red") == nil && NSColor(code:"#12345") == nil && NSColor(code:"#GGGGGG") == nil,"colours as text")
        let odd = try! JSONDecoder().decode(Preferences.self,from:Data(##"{"skin":"neon","fill":"half","custom":"blue","haze":"fog","look":"dark","tint":"custom"}"##.utf8))
        check(odd.skin == .plain && odd.custom == Preferences.ownColor && odd.haze == .usual && odd.fill == .soft && odd.look == .dark && odd.tint == .custom,"looks that are not known fall back one by one")
        var kept = Preferences(); (kept.skin,kept.haze,kept.custom,kept.tint,kept.fill) = (.pixel,.thick,"#123456",.custom,.full)
        check(try! JSONDecoder().decode(Preferences.self,from:JSONEncoder().encode(kept)) == kept,"and are kept")
        check(Preferences().skin == .plain && Theme.palette(.plain,false,.system).chosen == Skin.plain.palette(false).chosen,"nothing changes until a theme is chosen")
        // Corners stay inside the window, and the steps are cut out.
        let box = CGRect(x:0,y:0,width:100,height:40), steps = Edge(radius:0,step:4).path(in:box)
        check(steps.boundingRect == box && !steps.contains(CGPoint(x:2,y:2)) && !steps.contains(CGPoint(x:98,y:38)) && steps.contains(CGPoint(x:6,y:6)) && steps.contains(CGPoint(x:50,y:1)),"corners in steps")
        for skin in Skin.allCases { check(Theme.typeface(20).pointSize == 20 && skin.edge(14).path(in:box).contains(CGPoint(x:50,y:20)),"\(skin.rawValue) has a window") }
        // From the search.
        let model = Demo.model()
        var asked = [Entry.Action]()
        model.act = { entry,_ in asked.append(entry.action) }
        for (typed,wanted) in [("테마",Entry.Action.looks),("픽셀 테마",.skin(.pixel)),("ㅍㅅㅌㅁ",.skin(.pixel)),("vlrtpf xpak",.skin(.pixel)),("리퀴드",.skin(.liquid)),("liquid",.skin(.liquid)),("다크 테마",.look(.dark)),("라이트 테마",.look(.light)),("테마 노을",.skin(.sunset))] {
            model.search(typed); model.run()
            check(asked.last == wanted,"\(typed) finds \(wanted), not \(String(describing:asked.last))")
        }
        check(first("다크 모드",model) == "화면 모드","dark mode is still a setting of the Mac")
        check(Set((Catalog.commands+Catalog.themes).map(\.id)).count == Catalog.commands.count+Skin.allCases.count+Look.allCases.count+1,"each theme once")
        for pane in Pane.allCases { check(NSImage(systemSymbolName:pane.symbol,accessibilityDescription:nil) != nil,"symbol \(pane.symbol)") }
        for theme in Catalog.themes { if case .symbol(let name) = theme.icon { check(NSImage(systemSymbolName:name,accessibilityDescription:nil) != nil,"symbol \(name)") } }
    }
    private static func habits() {
        let now = Date(), day = 86400.0
        var habits = Habits()
        habits.note("a","ㅅ",now:now); habits.note("a","ㅅ",now:now)
        check(abs(habits.weight("a",now:now)-2) < 0.001 && abs(habits.weight("a",now:now+14*day)-1) < 0.001,"habits fade by half in two weeks")
        check(habits.weight("a",now:now-day) <= 2.001,"a clock set back does not add weight")
        for i in 0..<400 { habits.note("x\(i)","q\(i)",now:now+Double(i)) }
        check(habits.uses.count <= Habits.limit && habits.picks.count <= Habits.limit,"habits stay small")

        let store = Demo.store(), model = RunModel(store:store)
        model.use(Demo.catalog())
        model.search("ㅅㅈ")
        let wanted = model.shown.firstIndex { $0.title == "시스템 설정" }!, before = model.shown[0].title
        check(before != "시스템 설정","another one is first to begin with")
        var acted = [String]()
        model.act = { entry,_ in acted.append(entry.title) }
        model.run(wanted)
        model.search("")
        check(acted == ["시스템 설정"] && first("ㅅㅈ",model) == "시스템 설정","what was chosen comes first the next time")
        model.search("")
        check(model.shown.map(\.title) == ["시스템 설정"],"an empty search shows what is used")
        let again = RunModel(store:store)
        again.use(Demo.catalog())
        check(first("ㅅㅈ",again) == "시스템 설정","habits last")
        again.search("비밀 검색어"); again.run(); again.search("1+2"); again.run()
        check(again.habits == model.habits,"sums and web searches are not kept")
        again.prefs.learns = false
        check(first("ㅅㅈ",again) == before,"nothing learned while that is off")
        again.prefs.learns = true
        // One of them alone.
        let one = again.shown.first { $0.title == "시스템 설정" }!, other = again.shown.first { $0.title != "시스템 설정" && $0.lasting }!
        check(again.acts(one).last == .unlearn && !again.acts(other).contains(.unlearn),"only what was learned can be forgotten")
        again.search("메모"); again.run(); again.search("ㅅㅈ"); again.toggleMenu(); again.type("빼기")
        var shut = 0; again.close = { shut += 1 }
        check(again.menu == [.unlearn] && again.key(kVK_Return,[]) && shut == 0 && again.menu == nil && first("ㅅㅈ",again) == before && !again.habits.knows(one.id) && again.habits.knows("app:com.apple.Notes"),"one entry can be forgotten without the rest")
        check(!Habits.load(store).knows(one.id),"for good")
        again.forgetHabits()
        check(again.habits.isEmpty && store.data(forKey:"habits") == nil && first("ㅅㅈ",again) == before,"habits can be erased")
    }
    private static func keys() {
        let model = Demo.model()
        var acted = [(String,Act)](), closed = 0, settings = 0
        model.act = { acted.append(($0.title,$1)) }
        model.close = { closed += 1 }
        model.openSettings = { settings += 1 }
        model.search("ㅅㅈ")
        check(model.key(kVK_DownArrow,[.numericPad,.function]) && model.selected == 1 && model.key(kVK_UpArrow,[]) && model.selected == 0,"arrows")
        check(model.key(kVK_UpArrow,[]) && model.selected == model.shown.count-1 && model.key(kVK_Tab,[]) && model.selected == 0,"around the ends")
        check(!model.key(kVK_Return,[],composing:true) && acted.isEmpty,"an open syllable keeps its ↩")
        check(model.key(kVK_Return,[],repeated:true) && acted.isEmpty,"a held ↩ opens nothing")
        let second = model.shown[1].title
        check(model.key(kVK_ANSI_2,.command,composing:true) && acted.last?.0 == second && closed == 1,"⌘2")
        model.search("메모")
        check(model.key(kVK_Return,.command) && acted.last?.1 == .reveal && acted.last?.0 == "메모","⌘↩ shows an app in Finder")
        model.search("와이파이")
        let before = acted.count
        check(model.key(kVK_Return,.command) && acted.count == before,"a setting has no place in Finder")
        check(!model.key(kVK_ANSI_C,.command) && !model.key(kVK_ANSI_A,[]),"other keys go to the field")
        check(model.key(kVK_ANSI_Comma,.command) && settings == 1,"⌘,")
        closed = 0
        check(model.key(kVK_Escape,[]) && model.text.isEmpty && closed == 0 && model.key(kVK_Escape,[]) && closed == 1,"esc clears, then closes")
        check(Shortcut.standard.refusal == nil && Shortcut.standard.label == "⌥Space" && Shortcut(code:kVK_ANSI_A,flags:optionKey).refusal != nil,"which keys may open the search")
        let old = try! JSONDecoder().decode(Preferences.self,from:Data(#"{"engine":"altavista","learns":false}"#.utf8))
        check(old.engine == .google && !old.learns && old.key == .standard,"an unknown setting leaves the rest")
        // A held key stops at the ends, and so does a step of a page.
        model.search("ㅅㅈ")
        let last = model.shown.count-1
        check(last > 1 && model.key(kVK_UpArrow,[],repeated:true) && model.selected == 0 && model.key(kVK_DownArrow,.command) && model.selected == last && model.key(kVK_DownArrow,[],repeated:true) && model.selected == last,"a held arrow stops at the end")
        check(model.key(kVK_UpArrow,.command) && model.selected == 0 && model.key(kVK_PageDown,[]) && model.selected == min(last,model.prefs.rows) && model.key(kVK_PageUp,[]) && model.selected == 0
              && model.key(kVK_End,[]) && model.selected == last && model.key(kVK_Home,[]) && model.selected == 0 && model.key(kVK_DownArrow,[]) && model.selected == 1,"first, last and a page at a time")
        // What was typed comes back when the search closed on its own, but not once something was opened.
        model.search("와이파이"); model.forget(); model.show()
        check(model.text == "와이파이" && model.returned && model.shown.first?.title == "Wi‑Fi","a search that was cut short comes back")
        model.search("와이파"); check(!model.returned,"typing goes on from there")
        model.forget(); model.show(Date()+RunModel.returns+1)
        check(model.text.isEmpty && !model.returned,"but not after a while")
        model.close = { closed += 1; model.forget() }
        model.search("와이파이"); model.run(); model.show()
        check(model.text.isEmpty,"nor after something was opened")
        model.search("와이파이"); _ = model.key(kVK_Escape,[]); _ = model.key(kVK_Escape,[]); model.show()
        check(model.text.isEmpty,"nor after esc")
        model.search("ㅅㅈ"); model.selected = 1
        let kept = model.shown[1].id
        model.use(Demo.catalog().reversed())
        check(model.shown[model.selected].id == kept,"the chosen row stays chosen when apps are read again")
    }
    /// The field hands over Hangul before the syllable is closed.
    private static func typing() {
        let model = Demo.model(), panel = RunPanel(model)
        panel.setFrameOrigin(CGPoint(x:-30000,y:-30000))
        panel.orderBack(nil)
        RunLoop.main.run(until:Date()+0.3)
        panel.focusSearch()
        guard let editor = panel.firstResponder as? NSTextView else { check(false,"the field takes the keys"); return }
        editor.setMarkedText("메",selectedRange:NSRange(location:1,length:0),replacementRange:NSRange(location:NSNotFound,length:0))
        check(editor.hasMarkedText() && model.text == "메" && model.shown.first?.title == "메모","an open syllable already searches")
        editor.insertText("메모",replacementRange:editor.markedRange())
        check(model.text == "메모","typed text")
        model.search("")
        RunLoop.main.run(until:Date()+0.1)
        check(editor.string.isEmpty,"esc empties the field")
        // The acts have the field while they are shown.
        model.search("메모"); model.toggleMenu()
        RunLoop.main.run(until:Date()+0.1)
        check(editor.string.isEmpty,"the field is free for the name of an act")
        editor.insertText("복사",replacementRange:editor.selectedRange())
        check(model.menu == [.copy,.path] && model.text == "메모","which is typed there")
        _ = model.key(kVK_Escape,[]); _ = model.key(kVK_Escape,[])
        RunLoop.main.run(until:Date()+0.1)
        check(editor.string == "메모" && editor.selectedRange() == NSRange(location:2,length:0),"and the search is back after it, to be typed on")
        for _ in 0..<2 { _ = model.key(kVK_ANSI_K,.command); RunLoop.main.run(until:Date()+0.1) }
        check(editor.string == "메모" && editor.selectedRange() == NSRange(location:2,length:0),"nor is it marked after a look at the acts")
        // A syllable that is still open while the acts become fewer stays open.
        _ = model.key(kVK_ANSI_K,.command); RunLoop.main.run(until:Date()+0.1)
        editor.setMarkedText("복",selectedRange:NSRange(location:1,length:0),replacementRange:NSRange(location:NSNotFound,length:0))
        check(editor.hasMarkedText() && editor.string == "복" && model.typed == "복" && model.menu?.prefix(2) == [.copy,.path],"an open syllable finds an act and stays open")
        editor.insertText("복",replacementRange:editor.markedRange())
        _ = model.key(kVK_Escape,[]); _ = model.key(kVK_Escape,[]); RunLoop.main.run(until:Date()+0.1)
        model.forget(); model.show(); panel.focusSearch(marking:model.returned)
        check(editor.string == "메모" && editor.selectedRange() == NSRange(location:0,length:2),"what came back is marked, so that typing replaces it")
        editor.insertText("계",replacementRange:editor.selectedRange())
        check(model.text == "계","as it does")
        model.search("타이머 "); RunLoop.main.run(until:Date()+0.1); panel.focusSearch(marking:model.returned)
        check(editor.selectedRange() == NSRange(location:4,length:0),"what is put there to be gone on with is not")
        panel.fit(3)
        let top = panel.frame.maxY
        panel.fit(8)
        check(panel.frame.maxY == top && panel.frame.height == RootView.height(8,false),"the list grows downward")
        panel.fit(4,menu:true)
        check(panel.frame.maxY == top && panel.frame.height == RootView.height(4,true) && RootView.height(4,true) < RootView.height(4,false)+40,"acts take the place of the list")
        panel.orderOut(nil)
    }
    private static func spread() {
        let size = CGSize(width:1180,height:700), model = Demo.overview(size,.previews)
        let tiles = Array(model.spread.tiles.values), cards = model.spread.cards.map(\.frame), room = CGRect(origin:.zero,size:size)
        check(tiles.count == 6 && cards.count == 3 && cards.allSatisfy(room.contains),"every window and desktop has a place")
        for (i,a) in tiles.enumerated() { for b in tiles[(i+1)...] { check(!a.intersects(b),"windows do not overlap") } }
        for window in model.windows { check(model.spread.desk(at:CGPoint(x:model.spread.tiles[window.id]!.midX,y:model.spread.tiles[window.id]!.midY))?.id == window.desk,"windows lie on their own desktop") }
        for count in [0,1,2,5,9,30] {
            let desks = (1...max(1,count)).map { Desk(id:UInt64($0),display:0,number:$0,shown:$0 == 1) }
            let many = (0..<count*2).map { Win(id:CGWindowID($0+1),pid:1,app:"a",title:"",bounds:CGRect(x:0,y:0,width:400,height:300),desk:1,path:"") }
            let made = Spread(desks,many,in:size,.previews)
            check(made.tiles.count == many.count && made.cards.allSatisfy { room.insetBy(dx:-1,dy:-1).contains($0.frame) },"\(count) desktops fit")
        }
        let crowd = (0..<24).map { Win(id:CGWindowID($0+1),pid:1,app:"a",title:"",bounds:CGRect(x:0,y:0,width:[300,1600,700][$0%3],height:[900,1000,200][$0%3]),desk:1,path:"") }
        let packed = Spread((1...3).map { Desk(id:UInt64($0),display:0,number:$0) },crowd,in:size,.previews), places = Array(packed.tiles.values)
        check(places.allSatisfy { packed.cards[0].frame.contains($0) },"24 windows of all shapes stay on their desktop")
        for (i,a) in places.enumerated() { for b in places[(i+1)...] { check(!a.intersects(b),"and beside each other") } }
        list()
        var focused = [String](), moved = [(String,UInt64)](), closed = 0
        model.focus = { focused.append($0.name) }
        model.move = { moved.append(($0.name,$1.id)); return true }
        model.close = { closed += 1 }
        check(model.selected == 1,"the front window is chosen first")
        for code in [kVK_RightArrow,kVK_DownArrow,kVK_LeftArrow,kVK_UpArrow] { _ = model.key(code,[]) }
        for _ in 0..<6 { _ = model.key(kVK_RightArrow,[.numericPad]) }
        check(model.chosen?.desk == 7,"arrows cross from desktop to desktop")
        for _ in 0..<6 { _ = model.key(kVK_LeftArrow,[]) }
        check(model.chosen?.desk == 1,"and back")
        var seen = Set<CGWindowID>()
        for _ in 0..<6 { seen.insert(model.selected!); _ = model.key(kVK_Tab,[]) }
        check(seen.count == 6,"Tab goes through all")
        model.search("ㄱㅎㅇ")
        check(model.windows.map(\.title) == ["신제품 기획안"] && model.key(kVK_Return,[]) && focused == ["신제품 기획안"] && closed == 1,"a window is found by its initials")
        model.search("")
        let note = model.windows.first { $0.id == 1 }!, inside = { (id: UInt64) -> CGPoint in let f = model.spread.cards.first { $0.desk.id == id }!.frame; return CGPoint(x:f.midX,y:f.minY+8) }
        model.drag(note,CGSize(width:9,height:9),inside(7))
        check(model.target == 7,"the desktop under the mouse shows itself")
        model.drop(note,inside(7))
        check(moved.count == 1 && moved[0] == ("신제품 기획안",7) && model.windows.first { $0.id == 1 }?.desk == 7 && model.dragged == nil && model.selected == 1,"dropped on the other display")
        let calm = model.windows.first { $0.id == 2 }!
        var carried = [(CGWindowID,UInt64)]()
        model.carry = { carried.append(($0.id,$1.id)) }
        model.drag(calm,.zero,inside(5))
        check(model.target == 5,"a hidden desktop offers itself")
        model.drop(calm,inside(5))
        check(carried.count == 1 && carried[0] == (2,5) && moved.count == 1 && calm.desk == 1,"and the window is carried there")
        model.selected = 2
        check(model.key(kVK_RightArrow,.command) && carried.count == 2 && carried[1] == (2,5) && moved.count == 1,"⌘→ goes to the next desktop")
        model.selected = 4
        check(model.key(kVK_LeftArrow,.command) && carried.count == 3 && carried[2] == (4,1) && model.key(kVK_RightArrow,.command) && carried.count == 4 && carried[3] == (4,7),"windows come from a hidden one too")
        model.drop(calm,inside(1)); model.drop(calm,CGPoint(x:-5,y:-5))
        check(moved.count == 1 && carried.count == 4,"the same desktop or none moves nothing")
        let row = [Desk(id:1,display:0,number:1,shown:true),Desk(id:9,display:0,number:1,full:true),Desk(id:5,display:0,number:2),Desk(id:7,display:1,number:1,shown:true)]
        check(Carry.way(row,1,5) == 2 && Carry.way(row,5,9) == -1 && Carry.way(row,7,7) == 0 && Carry.way(row,1,7) == nil,"steps count full screens and stay on one display")
        check(!model.takes(row[1],calm) && model.takes(row[2],calm),"a full screen takes no window")
        let grips = Carry.grips(CGRect(x:100,y:100,width:500,height:400),CGRect(x:127,y:108,width:14,height:14),CGRect(x:147,y:108,width:14,height:14))
        check(grips == [CGPoint(x:134,y:104),CGPoint(x:167,y:115)] && Carry.grips(CGRect(x:0,y:0,width:9,height:9),nil,nil).isEmpty,"a window is held beside its buttons")
        model.drag(calm,.zero,inside(7))
        check(model.key(kVK_Escape,[]) && model.dragged == nil && closed == 1,"esc lets go of a dragged window")
        model.control = false
        model.drop(calm,inside(7))
        check(moved.count == 1,"nothing moves without permission")
        let left = CGRect(x:0,y:30,width:1000,height:700), right = CGRect(x:1000,y:0,width:2000,height:1400)
        check(Reach.fit(CGRect(x:0,y:30,width:500,height:700),from:left,to:right) == CGRect(x:1000,y:0,width:500,height:700)
              && Reach.fit(CGRect(x:500,y:30,width:500,height:350),from:left,to:right).maxX == 3000
              && Reach.fit(CGRect(x:1000,y:0,width:2000,height:1400),from:right,to:left) == left,"a place on the other display")
        let raw: [[String:Any]] = [["Display Identifier":"A","Current Space":["id64":UInt64(5)],"Spaces":[["id64":UInt64(1),"type":0],["id64":UInt64(9),"type":4],["id64":UInt64(5),"type":0]]]]
        let desks = Desks.parse(raw)
        check(desks.map(\.number) == [1,1,2] && desks.map(\.shown) == [false,false,true] && desks[1].title(1) == "전체 화면" && desks[2].title(2) == "모니터 1 · 데스크탑 2","desktops are numbered as in Mission Control")
        check(Shortcut.windows.label == "⌥⇧Space" && Shortcut.windows.refusal == nil,"the key for the windows")
    }
    private static func list() {
        let model = Demo.overview(CGSize(width:640,height:600),.list), order = model.windows.map(\.id), cards = model.spread.cards
        check(Preferences().showing == .list && Showing.allCases == [.list,.previews],"a list is what comes first")
        check((try? JSONDecoder().decode(Preferences.self,from:Data("{\"look\":\"dark\",\"showing\":\"cube\"}".utf8))).map { $0.showing == .list && $0.look == .dark } == true,"an unknown way of showing falls back to the list")
        check(cards.count == 3 && model.windows.allSatisfy { window in cards.first { $0.desk.id == window.desk }!.frame.contains(model.spread.tiles[window.id]!) },"rows lie under their desktop")
        check(cards.last!.frame.maxY+Spread.edge == model.spread.height,"the height is what the rows need")
        var seen = [model.selected!]
        for _ in 0..<7 { _ = model.key(kVK_DownArrow,[]); if seen.last != model.selected { seen.append(model.selected!) } }
        check(seen == order,"down goes through every row and stops at the last")
        check(!model.key(kVK_LeftArrow,[]) && !model.key(kVK_RightArrow,[]),"left and right stay with the text")
        var moved = [UInt64](), turned = 0
        model.move = { moved.append($1.id); return true }
        model.turned = { turned += 1 }
        let note = model.windows[0]
        model.drag(note,.zero,CGPoint(x:300,y:cards[2].frame.minY+5)); check(model.target == 7,"a row can be dragged to the other display")
        model.drop(note,CGPoint(x:300,y:cards[2].frame.minY+5)); check(moved == [7],"and dropped")
        model.search("ㅅㅈㅍ"); check(model.spread.cards.count == 1 && model.spread.tiles.count == 1,"desktops without a match are left out")
        model.search("없는 창"); check(model.spread.cards.isEmpty && model.selected == nil,"nothing found")
        model.search("")
        check(model.key(kVK_ANSI_2,.command) && model.showing == .previews && model.key(kVK_ANSI_2,.command) && turned == 1 && model.key(kVK_ANSI_1,.command) && model.showing == .list && turned == 2,"⌘1 and ⌘2 switch")
        let empty = Spread([Desk(id:1,display:0,number:1),Desk(id:2,display:0,number:2)],[],in:CGSize(width:640,height:600),.list)
        check(empty.desk(at:CGPoint(x:50,y:empty.cards[1].frame.midY))?.id == 2,"an empty desktop can still be dropped on")
    }
    private static func units() {
        func shows(_ text: String) -> String? { Units.entry(text)?.title }
        for (text,wanted) in [("32평","105.79 ㎡"),("100 m2 평","30.25 평"),("100제곱미터는 몇 평","30.25 평"),("10km","6.2137 mi"),("10km를 마일로","6.2137 mi"),("10 km to mi","6.2137 mi"),
                              ("5 ft in cm","152.4 cm"),("5 ft in","60 in"),("24in","60.96 cm"),("72 f c","22.2222 ℃"),("100 c f","212 ℉"),("-40 f c","-40 ℃"),("0 c k","273.15 K"),
                              ("1kg","2.2046 lb"),("3근","1.8 kg"),("5돈","18.75 g"),("1.5만 평","49,586.78 ㎡"),("2gb","2,048 MB"),("90분 시간","1.5 시간"),("2주 일","14 일"),
                              ("100km/h","62.1371 mph"),("500ml","0.5 L"),("1 mm km","0.000001 km"),("(1+2)*10 cm m","0.3 m"),("3만 5천 평","115,702.48 ㎡")] {
            check(shows(text) == wanted,"\(text) is \(wanted), not \(shows(text) ?? "nothing")")
        }
        for text in ["4k","5g","3d","3분","3일","2026","1password","10 km in kg","10km km","km","10","12 monkeys","3만","1+2","10 평 원","10 평 은 는","평",""] {
            check(Units.read(text) == nil,"\(text) is no amount of anything")
        }
        let model = Demo.model()
        model.search("32평")
        check(model.shown.first?.action == .copy("105.79") && model.shown.first?.detail == "32 평" && model.shown.first?.verb == "결과 복사","an amount is copied like a sum")
        model.search("3만 5천 * 12")
        check(model.shown.first?.title == "420,000","sums stay sums")
    }
    private static func files() {
        check(Files.predicate("a") == nil && Files.predicate("   ") == nil && Files.predicate(String(repeating:"가 ",count:7)) == nil,"too little or too much to look for")
        check(Files.predicate("보고서") == #"(kMDItemFSName == "*보고서*"cd || kMDItemFSName == "*qhrhtj*"cd)"#,"a name, and the same keys in the other input source")
        check(Files.predicate(#"a"b\c*"#) == #"(kMDItemFSName == "*a\"b\\c\**"cd)"#,"marks of the search itself are escaped")
        check(Files.predicate("4분기 pdf")?.components(separatedBy:" && ").count == 2,"every word must be there")
        let home = "/Users/dachs"
        for path in ["/Documents/a.txt","/Library/Mobile Documents/com~apple~CloudDocs/a.txt","/Desktop","/dev/app.js"] { check(Files.keeps(home+path,home:home),"\(path) is kept") }
        for path in ["/Library/Caches/a","/.ssh/config","/Applications/A.app","/dev/A.app/Contents/Info.plist","/dev/node_modules/a/b.js","x/a.txt",""] { check(!Files.keeps(home+path,home:home),"\(path) is left out") }
        check(!Files.keeps("/Users/other/a.txt",home:home),"only the home folder")
        check(Files.used("a == 1 || b == 2") == "(a == 1 || b == 2) && kMDItemLastUsedDate > $time.iso(2001-01-02T00:00:00Z)" && MDQueryCreate(kCFAllocatorDefault,Files.used(Files.predicate("보고서")!) as CFString,nil,nil) != nil,"what was opened before is looked for on its own")
        check(Files.place(home+"/Documents/기획/a.txt",home:home) == "~/Documents/기획" && Files.place(home+"/a.txt",home:home) == "~"
              && Files.place(home+"/Library/Mobile Documents/com~apple~CloudDocs/여행/a.txt",home:home) == "iCloud Drive/여행","folders as they are read")
        let model = Demo.model()
        var acted = [(String,Act)]()
        model.act = { acted.append(($0.title,$1)) }
        model.search("기획안")
        check(model.shown.map(\.kind) == [.file,.web,.ask] && model.shown[0].title == "신제품 기획안.pages" && model.shown[0].detail == "~/Documents/기획","a file is found by its name")
        check(model.acts(model.shown[0]) == [.open,.with,.reveal,.look,.copy,.path,.rename,.move,.trash],"what can be done with a file")
        check(model.key(kVK_ANSI_Y,.command) && acted.last?.1 == .look,"⌘Y looks at a file")
        model.run()
        check(acted.last?.1 == .open && model.habits.isEmpty,"an opened file is not kept")
        check(first("rlghlrdks",model) == "신제품 기획안.pages","with the wrong input source too")
        model.search("메모")
        check(model.shown.first?.kind == .app,"apps come before files")
        model.search("dachs")
        check(model.shown.first?.title == "DachsDeck" && model.shown.contains { $0.kind == .file } && model.shown.suffix(2).map(\.kind) == [.web,.ask] && model.shown.count <= RunModel.most,"files follow what is here, before the web")
        for text in ["1+2","32평","naver.com","ㄱ"," "] { model.search(text); check(!model.shown.contains { $0.kind == .file },"\(text) is no name of a file") }
        model.search("dachsrun-0.1.0.dmg")
        check(model.shown.map(\.kind) == [.link,.file,.web,.ask],"a name with a dot is looked for as a file too")
        // Files that come in late.
        let slow = Demo.model()
        var waiting = [(String,([Entry]) -> Void)]()
        slow.find = { waiting.append(($0,$1)) }
        slow.search("dachs")
        check(waiting.count == 1 && !slow.shown.contains { $0.kind == .file },"files are looked for apart")
        slow.selected = 1
        let kept = slow.shown[1].id
        waiting[0].1(Demo.find("dachs"))
        check(slow.shown.contains { $0.kind == .file } && slow.shown[slow.selected].id == kept,"they come in without moving a row chosen by hand")
        slow.search("기획")
        check(slow.shown.first?.kind == .web,"nothing here is named so")
        waiting[1].1(Demo.find("기획"))
        check(slow.shown.first?.kind == .file && slow.selected == 0,"a file that comes in first is the one ↩ opens")
        slow.search("기획안")
        check(slow.shown.first?.title == "신제품 기획안.pages","what still fits stays while the next search runs")
        slow.search("기획서")
        check(!slow.shown.contains { $0.kind == .file },"what no longer fits goes at once")
        waiting[2].1(Demo.find("기획안"))
        check(!slow.shown.contains { $0.kind == .file },"an answer to an older search is dropped")
        slow.prefs.files = false
        let before = waiting.count
        slow.search("기획")
        check(waiting.count == before && !slow.shown.contains { $0.kind == .file },"nothing is looked for while that is off")
    }
    /// On clipboards of its own and in a folder of its own, with a key that is thrown away. The real clipboard and the keychain are left alone.
    private static func clips() {
        let board = NSPasteboard.withUniqueName(), text = NSPasteboard.PasteboardType.string
        defer { board.releaseGlobally() }
        func put(_ types: [NSPasteboard.PasteboardType:String]) { board.clearContents(); let item = NSPasteboardItem(); for (type,value) in types { item.setString(value,forType:type) }; board.writeObjects([item]) }
        func read() -> Captured? { if case .found(let captured) = Board.read(board) { return captured } else { return nil } }
        put([text:"신제품 기획안"])
        check(read()?.clip.kind == .text && read()?.clip.text == "신제품 기획안" && read()?.payload.first?[text.rawValue] == Data("신제품 기획안".utf8),"copied words are read")
        put([text:" https://example.com/a?b=1 "])
        check(read()?.clip.kind == .link && Board.isLink("mailto:a@example.com") && !Board.isLink("example.com") && !Board.isLink("https://a b") && !Board.isLink("file:///etc"),"an address is a link")
        check(Board.digest(.link,[Data("a".utf8)]) == Board.digest(.text,[Data("a".utf8)]) && Board.digest(.text,[Data("a".utf8)]) != Board.digest(.file,[Data("a".utf8)])
              && Board.digest(.text,[Data("ab".utf8),Data("c".utf8)]) != Board.digest(.text,[Data("a".utf8),Data("bc".utf8)]),"the same words are one entry, whatever they are taken for")
        for mark in ["org.nspasteboard.ConcealedType","org.nspasteboard.TransientType","com.agilebits.onepassword"] {
            put([text:"hunter2",NSPasteboard.PasteboardType(mark):""])
            check(read() == nil,"what a password app marks is left out: \(mark)")
        }
        put([text:"   \n "]); check(read() == nil,"blank space is nothing")
        board.clearContents(); check(read() == nil,"an empty clipboard is nothing")
        put([text:"굵은 글",.rtf:"{\\rtf1 x}"])
        check(read()?.payload.first?[NSPasteboard.PasteboardType.rtf.rawValue] != nil,"formatting is kept")
        board.clearContents(); board.writeObjects([URL(fileURLWithPath:"/System/Applications/Notes.app") as NSURL,URL(fileURLWithPath:"/tmp/../etc/hosts") as NSURL])
        check(read()?.clip.kind == .file && read()?.clip.files == ["/System/Applications/Notes.app","/etc/hosts"] && read()?.payload.isEmpty == true && read()?.clip.content == "Notes.app, hosts","copied files are kept by their path")
        let dot = NSImage(size:CGSize(width:8,height:6),flipped:false) { NSColor.red.setFill(); $0.fill(); return true }, tiff = dot.tiffRepresentation!
        board.clearContents(); board.setData(tiff,forType:.tiff)
        let image = read().flatMap(Board.finish)
        check(image?.clip.kind == .image && image?.payload.first?.keys.first == NSPasteboard.PasteboardType.png.rawValue && (image?.clip.width ?? 0) > 0 && image?.clip.bytes == image?.payload.first?.values.first?.count
              && image?.clip.content.hasPrefix("이미지 ") == true,"an image is kept as PNG, with its size")
        check(Board.finish(Captured(clip:Clip(kind:.image),payload:[[NSPasteboard.PasteboardType.png.rawValue:Data("no image".utf8)]])) == nil,"what is no image is refused")
        check(Board.limit == 50 << 20,"one copy may be 50 MB")

        // Writing back.
        let words = Clip(kind:.text,text:"가나다"), rich: Payload = [[text.rawValue:Data("가나다".utf8),NSPasteboard.PasteboardType.rtf.rawValue:Data("{\\rtf1 x}".utf8)]]
        check(Board.write(words,rich,plain:false,to:board) == board.changeCount && board.data(forType:.rtf) != nil && board.string(forType:text) == "가나다","a clip goes back with its formatting")
        check(Board.write(words,rich,plain:true,to:board) != nil && board.data(forType:.rtf) == nil && board.string(forType:text) == "가나다","or without it")
        check(Board.write(Clip(kind:.file,files:["/no/such/file"]),[],plain:false,to:board) == nil && board.string(forType:text) == "가나다","files that are gone leave the clipboard alone")
        check(Board.write(Clip(kind:.file,files:["/etc/hosts","/no/such"]),[],plain:false,to:board) != nil && board.string(forType:.fileURL)?.hasSuffix("/etc/hosts") == true,"those that remain are written")
        if let image { check(Board.write(image.clip,image.payload,plain:true,to:board) != nil && board.data(forType:.png) != nil && board.data(forType:.tiff) != nil,"an image stays an image, for old apps too") }

        // Watching.
        let now = Date()
        check(ClipWatcher.hidden("com.1password.1password",[],nil,excluded:Board.secrets,now:now) && ClipWatcher.hidden("com.apple.Safari",[],"com.bitwarden.desktop",excluded:Board.secrets,now:now)
              && ClipWatcher.hidden("com.apple.Safari",[("com.apple.Passwords",now-0.5)],nil,excluded:Board.secrets,now:now),"nothing is kept from a password app, even one that was just left")
        check(!ClipWatcher.hidden("com.apple.Safari",[("com.apple.Passwords",now-3)],nil,excluded:Board.secrets,now:now) && !ClipWatcher.hidden(nil,[],nil,excluded:Board.secrets,now:now),"other apps are kept")
        let watcher = ClipWatcher(board)
        var taken = [Captured]()
        watcher.found = { taken.append($0) }
        func wait() { watcher.look(); RunLoop.main.run(until:Date()+0.15) }
        wait(); check(taken.isEmpty,"what was there before is not taken")
        put([text:"새로 복사"]); wait(); wait()
        check(taken.map(\.clip.text) == ["새로 복사"],"a new copy is taken once")
        watcher.skip(Board.write(words,rich,plain:false,to:board)); wait()
        check(taken.count == 1,"the app's own writes are not copies")
        put([text:"암호",NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"):""]); wait()
        check(taken.count == 1 && !watcher.running,"a marked copy is passed over")

        // Files on disk.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("dachsrun-check-\(UUID().uuidString)",isDirectory:true), home = folder.appendingPathComponent("Clips",isDirectory:true)
        defer { try? FileManager.default.removeItem(at:folder) }
        let key = SymmetricKey(size:.bits256), vault = try! Vault(folder:home,key:key)
        var kept = Clip(kind:.text,text:"비밀 아닌 글",app:"메모")
        kept.digest = Board.digest(.text,[Data(kept.text.utf8)])
        try! vault.save(kept,rich)
        let names = try! FileManager.default.contentsOfDirectory(atPath:home.path).sorted(), raw = try! Data(contentsOf:home.appendingPathComponent(kept.id.uuidString + ".meta"))
        check(names == [kept.id.uuidString + ".data",kept.id.uuidString + ".meta"] && raw.range(of:Data("비밀".utf8)) == nil && raw.range(of:Data("메모".utf8)) == nil,"two sealed files for a clip, with nothing readable in them")
        check(vault.load().clips == [kept] && vault.load().damaged == 0 && (try? vault.payload(kept.id)) == rich,"they come back with the key")
        let stranger = try! Vault(folder:home,key:SymmetricKey(size:.bits256))
        check(stranger.load().clips.isEmpty && stranger.load().damaged == 1 && (try? stranger.payload(kept.id)) == nil,"and not with another")
        let twin = UUID()
        try! FileManager.default.copyItem(at:home.appendingPathComponent(kept.id.uuidString + ".meta"),to:home.appendingPathComponent(twin.uuidString + ".meta"))
        check(vault.load().clips == [kept] && vault.load().damaged == 1,"a file under another name is not believed")
        check(Vault.holds(home),"a folder knows that it holds clips")
        let disk = ClipHistory(vault:vault)
        check(disk.saved && disk.clips == [kept] && disk.payload(kept) == rich,"the history starts from the files")
        var later = Captured(clip:Clip(kind:.link,text:"https://example.com"),payload:[[text.rawValue:Data("https://example.com".utf8)]])
        later.clip.digest = Board.digest(.link,[Data(later.clip.text.utf8)])
        disk.add(later); disk.update(kept.id) { $0.pinned = true }; disk.settle()
        check(ClipHistory(vault:vault).clips.map(\.text) == ["https://example.com","비밀 아닌 글"] && ClipHistory(vault:vault).clips.last?.pinned == true,"what is added and changed is on disk")
        disk.clear(); disk.settle()
        check(ClipHistory(vault:vault).clips.isEmpty && !Vault.holds(home),"and what is cleared is gone from it, with what could not be read")
        Vault.wipe(home)
        check(!Vault.holds(home) && (try? FileManager.default.contentsOfDirectory(atPath:home.path))?.isEmpty == true,"a folder is emptied without its key")

        // The history.
        func made(_ words: String, ago: TimeInterval = 0, bytes: Int? = nil) -> Captured {
            var clip = Clip(kind:Board.isLink(words) ? .link : .text,text:words,app:"메모",created:now-ago,used:now-ago)
            clip.digest = Board.digest(clip.kind,[Data(words.utf8)])
            clip.bytes = bytes ?? words.utf8.count
            return Captured(clip:clip,payload:[[text.rawValue:Data(words.utf8)]])
        }
        let history = ClipHistory(vault:nil)
        let one = history.add(made("하나",ago:100)); history.add(made("둘",ago:50)); history.update(one.id) { $0.pinned = true }
        let again = history.add(made("하나"))
        check(history.clips.map(\.text) == ["하나","둘"] && again.id == one.id && again.pinned && again.created == one.created && !history.saved,"the same copy moves to the top and stays pinned")
        check(history.payload(again)?.first?[text.rawValue] == Data("하나".utf8),"without files the data stays in memory")
        history.touch(history.clips[1].id)
        check(history.clips.map(\.text) == ["둘","하나"],"what is pasted comes first")
        history.add(made("오래된 글",ago:86400*40)); history.add(made("지난달 고정",ago:86400*40)); history.update(history.clips[0].id) { $0.pinned = true }
        check(history.prune(days:30,now:now) == 1 && !history.clips.contains { $0.text == "오래된 글" } && history.clips.contains { $0.text == "지난달 고정" },"old copies go, pinned ones stay")
        check(history.prune(days:0,now:now) == 0,"or nothing goes by age")
        for index in 0..<6 { history.add(made("글 \(index)",ago:Double(10-index),bytes:1 << 20)) }
        check(history.prune(days:0,megabytes:5,now:now) == 3 && !history.clips.contains { $0.text == "둘" } && history.clips.filter { $0.text.hasPrefix("글") }.map(\.text) == ["글 5","글 4","글 3","글 2"],"the oldest go when there is too much")
        let pins = history.clips.filter(\.pinned).count
        check(history.prune(days:0,most:pins+1,now:now) > 0 && history.clips.count == pins+1 && history.clips.filter(\.pinned).count == pins,"or too many, and never a pinned one")
        history.drop([one.id])
        check(!history.clips.contains { $0.id == one.id } && history.payload(one) == nil,"a dropped clip leaves nothing behind")

        // The list.
        let model = Demo.clips(on:false), own = model.board
        defer { own.releaseGlobally() }
        var closed = 0, pressed = 0, said = [String](), wrote = [Int](), enabled = 0, settings = 0
        model.close = { closed += 1 }; model.press = { pressed += 1 }; model.toast = { said.append($0) }; model.wrote = { wrote.append($0) }
        model.enable = { enabled += 1; model.on = true }; model.openSettings = { settings += 1 }
        check(model.shown.count == 6 && model.shown.first?.text.hasPrefix("신제품 기획안") == true && model.chosen == model.shown.first,"the newest copy is first and chosen")
        check(!model.key(kVK_DownArrow,[]) && !model.key(kVK_ANSI_1,.command) && model.chosen == model.shown.first && wrote.isEmpty,"nothing is pasted while the history is off")
        check(model.key(kVK_Return,[]) && enabled == 1 && model.on && closed == 0,"↩ turns it on")
        check(model.key(kVK_DownArrow,[]) && model.chosen?.kind == .link && model.key(kVK_ANSI_N,.control) && model.key(kVK_ANSI_P,.control) && model.key(kVK_UpArrow,[]) && model.chosen == model.shown.first,"arrows and ⌃N ⌃P choose")
        check(model.key(kVK_DownArrow,.command) && model.chosen == model.shown.last && model.key(kVK_DownArrow,[]) && model.chosen == model.shown.last && model.key(kVK_UpArrow,.command) && model.chosen == model.shown.first,"⌘↑ ⌘↓ go to the ends")
        check(!model.key(kVK_DownArrow,[],composing:true) && !model.key(kVK_Return,[],composing:true),"keys belong to an open syllable")
        model.search("ㄱㅎㅇ"); check(model.shown.map(\.text.first) == ["신"],"initials find a copy")
        model.search("rlghlr"); check(model.shown.count == 1,"so do the keys of the other input source")
        model.search("safari"); check(model.shown.map(\.kind) == [.link],"and the app it came from")
        model.search("보고 pdf"); check(model.shown.map(\.kind) == [.file],"files by their name")
        model.search("없는 말"); check(model.shown.isEmpty && model.chosen == nil && model.key(kVK_Return,[]) && wrote.isEmpty,"nothing found, nothing pasted")
        check(model.key(kVK_Escape,[]) && model.text.isEmpty && model.shown.count == 6 && closed == 0 && model.key(kVK_Escape,[]) && closed == 1,"esc clears the search, then closes")
        model.access = true
        _ = model.key(kVK_DownArrow,[])
        check(model.key(kVK_Return,[]) && own.string(forType:text) == "https://github.com/bananapanya/dachsrun" && wrote == [own.changeCount] && closed == 2 && pressed == 1 && said.isEmpty,"↩ pastes the chosen copy")
        check(model.shown.first?.kind == .link && model.chosen?.kind == .link,"and it is the newest now")
        check(model.key(kVK_Return,[],repeated:true) && pressed == 1,"a held ↩ pastes once")
        model.access = false
        check(model.key(kVK_ANSI_3,.command) && own.string(forType:text)?.hasPrefix("let top") == true && pressed == 1 && said.last == "복사했습니다 · ⌘V로 붙여넣으세요" && closed == 3,"without the permission a copy is as far as it goes")
        check(model.key(kVK_ANSI_9,.command) && closed == 3,"a number past the end does nothing")
        model.search("세종대로")
        check(model.key(kVK_ANSI_C,.command) && own.string(forType:text) == "서울특별시 종로구 세종대로 1" && said.last == "복사했습니다" && pressed == 1 && closed == 4,"⌘C copies without pasting")
        check(!model.key(kVK_ANSI_C,.command,marked:true),"⌘C with letters marked copies those")
        model.search("pdf")
        check(model.key(kVK_Return,[]) && said.last == "파일이 옮겨졌거나 지워졌습니다" && closed == 4,"files that are gone are said to be gone")
        model.search("")
        let top = model.chosen!
        check(model.key(kVK_ANSI_P,.command) && model.chosen?.pinned == false && model.key(kVK_ANSI_P,.command) && model.chosen?.pinned == true && model.chosen?.id == top.id,"⌘P pins and lets go")
        check(model.key(kVK_Delete,.command,repeated:true) && model.shown.count == 6,"a held ⌘⌫ removes no more than one")
        check(model.key(kVK_Delete,.command) && model.shown.count == 5 && !model.shown.contains { $0.id == top.id } && model.chosen == model.shown.first,"⌘⌫ removes the chosen copy")
        _ = model.key(kVK_DownArrow,.command)
        check(model.key(kVK_Delete,.command) && model.shown.count == 4 && model.chosen == model.shown.last,"the last one too, and the one before is chosen")
        model.search("미리보기")
        check(model.chosen?.kind == .image && model.key(kVK_Return,.shift) && own.data(forType:.png) != nil,"without formatting an image is still an image")
        check(model.key(kVK_ANSI_Comma,.command) && settings == 1,"⌘, opens the settings")
        var fresh = made("방금 복사"); fresh.clip.used = Date()+1
        model.search(""); model.take(fresh)
        check(model.shown.first?.text == "방금 복사" && model.count == model.shown.count,"a new copy shows up at once")
        check(model.chosen?.kind == .image,"what was chosen stays chosen while copies come in")
        model.rest(); model.take(made("그저께 복사",ago:86400*2)); model.take(made("그저께 고정",ago:86400*2))
        check(model.chosen?.kind == .image && model.shown.first?.text == "그저께 고정","also while the list is closed")
        model.selected = model.shown.first?.id; _ = model.key(kVK_ANSI_P,.command)
        check(model.shown.first?.pinned == true && model.shown.contains { $0.text == "그저께 복사" },"thirty days keep the day before yesterday")
        model.days = 1
        check(!model.shown.contains { $0.text == "그저께 복사" } && model.shown.contains { $0.text == "그저께 고정" },"a shorter time lets the old ones go, but not a pinned one")
        // Opened, closed and opened again.
        func shows() -> Bool { let end = Date()+3; while model.picture == nil, Date() < end { RunLoop.main.run(until:Date()+0.01) }; return model.picture?.id == model.chosen?.id }
        model.search("미리보기"); let seen = model.chosen!.id; _ = model.key(kVK_ANSI_C,.command)
        model.show(); check(model.chosen?.id == seen && shows(),"the picture of the first row is there when the list opens")
        model.rest(); check(model.picture == nil,"it is let go of when the list closes")
        model.show(); check(model.chosen?.id == seen && shows(),"and is back when it opens again")
        model.search("없는 말"); model.rest()
        check(model.text.isEmpty && model.shown.count == model.count,"a closed list looks for nothing")
        model.show(); check(model.chosen?.id == seen && shows(),"and begins at the top again")
        var quick = made("열기 직전에 복사"); quick.clip.used = Date()
        model.rest(); model.show(); model.take(quick)
        check(model.chosen?.text == "열기 직전에 복사","what was copied just before the list opened is chosen, though it comes in after")
        var after = made("연 뒤에 복사"); after.clip.used = Date()+1; model.take(after)
        check(model.shown.first?.text == "연 뒤에 복사" && model.chosen?.text == "열기 직전에 복사","what is copied later moves nothing")
        model.show(); _ = model.key(kVK_DownArrow,[]); let hand = model.selected; quick = made("늦게 온 것"); quick.clip.used = Date()-1; model.take(quick)
        check(model.selected == hand,"nor does it when a row was chosen by hand")
        model.clear()
        check(model.shown.isEmpty && model.count == 0 && model.bytes == 0 && model.chosen == nil,"everything can be cleared")
        check(ClipView.about(Clip(kind:.text,text:"가나\n다",app:"메모",used:now-125,pinned:true),now:now) == "글 · 메모 · 2분 전 · 4자 · 2줄 · 고정"
              && ClipView.about(Clip(kind:.file,files:["/a","/b"],used:now-86400*2),now:now) == "파일 · 2일 전 · 파일 2개","where a copy came from, and when")
        check(Clip(kind:.text,text:"  여러\n\n 줄  글 ").brief == "여러 줄 글","one line for the list")

        // Settings and the search.
        let prefs = Preferences()
        check(!prefs.clips && prefs.clipKey == .clips && prefs.clipDays == 30 && Shortcut.clips.label == "⇧⌘V" && Shortcut.clips.refusal == nil,"copies are not kept until asked, and the key is ⇧⌘V")
        check(prefs.taken(besides:.reveal).contains { $0.0 == "클립보드 기록" && $0.1 == .clips } && Shortcut.clips.listRefusal(prefs.taken(besides:.reveal)) != nil,"its key is not free for the list")
        let old = try! JSONDecoder().decode(Preferences.self,from:Data(#"{"files":false}"#.utf8))
        check(!old.clips && old.clipKey == .clips && !old.files,"older settings read as before")
        let run = Demo.model()
        var acted = [Entry.Action]()
        run.act = { entry,_ in acted.append(entry.action) }
        check(first("클립보드",run) == "클립보드 기록" && first("ㅋㄹㅂㄷ",run) == "클립보드 기록" && first("clipboard",run) == "클립보드 기록" && run.key(kVK_Return,[]) && acted == [.clips],"the history opens from the search")
        check(!Paster.permission.isEmpty && Pane.allCases.contains(.clips),"the settings have a page for it")
    }
    private static func own() {
        check(Names.split(" 지라, 업무 ,,、회사,  ") == ["지라","업무","회사"] && Names.split(" , ").isEmpty,"names with commas between")
        let map = Spot(names:"맵, 네이버 맵",address:"https://map.naver.com/p/search/{검색어}?c=1#top"), page = Spot(names:"일감",address:"jira.example.com/board")
        check(map.problem == nil && page.problem == nil,"addresses that can be used")
        check(map.url("강남역 1/2 & a+b#?")?.absoluteString == "https://map.naver.com/p/search/%EA%B0%95%EB%82%A8%EC%97%AD%201%2F2%20%26%20a%2Bb%23%3F?c=1#top","what is looked up stays in its slot")
        check(map.home?.absoluteString == "https://map.naver.com/" && page.home?.absoluteString == "https://jira.example.com/board" && page.url("x") == nil,"the name alone opens the front page, or the address")
        check(Spot(names:"a",address:"http://localhost:3000/?q=%s").url("b c")?.absoluteString == "http://localhost:3000/?q=b%20c"
              && Spot(names:"a",address:"a.co/{query}/{query}").url("b")?.absoluteString == "https://a.co/b/b","the slots of others")
        for address in ["","   ","메모","file:///etc/passwd","javascript:alert({검색어})","https://{검색어}.com/","https://{검색어}/","https://a.co{검색어}/","https://{검색어}@a.co/","https://a.co:80{검색어}/"] {
            let spot = Spot(names:"a",address:address)
            check(spot.problem != nil && spot.home == nil && spot.entry == nil && spot.url("evil.com") == nil && spot.entry("a b") == nil,"\(address) is refused")
        }
        check(Spot(names:" , ",address:"a.co").problem != nil,"a place needs a name")
        for sample in Spot.samples { check(sample.problem == nil && sample.seeks && sample.url("닥스") != nil,"\(sample.names) can be used") }

        let model = Demo.model()
        model.prefs.asks = false
        model.prefs.spots = [map,page,Spot(names:"맵",address:"")]
        for typed in ["맵 강남역","네이버 맵  강남역","네이버맵 강남역","aoq 강남역"] {
            model.search(typed)
            check(model.shown.first?.id == "seek:" + map.id && model.shown.first?.title == "‘강남역’ 검색" && model.shown.first?.action == .open(map.url("강남역")!),"\(typed) looks for 강남역")
        }
        check(model.shown.filter { $0.kind == .web }.count == 2,"and the usual engine stays below")
        model.search("맵스 강남역")
        check(!model.shown.contains { $0.id.hasPrefix("seek:") },"only a whole name takes what follows")
        model.search("맵 강남역"); model.run()
        check(model.habits.isEmpty,"what is looked up is not kept")
        for typed in ["일감","ㅇㄱ","dlfrka"] { check(first(typed,model) == "일감","\(typed) finds the place") }
        check(model.acts(model.shown[0]).contains(.copy) && model.acts(model.shown[0]).contains(.nick) && model.shown[0].text == "https://jira.example.com/board" && model.name(.nick,model.shown[0]) == "바로가기 고치기","what can be done with it")
        model.prefs.secret = true; model.search("일감"); model.run()
        check(model.habits.isEmpty,"a place opened in a private window is not kept")
        model.prefs.secret = false; model.search("일감"); model.run()
        check(!model.habits.isEmpty,"an ordinary one is")
        model.forgetHabits()

        let chrome = "app:com.google.Chrome"
        model.search("메모"); model.run()
        model.prefs.nicks = [Nick(id:chrome,title:"Google Chrome",names:"메모, 업무용"),Nick(id:"app:gone",title:"없는 앱",names:"옛날")]
        check(first("메모",model) == "Google Chrome" && model.shown.contains { $0.title == "메모" },"a name of one's own comes before the same name and before habits")
        check(first("ㅇㅁㅇ",model) == "Google Chrome" && first("djqandyd",model) == "Google Chrome" && first("크롬",model) == "Google Chrome" && model.shown[0].detail == "앱 · 메모","initials, the other input source, and the old names")
        model.search("옛날"); check(!model.shown.contains { $0.title == "없는 앱" },"what is not installed is not shown")
        model.use(Demo.catalog()); check(first("업무용",model) == "Google Chrome","names stay when the apps are read again")
        model.prefs.nicks = []
        model.search("업무용"); check(!model.shown.contains { $0.id == chrome },"and go when they are removed")

        var opened = 0
        model.openSettings = { opened += 1 }
        model.search("크롬"); model.nickname(model.chosen!); model.nickname(model.installed.first { $0.id == chrome }!)
        check(model.prefs.nicks == [Nick(id:chrome,title:"Google Chrome")] && model.naming == chrome && model.pane == .own && opened == 2,"one line for each, however often")
        model.search("a.example.com"); let count = model.prefs.spots.count
        check(model.name(.nick,model.shown[0]) == "바로가기에 추가","an address can be kept")
        model.nickname(model.shown[0])
        check(model.prefs.spots.count == count+1 && model.prefs.spots.last?.address == "https://a.example.com" && model.naming == model.prefs.spots.last?.id,"it becomes a place without a name yet")
        model.addSpot(Spot.samples[0]); model.addSpot(Spot.samples[0])
        check(Set(model.prefs.spots.map(\.id)).count == model.prefs.spots.count,"the same sample twice is two places")
        let data = try! JSONEncoder().encode(model.prefs), back = try! JSONDecoder().decode(Preferences.self,from:data)
        check(back == model.prefs && back.spots.count == count+3,"names are saved")
        check(try! JSONDecoder().decode(Preferences.self,from:Data(#"{"rows":7}"#.utf8)).spots.isEmpty,"settings from before have none")
    }
    private static func tabs() {
        struct Part { var tab = false; var title = ""; var current = false; var parts = [Int](); var silent = false }
        // 0 window, 1 toolbar, 2 strip, 3 and 4 tabs, 5 a group with tab 6, 7 the page with tabs of its own.
        var parts = [Part(parts:[1,7]),Part(parts:[2]),Part(parts:[3,4,5]),Part(tab:true,title:"깃허브 - 메모리 사용량 - 120MB",current:true),Part(tab:true,title:"닥스훈트 산책"),Part(parts:[6]),Part(tab:true,title:"회의록"),Part()]
        func read() -> (tabs:[(node:Int,title:String,current:Bool)],complete:Bool) {
            TabStrip.tabs(in:0,read:{ parts[$0].silent ? nil : .init(isTab:parts[$0].tab,title:parts[$0].title,current:parts[$0].current,children:parts[$0].parts) })
        }
        check(read().tabs.map(\.title) == ["깃허브","닥스훈트 산책","회의록"] && read().tabs.map(\.current) == [true,false,false] && read().complete,"tabs in a strip and in a group, without the notes")
        parts[4].silent = true
        check(read().tabs.count == 2 && !read().complete,"one that does not answer is known to be missing")
        check(!TabStrip.tabs(in:0,expired:{ true },read:{ _ in TabStrip.Element<Int>() }).complete,"time runs out")

        let model = Demo.model(), chrome = "/Applications/Google Chrome.app"
        let some = [Tab(title:"닥스훈트 산책 기록",browser:"Google Chrome",path:chrome,current:true),Tab(title:"메모 정리하는 법",browser:"Google Chrome",path:chrome),Tab(title:"주간 메모",browser:"Safari",path:"/Applications/Safari.app")]
        var asked = 0, answer: (([Tab],Bool) -> Void)?
        model.readTabs = { asked += 1; answer = $0 }
        model.show(); model.search("ㅁ")
        check(asked == 0,"one letter reads no tabs")
        model.search("메모"); model.search("메모 "); model.search("메모")
        check(asked == 1,"they are read once")
        let apps = model.shown.filter { $0.kind == .app }.map(\.id)
        answer?(some,true)
        check(model.shown.filter { $0.kind == .tab }.map(\.title) == ["메모 정리하는 법","주간 메모"] && model.shown.first?.title == "메모" && apps.first == model.shown.first?.id,"tabs come after the app, the best first")
        check(model.shown.count <= RunModel.most && model.shown.suffix(2).allSatisfy { [.web,.ask].contains($0.kind) },"and leave room for the web")
        model.search("ekrtmgnsxm")
        check(model.shown.first?.kind == .tab && model.shown.first?.detail == "Google Chrome · 보는 중" && model.acts(model.shown[0]) == [.open] && model.name(.open,model.shown[0]) == "탭으로 이동","found with the other input source, with the tab on show marked")
        check(model.shown.filter { $0.kind == .web }.count == 1,"a tab counts as something found")
        var gone: Entry?
        model.act = { entry,_ in gone = entry }
        model.run()
        check(gone?.action == .tab(some[0]) && model.habits.isEmpty,"a tab is opened and not kept")
        check(!some[0].show(),"a tab without a window cannot be shown")
        model.search("12*34"); check(!model.shown.contains { $0.kind == .tab },"no tabs for a sum")
        model.show(); model.search("닥스훈트")
        check(asked == 2 && !model.shown.contains { $0.kind == .tab },"forgotten when the search opens again")
        let late = answer
        model.show(); late?(some,true); model.search("닥스훈트")
        check(!model.shown.contains { $0.kind == .tab },"an answer from before is dropped")
        answer?([some[0]],false); check(model.shown.contains { $0.kind == .tab },"a part is shown")
        model.search("닥스훈트 산"); check(asked == 4,"and the rest is asked for again")
        let extra = Tab(title:"닥스훈트 산책 준비물",browser:"Safari",path:"")
        model.selected = model.shown.firstIndex { $0.kind == .tab }!; model.toggleMenu()
        answer?([extra,some[0]],true)
        check(model.chosen?.action == .tab(some[0]) && model.menu != nil && model.shown.filter { $0.kind == .tab }.count == 2,"a chosen tab stays chosen when others come before it")
        model.forget(); check(!model.shown.contains { $0.kind == .tab },"no name of a tab is left once the search is closed")
        model.prefs.tabs = false
        model.show(); model.search("닥스훈트"); check(asked == 4 && !model.shown.contains { $0.kind == .tab },"none while that is off")
        let many = (0..<40).map { Tab(title:"메모 \($0)",browser:"Safari",path:"") }
        model.prefs.tabs = true; model.show(); model.search("메모"); answer?(many,true)
        check(model.shown.count == RunModel.most && Set(model.shown.map(\.id)).count == RunModel.most && model.shown.first?.title == "메모","many tabs leave the app on top")

        model.prefs.learns = false
        model.readOpen = { ["com.apple.Notes","com.google.Chrome","com.example.unknown"].map { OpenApp(bundle:$0) } }
        model.show()
        check(model.shown.map(\.title) == ["메모","Google Chrome"] && model.shown.allSatisfy(model.isOpen),"open apps before anything is typed")
        model.search("계산기"); check(!model.isOpen(model.shown[0]),"an app that is not open")
        model.prefs.learns = true
        model.search("크롬"); model.act = { _,_ in }; model.run(); model.show()
        check(model.shown.map(\.title) == ["Google Chrome","메모"],"what is opened often first, and nothing twice")
    }
    private static func windows() {
        // What the window server says of each.
        let there = Desks.Flags(attributes:3,tags:0x300000100482001), docked = Desks.Flags(attributes:1,tags:0x1300000100480001), closed = Desks.Flags(attributes:1,tags:0x300000100480001), gone = Desks.Flags(attributes:1,tags:0x300008100480001)
        func state(_ flags: Desks.Flags?, seen: Bool = false, away: Bool = false, hidden: Bool = false, named: Bool = true) -> Win.State? { Desks.state(flags,seen:seen,away:away,hidden:hidden,named:named) }
        check(state(there,seen:true) == .shown && state(there,away:true) == .shown && state(docked) == .docked && state(docked,away:true) == .docked,"windows in sight, on another desktop and in the Dock")
        check(state(closed) == nil && state(closed,away:true) == nil && state(closed,hidden:true) == nil && state(gone,hidden:true) == .hidden,"a closed window is none, and stays none when its app is hidden as a whole")
        check(state(nil,seen:true) == .shown && state(nil,away:true) == .shown && state(nil) == nil && state(nil,hidden:true) == .hidden,"without what macOS does not promise, only what is in sight counts here")

        let model = Demo.model(), code = "app:com.microsoft.VSCode", chrome = "app:com.google.Chrome"
        var acted = [(String,Act)](), shut = 0, answer: (([Win]) -> Void)?
        model.act = { acted.append(($0.id,$1)) }; model.close = { shut += 1 }
        model.readOpen = { ["com.google.Chrome","com.microsoft.VSCode","com.apple.Notes"].map { OpenApp(bundle:$0) } }
        model.readWindows = { answer = $0; $0(Demo.windows()) }
        model.show()
        check(model.shown.map(\.id) == [chrome,code,"window:11","window:12","window:13","app:com.apple.Notes"],"an app with three windows shows all three under it, one with a single window does not")
        check(model.shown[2...4].map(\.title) == ["Model.swift — dachsrun","기획서.md — dachshouse","창 3"] && model.shown[2...4].map(\.detail) == ["","데스크탑 2","최소화됨"] && model.shown[2].under == code,"by name, with where they are")
        check(model.folds(model.shown[1]) && !model.folds(model.shown[0]) && model.windows(model.shown[1]).count == 3 && model.windows(model.shown[2]).isEmpty,"only several windows can be folded")
        // By hand.
        check(!model.key(kVK_RightArrow,[]) && !model.key(kVK_LeftArrow,[]),"nothing to unfold in an app with one window")
        model.selected = 3
        check(model.key(kVK_LeftArrow,[]) && model.shown.map(\.id) == [chrome,code,"app:com.apple.Notes"] && model.selected == 1,"← folds from a window as well, and the app is chosen")
        check(!model.key(kVK_LeftArrow,[]) && model.key(kVK_RightArrow,[]) && model.shown.count == 6 && model.selected == 1 && shut == 0 && acted.isEmpty,"→ unfolds, and nothing is opened")
        check(model.key(kVK_ANSI_K,.command) && model.menu == [.open,.fold,.reveal,.copy,.path,.nick,.hot] && model.name(.fold,model.shown[1]) == "창 접기","so do the acts")
        model.picked = 1
        check(model.key(kVK_Return,[]) && model.menu == nil && model.shown.count == 3 && model.name(.fold,model.shown[1]) == "창 펼치기" && shut == 0,"without closing the list")
        // Names that come later keep the list as it was left.
        model.selected = 1; _ = model.key(kVK_RightArrow,[]); model.selected = 4
        var later = Demo.windows(); later[3].title = "zsh"; answer?(later)
        check(model.shown[4].title == "zsh" && model.selected == 4,"a name that comes in late leaves the choice where it is")
        model.run()
        check(acted.last! == ("window:13",.open) && shut == 1 && model.habits.isEmpty,"↩ goes to the window, and nothing of it is kept")
        check(model.acts(model.shown[2]) == [.open,.left,.right,.full,.shut] && model.acts(model.shown[3]) == [.open] && model.name(.open,model.shown[2]) == "창으로 이동","what can be done with a window here, and with one on another desktop")
        // One closed after another, with the choice staying in place.
        var some = Demo.windows(), apps = ["com.google.Chrome","com.microsoft.VSCode","com.apple.Notes"]
        model.readWindows = { answer = $0; $0(some) }; model.readOpen = { apps.map { OpenApp(bundle:$0) } }
        model.show(); shut = 0; model.selected = 2
        model.run(as:.shut)
        check(acted.last! == ("window:11",.shut) && shut == 0,"closing a window leaves the list open")
        some.removeFirst(); model.reread()
        check(model.shown.map(\.id) == [chrome,code,"window:12","window:13","app:com.apple.Notes"] && model.selected == 2,"and the next one is chosen")
        model.selected = 4; apps.removeLast(); model.reread()
        check(model.selected == 3 && model.chosen?.id == "window:13","or the one before, at the end")
        model.running = { _ in true }; model.search("크롬"); model.run(as:.quit)
        check(acted.last! == (chrome,.quit) && shut == 1,"after a search it closes as before")
        model.running = { _ in false }; some = Demo.windows(); apps.append("com.apple.Notes")
        let late = answer
        model.show(); model.forget(); late?(later)
        check(model.windows.isEmpty && !model.shown.contains { $0.kind == .window },"an answer from before is dropped, and no name of a window is left")

        // While something is typed.
        model.show(); model.search("vsc")
        check(Array(model.shown.prefix(4)).map(\.id) == [code,"window:11","window:12","window:13"] && model.shown.last?.kind == .ask,"the app that was named opens by itself")
        check(!model.key(kVK_LeftArrow,[]) && model.shown.count > 4,"← stays with the text until the list was used")
        model.selected = 1
        check(model.key(kVK_LeftArrow,[]) && model.shown.map(\.id).filter { $0.hasPrefix("window:") }.isEmpty && !model.key(kVK_RightArrow,[],ended:false) && model.key(kVK_RightArrow,[]) && model.key(kVK_LeftArrow,[]),"→ only behind the last letter, and ← once it was unfolded by hand")
        model.search("vs code"); check(!model.shown.contains { $0.kind == .window },"and it stays folded while the list is open")
        model.show(); model.search("기획서")
        check(model.shown.first?.id == "window:12" && model.shown.first?.detail == "Visual Studio Code · 데스크탑 2" && model.shown.first?.under == nil,"a window is found by its own name")
        model.search("rlghlrtj"); check(model.shown.first?.id == "window:12","with the other input source too")
        model.search("ㄱ"); check(!model.shown.contains { $0.id == "window:12" },"but not by one letter")
        for typed in ["code","크롬","메모","dachs","기획"] {
            model.search(typed); let ids = model.shown.map(\.id)
            check(Set(ids).count == ids.count,"\(typed) lists nothing twice")
        }
        model.search("닥스훈트"); check(model.shown.contains { $0.id == "window:21" },"a browser's window by the tab on show")
        model.readTabs = { $0([Tab(title:"닥스훈트 산책 코스",browser:"Google Chrome",path:"",pid:2,current:true)],true) }
        model.show(); model.search("닥스훈트"); check(!model.shown.contains { $0.kind == .window } && model.shown.contains { $0.kind == .tab },"not twice when its tabs are known")
        check(Set(model.shown.map(\.id)).count == model.shown.count,"every row once")
        model.prefs.unfolds = false
        model.show()
        check(!model.shown.contains { $0.kind == .window } && model.folds(model.shown[1]),"folded at first when that is chosen")
        model.selected = 1; check(model.key(kVK_RightArrow,[]) && model.shown.count == 6,"and unfolded by hand")
        check(try! JSONDecoder().decode(Preferences.self,from:JSONEncoder().encode(model.prefs)) == model.prefs && Preferences().unfolds,"the choice is kept")
        // The app in use is last in line, but its other windows are often what is looked for.
        model.prefs.unfolds = true
        model.readOpen = { ["com.google.Chrome","com.apple.Notes","com.apple.iCal","com.apple.Music","com.apple.Photos","com.apple.calculator","com.apple.Safari","com.bananapanya.dachsdeck","com.microsoft.VSCode"]
            .enumerated().map { OpenApp(bundle:$1,front:$0 == 8) } }
        model.show()
        check(Array(model.shown.prefix(6)).map(\.id) == [chrome,code,"window:11","window:12","window:13","app:com.apple.Notes"] && model.shown.count == 12,"the app in use with several windows is near the top, and no open app is cut off")
        model.readWindows = { $0(Array(Demo.windows().prefix(2))) }; model.show()
        check(model.shown.last?.id == code && model.shown.count == 9,"with one window it stays last")
        // More than there is room for.
        model.prefs.unfolds = true
        model.readWindows = { $0((0..<30).map { Win(id:CGWindowID(100+$0),pid:9,app:"메모",title:"메모 \($0)",bounds:.zero,desk:1,path:"",bundle:"com.apple.Notes") }) }
        model.show(); let panel = RunPanel(model,interactive:false); panel.fit(model.shown.count)
        check(model.shown.count == 39 && panel.frame.height == RootView.height(model.prefs.rows,false),"a long list keeps the height that was chosen, and scrolls")
        check(model.key(kVK_UpArrow,[]) && model.selected == 38,"every row can be reached")

        // Open apps from elsewhere.
        let built = OpenApp(bundle:"com.example.built",name:"방금 만든 앱",url:URL(fileURLWithPath:"/Users/dachs/build/Built.app"))
        model.readWindows = { _ in }
        model.readOpen = { [built,OpenApp(bundle:"com.example.tool",name:"tool",url:URL(fileURLWithPath:"/usr/local/bin/tool")),OpenApp(bundle:"com.apple.Notes",name:"메모")] }
        model.show()
        check(model.shown.map(\.title) == ["방금 만든 앱","메모"] && first("ㅂㄱㅁㄷ",model) == "방금 만든 앱" && first("built",model) == "방금 만든 앱" && model.isOpen(model.shown[0]),"an open app is found wherever it lies")
        model.use(Demo.catalog()); check(first("방금",model) == "방금 만든 앱","also after the apps are read again")
        model.readOpen = { [] }; model.show(); model.search("방금"); check(!model.shown.contains { $0.title == "방금 만든 앱" },"and gone once it is closed")

        // Places for the window in use.
        let one = CGRect(x:0,y:30,width:1001,height:800), two = CGRect(x:1001,y:0,width:1920,height:1080), window = CGRect(x:300,y:200,width:400,height:300)
        check(Snap.left.frame(window,[one]) == CGRect(x:0,y:30,width:500,height:800) && Snap.right.frame(window,[one]) == CGRect(x:500,y:30,width:501,height:800)
              && Snap.top.frame(window,[one]) == CGRect(x:0,y:30,width:1001,height:400) && Snap.bottom.frame(window,[one]) == CGRect(x:0,y:430,width:1001,height:400) && Snap.full.frame(window,[one]) == one,"halves meet without a gap")
        check(Snap.middle.frame(CGRect(x:0,y:0,width:401,height:2000),[one]) == CGRect(x:300,y:30,width:401,height:800),"the middle, made smaller only when it has to be")
        check(Snap.next.frame(window,[one]) == nil && Snap.next.frame(window,[one,two]).map(two.contains) == true && Snap.next.frame(CGRect(x:1200,y:100,width:400,height:300),[one,two]).map(one.contains) == true,"the next display, and back")
        check(Snap.full.frame(CGRect(x:900,y:100,width:900,height:300),[one,two]) == two && Snap.full.frame(CGRect(x:-5000,y:0,width:10,height:10),[one,two]) == one && Snap.full.frame(window,[]) == nil,"on the display it is on for the most part")
        func cut(_ snap: Snap) -> CGRect { snap.frame(window,[one]) ?? .zero }
        check(cut(.topLeft) == CGRect(x:0,y:30,width:500,height:400) && cut(.topRight) == CGRect(x:500,y:30,width:501,height:400) && cut(.bottomLeft) == CGRect(x:0,y:430,width:500,height:400) && cut(.bottomRight) == CGRect(x:500,y:430,width:501,height:400),"quarters meet as well")
        check(cut(.firstThird) == CGRect(x:0,y:30,width:333,height:800) && cut(.middleThird) == CGRect(x:333,y:30,width:334,height:800) && cut(.lastThird) == CGRect(x:667,y:30,width:334,height:800)
              && cut(.firstTwo) == cut(.firstThird).union(cut(.middleThird)) && cut(.lastTwo) == cut(.middleThird).union(cut(.lastThird)),"and thirds: \(cut(.firstThird)) \(cut(.middleThird)) \(cut(.lastThird))")
        // Back to where a window was first.
        var origins = Origins()
        let was = CGRect(x:120,y:90,width:640,height:480)
        origins.note(5,from:was,to:cut(.left)); origins.note(5,from:cut(.left).offsetBy(dx:1,dy:0),to:cut(.full))
        check(origins.first(5) == was && origins.first(6) == nil,"from one place to the next the first one is kept")
        origins.note(5,from:CGRect(x:300,y:300,width:640,height:480),to:cut(.right))
        check(origins.first(5) == CGRect(x:300,y:300,width:640,height:480),"a window moved by hand since then begins anew")
        origins.forget(5); check(origins.first(5) == nil,"and once it is back there is nothing to go back to")
        for id in 0..<CGWindowID(Origins.most+5) { origins.note(id,from:was,to:one) }
        check(origins.first(4) == nil && origins.first(5) == was && origins.first(CGWindowID(Origins.most+4)) == was,"not without end")
        check(Origins.seen(was,[one]) == was && one.contains(Origins.seen(CGRect(x:5000,y:90,width:640,height:480),[one])),"on a display that is still there")
        let fresh = Demo.model()
        for (typed,wanted) in [("왼쪽 절반",Snap.left),("오른쪽 절반",.right),("최대화",.full),("maximize",.full),("가운데로",.middle),("다음 모니터",.next),("left half",.left),("왼쪽",.left),("오른쪽",.right),("왼쪽 위",.topLeft),("오른쪽 위",.topRight),("왼쪽 아래",.bottomLeft),("오른쪽 아래",.bottomRight),("좌상단",.topLeft),("오른쪽 1/3",.lastThird),("왼쪽 2/3",.firstTwo),("dhlsWhr 1/3",.firstThird),("우하단",.bottomRight),("왼쪽 1/3",.firstThird),("가운데 1/3",.middleThird),("오른쪽 3분의 2",.lastTwo),
                               ("left third",.firstThird),("top right quarter",.topRight),("원래 자리로",.back),("창 되돌리기",.back),("원래 크기로",.back),("put back",.back)] {
            fresh.search(typed); check(fresh.shown.first?.action == .snap(wanted),"\(typed) finds \(wanted), not \(fresh.shown.first?.title ?? "nothing")")
        }
        check(first("창",fresh) == "열린 창 보기" && first("모니터",fresh) == "디스플레이","what was found before is still found")
        for snap in Snap.allCases { check(NSImage(systemSymbolName:snap.symbol,accessibilityDescription:nil) != nil,"symbol \(snap.symbol)") }
        for act in Act.allCases { check(NSImage(systemSymbolName:act.symbol,accessibilityDescription:nil) != nil,"symbol \(act.symbol)") }
        check(NSImage(systemSymbolName:"macwindow",accessibilityDescription:nil) != nil,"symbol of a window")

        // All of them together.
        let all = Demo.overview(CGSize(width:640,height:600),.list), put = Win(id:40,pid:1,app:"메모",title:"접어 둔 메모",bounds:CGRect(x:0,y:0,width:500,height:400),desk:1,path:"",state:.docked)
        var moved = 0
        all.move = { _,_ in moved += 1; return true }
        all.update(all.desks,all.windows + [put],in:CGSize(width:640,height:600))
        check(!all.takes(all.desks[2],put) && all.takes(all.desks[2],all.windows[0]),"a window in the Dock is not dragged")
        all.send(put,to:all.desks[2]); check(moved == 0 && all.note.contains("최소화"),"and the reason is said")
    }
    private static func dates() {
        let zone = TimeZone(identifier:"Asia/Seoul")!, format = ISO8601DateFormatter(), now = format.date(from:"2026-12-25T23:30:00+09:00")!
        func shows(_ text: String) -> [String] { Dates.entry(text,now:now,zone:zone).map { entry in if case .copy(let copy) = entry.action { return [entry.title,entry.detail,copy] } else { return [] } } ?? [] }
        for (text,wanted) in [("100일 뒤",["2027년 4월 4일 일요일","100일 남음","2027-04-04"]),("3주 전",["2026년 12월 4일 금요일","21일 지남","2026-12-04"]),("2개월 후",["2027년 2월 25일 목요일","62일 남음","2027-02-25"]),
                              ("오늘",["2026년 12월 25일 금요일","오늘","2026-12-25"]),("내일",["2026년 12월 26일 토요일","1일 남음","2026-12-26"]),("오늘 + 10일",["2027년 1월 4일 월요일","10일 남음","2027-01-04"]),
                              ("2026-12-25",["2026년 12월 25일 금요일","오늘","2026-12-25"]),("2027.3.1",["2027년 3월 1일 월요일","66일 남음","2027-03-01"]),("2027/3/1",["2027년 3월 1일 월요일","66일 남음","2027-03-01"]),
                              ("3월 1일",["2027년 3월 1일 월요일","66일 남음","2027-03-01"]),("12월 25일",["2026년 12월 25일 금요일","오늘","2026-12-25"]),("12월 24일",["2027년 12월 24일 금요일","364일 남음","2027-12-24"]),
                              ("3월 1일까지",["66일 남음","2027년 3월 1일 월요일","66"]),("2026-12-20까지",["5일 지남","2026년 12월 20일 일요일","-5"]),("2027-01-31 + 1개월",["2027년 2월 28일 일요일","65일 남음","2027-02-28"]),
                              ("2027-03-01 - 1주",["2027년 2월 22일 월요일","59일 남음","2027-02-22"]),("3월 1일 100일 뒤",["2027년 6월 9일 수요일","166일 남음","2027-06-09"]),
                              ("오늘부터 100일째",["2027년 4월 3일 토요일","99일 남음","2027-04-03"]),("2026-12-25 ~ 2027-03-01",["66일","9주 3일 · 첫날 포함 67일","66"]),
                              ("12월 30일부터 1월 2일까지",["3일","첫날 포함 4일","3"]),
                              ("3월 1일부터 오늘까지",["299일","42주 5일 · 첫날 포함 300일","299"]),("12월 1일 ~ 오늘",["24일","3주 3일 · 첫날 포함 25일","24"]),("3월 1일 ~ 2026-12-25",["299일","42주 5일 · 첫날 포함 300일","299"]),
                              ("2월 29일 ~ 오늘",["1,030일","147주 1일 · 첫날 포함 1,031일","1030"]),("2028-03-01 ~ 2월 29일",["1,460일","208주 4일 · 첫날 포함 1,461일","1460"]),("2027-03-01 ~ 2026-12-25",["-66일","9주 3일 · 첫날 포함 67일","-66"]),
                              ("오늘부터 100일 뒤",["2027년 4월 4일 일요일","100일 남음","2027-04-04"]),("3월 1일부터 2주 후",["2027년 3월 15일 월요일","80일 남음","2027-03-15"]),("오늘부터 3일 전",["2026년 12월 22일 화요일","3일 지남","2026-12-22"]),("2028년 2월 29일",["2028년 2월 29일 화요일","431일 남음","2028-02-29"])] {
            check(shows(text) == wanted,"\(text) is \(wanted), not \(shows(text))")
        }
        check(shows("2월 29일").first == "2028년 2월 29일 화요일","29 February waits for a leap year")
        for text in ["","일","뒤","3일","100일","오늘부터 100일","2027-02-30","2월 30일","13월 1일","2027-3/1","0000-01-01","99999999일 뒤","999999년 뒤","3000년 전","1234","기획안","3분 뒤","2 - 1","오늘 회의","오늘부터 회의","오늘부터 뒤","내일까지 보고서","~","오늘~","1.2.3"] {
            check(shows(text).isEmpty,"\(text) is no date, not \(shows(text))")
        }
        let model = Demo.model()
        model.search("100일 뒤")
        check(model.shown.first?.kind == .sum && model.shown.first?.verb == "결과 복사" && model.shown.last?.kind == .ask,"a date is copied like a sum")
        model.search("2027/3/1"); check(model.shown.first?.title == "2027년 3월 1일 월요일" && model.shown.filter { $0.kind == .sum }.count == 1,"and is no division")
        model.search("12/4"); check(model.shown.first?.title == "3","which this one stays")
    }

    // MARK: - Other apps' windows, for real

    /// Three small windows in a process of its own, for the check below. Nobody else's window is touched.
    static func stand() {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let windows = (1...3).map { number -> NSWindow in
            let window = NSWindow(contentRect:CGRect(x:120+number*40,y:120+number*40,width:320,height:200),styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
            window.title = "DachsRun 검사 \(number)"
            window.isReleasedWhenClosed = false
            window.orderFront(nil)
            return window
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+0.3) { windows[0].miniaturize(nil) }
        // Never left behind.
        DispatchQueue.main.asyncAfter(deadline:.now()+25) { exit(0) }
        app.run()
    }
    /// Takes the windows above out of the Dock, forward, to one side and away. It takes the keyboard for a few seconds, so it runs only when asked for by name.
    private static func reach() {
        guard Reach.control else { print("reach: no permission to reach other apps' windows"); exit(2) }
        let before = NSWorkspace.shared.frontmostApplication, stand = Process()
        stand.executableURL = Bundle.main.executableURL
        stand.arguments = ["--stand"]
        try! stand.run()
        defer { stand.terminate(); before?.activate() }
        func own() -> [Win] { Desks.windows(Desks.read()).filter { $0.pid == stand.processIdentifier } }
        func until(_ limit: Double = 4, _ done: () -> Bool) -> Bool {
            let end = Date()+limit
            while Date() < end { if done() { return true }; RunLoop.main.run(until:Date()+0.05) }
            return done()
        }
        func fail(_ label: String) { stand.terminate(); before?.activate(); check(false,label) }
        func must(_ value: Bool, _ label: String) { if value { count += 1 } else { fail(label + " · " + own().map { "\($0.title) \($0.state)" }.joined(separator:", ")) } }
        must(until { own().count == 3 && own().contains { $0.state == .docked } },"two windows and one in the Dock")
        guard let docked = own().first(where:{ $0.state == .docked }), let behind = own().filter({ $0.state == .shown }).last else { fail("windows to try"); return }
        func front(_ window: Win) -> Bool {
            var title: CFTypeRef?
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == window.pid, Desks.windows(Desks.read()).first?.id == window.id, let node = Reach.current() else { return false }
            return AXUIElementCopyAttributeValue(node,kAXTitleAttribute as CFString,&title) == .success && title as? String == window.title
        }
        must(Reach.focus(behind) && until { front(behind) },"the window behind comes forward and takes the keys")
        if let other = own().first(where:{ $0.state == .shown && $0.id != behind.id }) {
            // The way to a window on another desktop, tried on this one.
            before?.activate(); RunLoop.main.run(until:Date()+0.4)
            Reach.bring(other)
            must(until(2) { front(other) },"the window server and then the app bring one before all others from behind another app")
            Reach.bring(behind)
            must(until(2) { front(behind) },"and one from behind another window of the same app")
        }
        must(Reach.focus(docked) && until { front(docked) && own().first?.state == .shown },"the one in the Dock comes out")
        for snap in [Snap.left,.right,.topRight,.lastThird,.full,.middle] {
            RunLoop.main.run(until:Date()+0.3)
            let problem = Reach.lay(Reach.current(),snap)
            must(problem == nil,"\(snap): \(problem ?? "")")
        }
        // The first place it had before all of these, which is where it was opened.
        RunLoop.main.run(until:Date()+0.3)
        let problem = Reach.lay(Reach.current(),.back)
        must(problem == nil && until { own().first { $0.id == docked.id }.map { abs($0.bounds.minX-docked.bounds.minX) < 3 && abs($0.bounds.minY-docked.bounds.minY) < 3 && abs($0.bounds.width-docked.bounds.width) < 3 } == true },"back where it was: \(problem ?? "") \(docked.bounds) \(own().first { $0.id == docked.id }?.bounds ?? .zero)")
        must(Reach.lay(Reach.current(),.back) != nil,"only once")
        must(Reach.titles([docked.pid]).count == 3,"names from the app itself")
        must(Reach.close(docked) && until { own().count == 2 && !own().contains { $0.id == docked.id } },"a closed window is gone from the list, though the app keeps it")
        NSRunningApplication(processIdentifier:docked.pid)?.hide()
        must(until { own().allSatisfy { $0.state == .hidden } && own().count == 2 },"windows of a hidden app are known")
        must(Reach.focus(behind) && until { front(behind) },"and come back")
    }
    /// On a panel off the screen, with clicks made up for this window alone.
    private static func rightClicks() {
        let model = Demo.model(), panel = RunPanel(model,interactive:false)
        var opened = 0
        model.act = { _,_ in opened += 1 }
        model.search("ㅅ")
        guard model.shown.count > 3 else { return check(false,"four rows to click on, not \(model.shown.count)") }
        func settle() { panel.fit(model.menu?.count ?? model.shown.count,menu:model.menu != nil); RunLoop.main.run(until:Date()+0.15) }
        func click(_ row: Int, _ kinds: [NSEvent.EventType] = [.rightMouseDown,.rightMouseUp], _ flags: NSEvent.ModifierFlags = []) {
            settle()
            let point = CGPoint(x:200,y:panel.frame.height-RootView.height(0,false)+Theme.sized(34)-8-Row.height*(CGFloat(row)+0.5))
            for kind in kinds {
                // Made up, every click is one of the left button. This one says which it is, as SwiftUI goes by that.
                let made = NSEvent.mouseEvent(with:kind,location:point,modifierFlags:flags,timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:panel.windowNumber,context:nil,eventNumber:0,clickCount:1,pressure:1)?.cgEvent
                let right = kind == .rightMouseDown || kind == .rightMouseUp
                made?.setIntegerValueField(.mouseEventButtonNumber,value:right ? 1 : 0)
                guard let event = made.flatMap(NSEvent.init(cgEvent:)) else { return check(false,"a click can be made") }
                check(event.buttonNumber == (right ? 1 : 0) && event.windowNumber == panel.windowNumber && abs(event.locationInWindow.y-point.y) < 1 && abs(event.locationInWindow.x-point.x) < 1,"it is the click that was meant, \(event)")
                panel.sendEvent(event)
            }
            settle()
        }
        panel.setFrameOrigin(CGPoint(x:-30000,y:-30000)); panel.orderBack(nil)
        let row = 3, entry = model.shown[row]
        click(row)
        check(model.selected == row && model.menu == model.acts(entry) && model.picked == 0 && opened == 0,"a right click shows the acts of the row under it, \(model.selected) for \(row)")
        click(1)
        check(model.selected == row && model.menu != nil && opened == 0,"and does nothing on the acts themselves")
        check(model.key(kVK_Escape,[]) && model.menu == nil && model.selected == row,"esc goes back to that row")
        click(1,[.leftMouseDown,.leftMouseUp],.control)
        check(model.selected == 1 && model.menu == model.acts(model.shown[1]) && opened == 0,"a click with ⌃ is a right click")
        model.toggleMenu()
        click(-1)
        check(model.menu == nil && model.selected == 1,"above the rows there is nothing to show")
        // Scrolled down, the row that is seen counts, not the one that was there before.
        model.prefs.rows = 2; model.selected = model.shown.count-1
        click(1)
        check(model.selected == model.shown.count-1 && model.menu != nil,"in a list that scrolled it is the row that is seen, \(model.selected) of \(model.shown.count)")
        model.toggleMenu(); model.showMenu(99)
        check(model.menu == nil,"and no row, no acts")
        panel.orderOut(nil)
    }
    private static func acts() {
        let model = Demo.model()
        var acted = [(String,Act)](), closed = 0
        model.act = { acted.append(($0.title,$1)) }
        model.close = { closed += 1 }
        model.search("메모")
        check(model.key(kVK_ANSI_K,.command) && model.menu == [.open,.reveal,.copy,.path,.nick,.hot],"⌘K shows what can be done with an app")
        check(model.key(kVK_DownArrow,[]) && model.picked == 1 && model.selected == 0 && model.key(kVK_UpArrow,[]) && model.key(kVK_UpArrow,[]) && model.picked == 5,"arrows choose among the acts")
        check(model.key(kVK_ANSI_1,.command) == false || acted.isEmpty,"numbers open nothing behind the acts")
        check(model.key(kVK_Escape,[]) && model.menu == nil && model.text == "메모" && closed == 0,"esc goes back to the list first")
        model.running = { _ in true }
        check(model.key(kVK_ANSI_K,.command) && model.menu?.last == .quit && model.key(kVK_ANSI_K,.command) && model.menu == nil,"an open app can be quit, and ⌘K closes again")
        model.toggleMenu(); _ = model.key(kVK_DownArrow,[])
        check(model.key(kVK_Return,[]) && acted.last! == ("메모",.reveal) && model.menu == nil && closed == 1,"↩ does the chosen act")
        // Letters look among the acts, and leave the search as it was.
        model.toggleMenu(); model.type("ㅂㅅ")
        check(model.menu == [.copy,.path] && model.typed == "ㅂㅅ" && model.text == "메모" && model.picked == 0,"letters find an act")
        model.type("rudfh")
        check(model.menu == [.path],"with the other input source on as well")
        model.type("끄기")
        check(model.menu == [.quit],"and by another word for it")
        let before = acted.count
        model.type("없는 동작")
        check(model.menu == [] && model.key(kVK_Return,[]) && model.key(kVK_DownArrow,[]) && acted.count == before && model.spoken == "결과 없음","no act by that name does nothing")
        model.use(Demo.catalog())
        check(model.menu == [] && model.typed == "없는 동작","what is typed there stays when apps are read again")
        check(model.key(kVK_Escape,[]) && model.menu?.count == 7 && model.typed.isEmpty && model.key(kVK_Escape,[]) && model.menu == nil && model.typed == "메모","esc clears that, then goes back")
        model.toggleMenu(); model.type("경로")
        check(model.key(kVK_Return,[]) && acted.last! == ("메모",.path) && model.menu == nil && model.sift.isEmpty,"↩ does the act that was found")
        model.toggleMenu(); model.search("메")
        check(model.menu == nil,"typing puts the list back")
        rightClicks()
        model.search("메모")
        check(!model.key(kVK_ANSI_C,.command,marked:true) && model.key(kVK_ANSI_C,.command) && acted.last! == ("메모",.copy),"⌘C copies the row unless letters are marked")
        check(model.key(kVK_ANSI_C,[.command,.option]) && acted.last! == ("메모",.path),"⌥⌘C copies where it is")
        let count = acted.count
        check(model.key(kVK_ANSI_Y,.command) && model.key(kVK_ANSI_K,.command,repeated:true) && acted.count == count && model.menu == nil,"an app has nothing to look at, and a held key does nothing")
        model.search("1+2")
        check(model.key(kVK_ANSI_C,.command) && acted.last! == ("3",.open),"⌘C on a sum copies the result")
        model.search("naver.com")
        check(model.key(kVK_ANSI_C,.command) && acted.last! == ("https://naver.com",.copy) && model.shown[0].text == "https://naver.com","and on an address the address")
        model.search("와이파이")
        check(model.acts(model.shown[0]) == [.open,.nick,.hot] && model.shown[0].verb == "열기","a setting can be opened and named")
        // Keys can be changed.
        model.search("메모")
        model.prefs.set(.reveal,Shortcut(code:kVK_ANSI_R,flags:cmdKey))
        check(model.key(kVK_ANSI_R,.command) && acted.last! == ("메모",.reveal) && !model.key(kVK_Return,.command),"a changed key takes the place of the old one")
        let saved = try! JSONDecoder().decode(Preferences.self,from:try! JSONEncoder().encode(model.prefs))
        check(saved.key(.reveal).label == "⌘R" && saved.key(.look) == Act.look.standard && saved.keys.count == 1,"and is kept")
        model.prefs.set(.reveal,Act.reveal.standard); model.prefs.set(.menu,.off)
        check(model.prefs.keys.count == 1 && model.key(kVK_ANSI_KeypadEnter,.command) && !model.key(kVK_ANSI_K,.command) && model.menu == nil,"a key can be switched off")
        check(Act.editable.map { $0.standard }.filter { !$0.isOff }.map(\.label) == ["⌘↩","⌘Y","⌘C","⌥⌘C","⇧⌘↩","⌥⌘↩","⌘K","⌘,"],"the usual keys")
        let taken = Preferences().taken(besides:.look)
        check(Act.editable.allSatisfy { $0.standard.listRefusal(Preferences().taken(besides:$0)) == nil } && !taken.contains { $0.0 == Act.look.name } && taken.count == 17+5,"the usual keys get along")
        for key in [Shortcut(code:kVK_ANSI_A,flags:cmdKey),Shortcut(code:kVK_ANSI_Z,flags:cmdKey | shiftKey),Shortcut(code:kVK_ANSI_3,flags:cmdKey),Shortcut(code:kVK_ANSI_N,flags:controlKey),Shortcut(code:kVK_DownArrow,flags:cmdKey),
                    Shortcut(code:kVK_ANSI_L,flags:0),Shortcut(code:kVK_ANSI_L,flags:optionKey),Shortcut(code:kVK_ANSI_L,flags:shiftKey),Act.reveal.standard,.standard,.windows] {
            check(key.listRefusal(taken) != nil,"\(key.label) is refused in the list")
        }
        for key in [Shortcut.off,Shortcut(code:kVK_F5,flags:0),Shortcut(code:kVK_ANSI_L,flags:cmdKey),Shortcut(code:kVK_ANSI_K,flags:cmdKey | shiftKey),Shortcut(code:kVK_ANSI_3,flags:cmdKey | optionKey),
                    Shortcut(code:kVK_ANSI_O,flags:controlKey)] {
            check(key.listRefusal(taken) == nil,"\(key.label) may be used in the list")
        }
        // What the Mac and DachsRun do themselves.
        let fresh = Demo.model()
        for (typed,wanted) in [("잠자기","잠자기"),("sleep","잠자기"),("잠금","화면 잠금"),("lock","화면 잠금"),("재시동","재시동"),("재시작","재시동"),("restart","재시동"),("시스템 종료","시스템 종료"),
                               ("shutdown","시스템 종료"),("로그아웃","로그아웃"),("휴지통","휴지통 열기"),("모니터 끄기","디스플레이 끄기"),("스크린 세이버","화면 보호기 시작"),
                               ("닥스런 설정","DachsRun 설정"),("환경설정","DachsRun 설정"),("업데이트 확인","업데이트 확인"),("닥스런 종료","DachsRun 종료"),("설정","시스템 설정"),("ㅅㅈ","사진")] {
            check(first(typed,fresh) == wanted,"\(typed) finds \(wanted), not \(fresh.shown.first?.title ?? "nothing")")
        }
        check(Power.allCases.filter(\.asks) == [.restart,.shutdown,.logout] && Power.restart.entry.verb == "실행" && Power.restart.entry.detail.contains("확인"),"macOS asks before it restarts")
        check(Set(Catalog.commands.map(\.id)).count == Catalog.commands.count && Catalog.commands.count == Power.allCases.count+11,"each command once")
    }
    private static func update() {
        let updates = RunUpdater()
        let idle = updates.badge == nil
        updates.available = "99.0.0"
        let found = updates.badge == "새 버전 99.0.0" && updates.pendingVersion == "99.0.0"
        updates.checking = true
        check(idle && found && updates.badge == "다운로드 중","the badge follows a known version only")
        updates.install()
        check(!updates.installing && !updates.waitingForIdle,"nothing installs before an update is verified")
        check(UpdatePackage.valid("1.2.3") && UpdatePackage.valid("0.10.0") && !["1.2","1.2.x","1.2.3-beta","1.2.3; rm","","1..3","1234567.0.0"].contains(where:UpdatePackage.valid),"versions are three numbers")
        func release(_ tag: String, _ file: String, draft: Bool = false, size: Int = 5_000_000) -> UpdatePackage.Release {
            try! JSONDecoder().decode(UpdatePackage.Release.self,from:Data(#"{"tag_name":"\#(tag)","draft":\#(draft),"prerelease":false,"assets":[{"name":"\#(file)","size":\#(size)}],"more":1}"#.utf8))
        }
        func threw(_ release: UpdatePackage.Release) -> Bool { do { _ = try release.newer(than:"0.1.0"); return false } catch { return true } }
        let good = release("v0.2.0","DachsRun-0.2.0.dmg")
        check((try! good.newer(than:"0.1.0")) == "0.2.0" && (try! good.newer(than:"0.2.0")) == nil && (try! good.newer(than:"0.10.0")) == nil,"only a higher version is new")
        check(threw(release("0.2.0","DachsRun-0.2.0.dmg")) && threw(release("v0.2.0","DachsDeck-0.2.0.dmg")) && threw(release("v0.2.0","DachsRun-0.2.0.dmg",draft:true))
              && threw(release("v0.2.0","DachsRun-0.2.0.dmg",size:900_000_000)) && threw(release("v0.2","DachsRun-0.2.dmg")),"a release that is not ours in every part is refused")
        check(RunUpdater.percent(50,of:200) == 25 && RunUpdater.percent(300,of:200) == 100 && RunUpdater.percent(1,of:0) == nil,"how far a download is")
        check(UpdatePackage.repository == "bananapanya/dachsrun" && UpdatePackage.identity == Bundle.main.bundleIdentifier,"updates come from this app's own releases")
        let prefs = try! JSONDecoder().decode(Preferences.self,from:Data("{}".utf8))
        check(!prefs.autoUpdate && prefs.files && prefs.keys.isEmpty,"nothing is fetched unless asked")
    }
    /// Shows a quick look of this app's own icon for a moment, then closes it.
    private static func look() {
        guard let icon = Bundle.main.url(forResource:"DachsRun",withExtension:"icns") else { check(false,"a file to look at"); return }
        let look = Glance(), control = LookControl(look)
        NSApp.delegate = control
        look.show(icon)
        RunLoop.main.run(until:Date()+1.5)
        let shown = look.showing && QLPreviewPanel.shared()?.currentPreviewItem?.previewItemURL == icon
        look.close()
        RunLoop.main.run(until:Date()+0.3)
        check(shown && !look.showing,"a file is shown, and put away again")
    }
    private final class LookControl: NSObject, NSApplicationDelegate {
        let look: Glance
        init(_ look: Glance) { self.look = look }
        override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { true }
        override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) { panel.dataSource = look }
        override func endPreviewPanelControl(_ panel: QLPreviewPanel!) { panel.dataSource = nil }
    }
    /// Reads this Mac's own apps and settings, and opens none of them.
    private static func mac() {
        let start = Date(), found = Catalog.scan(), took = Date().timeIntervalSince(start)
        check(found.contains { $0.id == "app:com.apple.finder" } && found.contains { $0.id == "app:com.apple.Safari" } && found.contains { $0.id == "app:com.apple.systempreferences" },"apps of the system")
        check(Set(found.map(\.id)).count == found.count,"each only once")
        let panes = found.filter { $0.kind == .pane }.count
        check(panes > 20,"settings of the system")
        let model = Demo.model()
        model.use(found)
        let from = Date()
        for i in 0..<100 { model.search(["ㅅ","ㅅㅈ","시스템 설정","safari","rPtks"][i%5]) }
        let each = Date().timeIntervalSince(from)*10
        print(String(format:"%d apps, %d of %d settings, read in %.0f ms, %.1f ms a search",found.count-panes,panes,Catalog.known.count,took*1000,each))
        check(each < 16,"a search fits in one frame")
        let begin = Date(), desks = Desks.read(), windows = Desks.windows(desks)
        print(String(format:"%d desktops, %d windows, read in %.0f ms",desks.count,windows.count,Date().timeIntervalSince(begin)*1000))
        check(!desks.isEmpty && desks.contains(where:\.shown),"desktops of this Mac")
        let since = Date(), files = Files.find("Desktop")
        print(String(format:"%d files named Desktop, found in %.0f ms",files.count,Date().timeIntervalSince(since)*1000))
        check(files.allSatisfy { $0.kind == .file && Files.keeps($0.id.dropFirst(5).description,home:NSHomeDirectory()) },"files of this Mac, from the home folder only")
        // Only how many there are: their names are nobody's business here. Nothing is pressed.
        var tabs: ([Tab],Bool)?
        let asked = Date()
        Tabs.read { tabs = ($0,$1) }
        while tabs == nil, Date().timeIntervalSince(asked) < 3 { RunLoop.main.run(until:Date()+0.01) }
        print(String(format:"%d tabs, %d on show, read in %.0f ms%@",tabs?.0.count ?? 0,tabs?.0.filter(\.current).count ?? 0,Date().timeIntervalSince(asked)*1000,Reach.control ? "" : " (no permission to read them)"))
        check(tabs != nil,"browsers answer or are left behind")
        let open = OpenApps.read()
        check(open.contains { $0.bundle == "com.apple.finder" } && Set(open.map(\.bundle)).count == open.count,"the apps that are open, each once")
        print("windows by state:",[("shown",Win.State.shown),("in the Dock",.docked),("hidden",.hidden)].map { name,state in "\(windows.filter { $0.state == state }.count) \(name)" }.joined(separator:", "),
              "· apps with several:",Dictionary(grouping:windows,by:\.bundle).values.filter { $0.count > 1 }.count,"· open apps outside the usual folders:",open.filter { app in !found.contains { $0.id == "app:" + app.bundle } }.count)
        // What is in sight must be in the list, and nothing on a desktop in view may be there without being in sight.
        let sight = Set((CGWindowListCopyWindowInfo([.optionOnScreenOnly],kCGNullWindowID) as? [[String:Any]] ?? []).compactMap { $0[kCGWindowNumber as String] as? CGWindowID })
        check(windows.allSatisfy { $0.state != .shown || !$0.away.isEmpty || sight.contains($0.id) },"no window is listed as open that cannot be seen")
        // The list as it opens here. Only counts are printed.
        model.readOpen = OpenApps.read; model.readWindows = OpenWindows.read
        let opening = Date()
        model.show()
        print(String(format:"the list opens in %.0f ms",Date().timeIntervalSince(opening)*1000),"· rows:",model.shown.count,"· unfolded:",
              model.shown.filter(model.unfolded).map { "\($0.title) \(model.windows($0).count)" }.joined(separator:", "))
        check(model.shown.filter { $0.kind == .app }.allSatisfy { app in let own = model.windows(app).count; return model.shown.filter { $0.under == app.id }.count == (own > 1 ? own : 0) },"every window of an app with several has a row")
        check(model.open.allSatisfy { app in app.entry == nil || model.catalog.contains { $0.id == "app:" + app.bundle } },"every open app can be found")
        let outside = Outside.read()
        print("browsers:",outside.browsers.map(\.name).joined(separator:", "),"· usual:",outside.name(outside.usual),"· assistants with an app:",
              Assistant.allCases.filter { outside.helpers[$0] != nil }.map(\.name).joined(separator:", "))
        check(outside.browsers.contains { $0.id == "com.apple.Safari" } && Set(outside.browsers.map(\.id)).count == outside.browsers.count && !outside.usual.isEmpty,"browsers of this Mac, each once")
        check(Power.canLock && FileManager.default.fileExists(atPath:Power.saverApp.path) && FileManager.default.isExecutableFile(atPath:"/usr/bin/pmset"),"what the system commands need is there")
        print("asking macOS to restart, shut down or log out:",Power.mayTell == noErr ? "allowed" : "status \(Power.mayTell)")
        print("keys to switch desktops:",[false,true].map { Desks.key($0).map { "\($0.code)/\(String($0.flags.rawValue,radix:16))" } ?? "off" }.joined(separator:" "))
        check(windows.allSatisfy { window in desks.contains { $0.id == window.desk } },"every window is on one of them")
    }
}
