import AppKit
import Carbon.HIToolbox
import SwiftUI

/// Made-up habits for the pictures and the checks. The real settings are not read.
enum Demo {
    static func app(_ name: String, _ bundle: String, _ path: String, _ others: [String] = []) -> Entry {
        .app(name,others + Catalog.names(bundle,[name] + others),bundle:bundle,url:URL(fileURLWithPath:path))
    }
    static func catalog() -> [Entry] {
        Catalog.commands + Catalog.captures + Catalog.controls + Catalog.snaps + Catalog.themes + [app("Safari","com.apple.Safari","/Applications/Safari.app"),app("메모","com.apple.Notes","/System/Applications/Notes.app",["Notes"]),
         app("계산기","com.apple.calculator","/System/Applications/Calculator.app",["Calculator"]),app("캘린더","com.apple.iCal","/System/Applications/Calendar.app",["Calendar"]),
         app("Google Chrome","com.google.Chrome","/Applications/Google Chrome.app",["Chrome"]),app("시스템 설정","com.apple.systempreferences","/System/Applications/System Settings.app",["System Settings"]),
         app("Visual Studio Code","com.microsoft.VSCode","/Applications/Visual Studio Code.app",["Code"]),app("DachsDeck","com.bananapanya.dachsdeck","/Applications/DachsDeck.app"),
         app("음악","com.apple.Music","/System/Applications/Music.app",["Music"]),app("사진","com.apple.Photos","/System/Applications/Photos.app",["Photos"])]
            + Catalog.panes(Set(Catalog.known.map(\.id)))
    }
    /// Settings that are gone with the process. A real suite would leave a file behind after every check.
    private final class Memory: UserDefaults {
        private var kept = [String:Any]()
        override func object(forKey key: String) -> Any? { kept[key] }
        override func data(forKey key: String) -> Data? { kept[key] as? Data }
        override func bool(forKey key: String) -> Bool { kept[key] as? Bool ?? false }
        override func string(forKey key: String) -> String? { kept[key] as? String }
        override func set(_ value: Any?, forKey key: String) { kept[key] = value }
        override func set(_ value: Bool, forKey key: String) { kept[key] = value }
        override func removeObject(forKey key: String) { kept[key] = nil }
    }
    static func store() -> UserDefaults { Memory(suiteName:"com.bananapanya.dachsrun.demo")! }
    /// Files as Spotlight would name them: every word somewhere in the name, as typed or with the other input source on.
    static func find(_ text: String, _ paths: [String]? = nil) -> [Entry] {
        let home = "/Users/dachs", words = text.lowercased().split(whereSeparator:\.isWhitespace).map(String.init)
        return (paths ?? ["/Documents/기획/신제품 기획안.pages","/Documents/보고서/4분기 매출 보고.pdf","/Desktop/닥스훈트 산책 코스.png","/Downloads/DachsRun-0.1.0.dmg",
                "/Library/Mobile Documents/com~apple~CloudDocs/여행/제주 일정.numbers"]).filter { path in
            let name = (path as NSString).lastPathComponent.lowercased()
            return !words.isEmpty && words.allSatisfy { word in name.contains(word) || (Hangul.fromKeys(word) ?? Hangul.toKeys(word)).map(name.contains) == true }
        }.map { Files.entry(home+$0,name:($0 as NSString).lastPathComponent,home:home) }
    }
    /// Two browsers, of which only one opens a private window when told, and one assistant with an app.
    static func outside() -> Outside {
        Outside(browsers:[Browser(id:"com.google.Chrome",name:"Google Chrome"),Browser(id:"com.apple.Safari",name:"Safari")],usual:"com.apple.Safari",
                helpers:[.claude:"com.anthropic.claudefordesktop"])
    }
    static func model() -> RunModel {
        let model = RunModel(store:store())
        model.scan = { catalog() }
        model.find = { $1(find($0)) }
        model.outside = outside()
        model.define = define
        model.use(catalog())
        return model
    }
    /// A small dictionary of its own.
    static func define(_ asked: Words.Asked, _ done: @escaping ([Words.Sense]) -> Void) {
        let all = [Words.Sense(word:"산책 (散策)",sound:"",text:t("a walk; a stroll","noun a walk taken for pleasure or fresh air")),Words.Sense(word:"산ː책 (散策)",sound:"",text:t("명사 바람을 쐬거나 쉬려고 천천히 걷는 일","noun walking slowly to rest")),
                   Words.Sense(word:"dachs·hund",sound:"dákshùnd",text:t("명사 다리가 짧고 허리가 긴 개의 한 품종. 닥스훈트","noun a dog of a breed with short legs and a long body"))]
        done(all.filter { Search.normalize($0.name).filter { $0 < 0x2B0 || $0 > 0x2FF }.starts(with:Search.normalize(asked.word)) || $0.name.replacingOccurrences(of:"·",with:"") == asked.word })
    }
    /// The height that the search takes when nothing holds it back.
    static func tall(_ model: RunModel) -> CGFloat {
        NSHostingController(rootView:RootView(model:model,live:false).fixedSize(horizontal:false,vertical:true)).sizeThatFits(in:CGSize(width:RootView.width,height:1)).height
    }
    /// Three windows of one app, one of them in the Dock and one on another desktop, and one of another.
    static func windows() -> [Win] {
        func win(_ id: CGWindowID, _ app: String, _ bundle: String, _ title: String, _ path: String, _ state: Win.State = .shown, _ away: String = "") -> Win {
            Win(id:id,pid:pid_t(id/10),app:app,title:title,bounds:CGRect(x:100,y:80,width:900,height:640),desk:away.isEmpty ? 1 : 5,path:path,bundle:bundle,state:state,away:away)
        }
        let code = "/Applications/Visual Studio Code.app", chrome = "/Applications/Google Chrome.app"
        return [win(11,"Visual Studio Code","com.microsoft.VSCode","Model.swift — dachsrun",code),win(21,"Google Chrome","com.google.Chrome","닥스훈트 산책 코스",chrome),
                win(12,"Visual Studio Code","com.microsoft.VSCode","기획서.md — dachshouse",code,.shown,"데스크탑 2"),win(13,"Visual Studio Code","com.microsoft.VSCode","",code,.docked)]
    }
    /// Made-up copies, newest first, kept in memory on a clipboard of their own.
    static func clips(on: Bool = true) -> ClipModel {
        let history = ClipHistory(vault:nil), now = Date()
        func add(_ kind: ClipKind, _ text: String, _ app: String, ago: TimeInterval, files: [String] = [], pinned: Bool = false, image: Data? = nil) {
            var clip = Clip(kind:kind,text:text,files:files,app:app,created:now-ago,used:now-ago,pinned:pinned)
            clip.digest = Board.digest(kind,[Data((text + files.joined()).utf8),image ?? Data()])
            clip.bytes = image?.count ?? text.utf8.count
            if image != nil { (clip.width,clip.height) = (640,400) }
            let payload: Payload = image.map { [[NSPasteboard.PasteboardType.png.rawValue:$0]] } ?? (kind == .file ? [] : [[NSPasteboard.PasteboardType.string.rawValue:Data(text.utf8)]])
            history.add(Captured(clip:clip,payload:payload))
        }
        let picture = NSImage(size:CGSize(width:640,height:400),flipped:true) { all in
            NSColor(calibratedRed:0.96,green:0.9,blue:0.78,alpha:1).setFill(); all.fill()
            NSColor(calibratedRed:0.55,green:0.35,blue:0.2,alpha:1).setFill()
            NSBezierPath(roundedRect:CGRect(x:140,y:170,width:330,height:90),xRadius:45,yRadius:45).fill()
            NSBezierPath(ovalIn:CGRect(x:420,y:120,width:120,height:100)).fill()
            for x in [170,230,370,430] { CGRect(x:x,y:250,width:26,height:50).fill() }
            return true
        }
        let png = picture.tiffRepresentation.flatMap { NSBitmapImageRep(data:$0)?.representation(using:.png,properties:[:]) }
        add(.text,"서울특별시 종로구 세종대로 1","메모",ago:86400*3,pinned:true)
        add(.file,"","Finder",ago:7200,files:["/Users/dachs/Documents/보고서/4분기 매출 보고.pdf","/Users/dachs/Desktop/닥스훈트 산책 코스.png"])
        add(.image,"","미리보기",ago:3000,image:png)
        add(.text,"let top = min(area.maxY-20,max(area.maxY-area.height*0.2,area.minY+frame.height+20))","Xcode",ago:1500)
        add(.link,"https://github.com/bananapanya/dachsrun","Safari",ago:600)
        add(.text,"신제품 기획안 검토 의견\n\n1. 출시 일정은 3월 둘째 주가 좋겠습니다.\n2. 가격은 3만 5천 원으로 정리했습니다.\n3. 산책 코스 지도는 다음 주에 드리겠습니다.","메모",ago:40)
        let model = ClipModel(history:history,board:NSPasteboard.withUniqueName())
        model.on = on
        model.use(history)
        model.show()
        return model
    }
    static func overview(_ size: CGSize, _ showing: Showing, _ windows: [Win]? = nil) -> OverviewModel {
        let desks = [Desk(id:1,display:0,number:1,shown:true),Desk(id:5,display:0,number:2),Desk(id:7,display:1,number:1,shown:true)]
        func win(_ id: CGWindowID, _ app: String, _ title: String, _ path: String, _ desk: UInt64, _ width: CGFloat, _ height: CGFloat) -> Win {
            Win(id:id,pid:1,app:app,title:title,bounds:CGRect(x:100,y:80,width:width,height:height),desk:desk,path:path)
        }
        let model = OverviewModel()
        model.show(desks,windows ?? [win(1,"메모","신제품 기획안","/System/Applications/Notes.app",1,900,640),win(2,"Safari","닥스훈트 산책 코스","/Applications/Safari.app",1,1280,800),
                          win(3,"캘린더","","/System/Applications/Calendar.app",1,1000,700),win(4,"미리보기","4분기 매출 보고.pdf","/System/Applications/Preview.app",5,700,900),
                          win(5,"터미널","zsh","/System/Applications/Utilities/Terminal.app",5,800,500),win(6,"음악","","/System/Applications/Music.app",7,1100,700)],in:size,showing)
        return model
    }
    /// Stands in for a picture of a window.
    private static func picture(_ window: Win) -> NSImage {
        let size = window.bounds.size, tint = [NSColor.systemYellow,.systemBlue,.systemRed,.systemPurple,.black,.systemPink][Int(window.id-1)%6]
        return NSImage(size:size,flipped:true) { all in
            (tint == .black ? NSColor.black : .white).setFill(); all.fill()
            NSColor(white:tint == .black ? 0.2 : 0.93,alpha:1).setFill(); CGRect(x:0,y:0,width:size.width,height:52).fill()
            for (i,color) in [NSColor.systemRed,.systemYellow,.systemGreen].enumerated() { color.setFill(); NSBezierPath(ovalIn:CGRect(x:20+CGFloat(i)*26,y:18,width:16,height:16)).fill() }
            tint.withAlphaComponent(0.75).setFill(); CGRect(x:40,y:90,width:size.width*0.4,height:30).fill()
            NSColor(white:tint == .black ? 0.5 : 0.8,alpha:1).setFill()
            for line in stride(from:CGFloat(150),to:size.height-40,by:34) { CGRect(x:40,y:line,width:(size.width-80)*(0.6+0.4*abs(sin(line))),height:12).fill() }
            return true
        }
    }
    /// The pictures for the app's page on the website: what each language finds, with made-up files and windows in that language.
    private static func site(_ folder: URL) {
        let model = RunModel(store:store()), code = "/Applications/Visual Studio Code.app", notes = "/System/Applications/Notes.app", chrome = "/Applications/Google Chrome.app"
        let names = ["com.apple.Notes":"Notes","com.apple.calculator":"Calculator","com.apple.iCal":"Calendar","com.apple.systempreferences":"System Settings","com.apple.Music":"Music","com.apple.Photos":"Photos"]
        // macOS names its apps in its own language, so a picture in the other one needs them said.
        let entries = catalog().map { entry -> Entry in
            guard Tongue.english, case .app(let url) = entry.action, let bundle = Bundle(url:url)?.bundleIdentifier, let name = names[bundle] else { return entry }
            return app(name,bundle,url.path,[entry.title])
        }
        let paths = Tongue.english ? ["/Documents/Launch/Launch plan.pages","/Documents/Reports/Q4 sales report.pdf","/Desktop/Travel plan.numbers"]
                                   : ["/Documents/기획/신제품 기획안.pages","/Documents/보고서/4분기 매출 보고.pdf","/Desktop/여행 기획.numbers"]
        func win(_ id: CGWindowID, _ app: String, _ bundle: String, _ title: String, _ path: String, _ desk: UInt64 = 1) -> Win {
            Win(id:id,pid:pid_t(id/10),app:app,title:title,bounds:CGRect(x:100,y:80,width:900,height:640),desk:desk,path:path,bundle:bundle,away:desk == 1 ? "" : t("데스크탑 2","Desktop 2"))
        }
        let open = [win(11,t("메모","Notes"),"com.apple.Notes",t("신제품 기획안","Launch plan"),notes),win(21,"Visual Studio Code","com.microsoft.VSCode",t("기획서.md — dachsrun","plan.md — dachsrun"),code,5)]
        model.scan = { entries }; model.outside = outside(); model.use(entries)
        model.find = { $1(find($0,paths)) }
        model.define = define
        model.readWindows = { $0(open) }
        model.readTabs = { $0([Tab(title:t("기획 회의록 - Google Docs","Planning notes - Google Docs"),browser:"Google Chrome",path:chrome,current:true)],true) }
        model.readOpen = { ["com.apple.Notes","com.microsoft.VSCode","com.google.Chrome"].map { OpenApp(bundle:$0) } }
        let panel = RunPanel(model,interactive:false), tall = CGFloat(690)
        let settings = NSWindow(contentRect:CGRect(origin:.zero,size:CGSize(width:SettingsView.size.width,height:tall)),styleMask:[.borderless],backing:.buffered,defer:false)
        settings.isReleasedWhenClosed = false
        settings.contentView = NSHostingView(rootView:SettingsView(height:tall,model:model,updater:model.updater,clips:clips()))
        let around = OverviewView.bar+OverviewView.foot+2
        let list = overview(CGSize(width:OverviewView.list,height:900),.list,[win(1,t("메모","Notes"),"",t("신제품 기획안","Launch plan"),notes),win(2,"Safari","",t("닥스훈트 산책 코스","Dachshund walks"),"/Applications/Safari.app"),
            win(3,t("캘린더","Calendar"),"","","/System/Applications/Calendar.app"),win(4,t("미리보기","Preview"),"",t("4분기 매출 보고.pdf","Q4 sales report.pdf"),"/System/Applications/Preview.app",5),
            win(5,"Visual Studio Code","","Model.swift — dachsrun",code,5),win(6,t("음악","Music"),"","","/System/Applications/Music.app",7)])
        let narrow = OverviewPanel(list,interactive:false)
        narrow.setFrame(CGRect(x:-30000,y:-30000,width:OverviewView.list,height:list.spread.height+around),display:true)
        for window in [panel,settings,narrow] { window.setFrameOrigin(CGPoint(x:-30000,y:-30000)); window.orderBack(nil) }
        func save(_ name: String, _ window: NSWindow, on ground: NSColor? = nil) {
            RunLoop.main.run(until:Date()+0.5)
            guard let view = window.contentView, let rep = view.bitmapImageRepForCachingDisplay(in:view.bounds) else { return }
            view.cacheDisplay(in:view.bounds,to:rep)
            // The view leaves the ground to its window, and the page behind the picture may be dark.
            if let ground, let context = NSGraphicsContext(bitmapImageRep:rep) {
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = context
                ground.setFill()
                view.bounds.fill(using:.destinationOver)
                context.flushGraphics()
                NSGraphicsContext.restoreGraphicsState()
            }
            try? rep.representation(using:.png,properties:[:])?.write(to:folder.appendingPathComponent("dachsrun-" + name + (Tongue.english ? ".en" : "") + ".png"))
        }
        model.show()
        for (name,text) in [("search",t("기획","plan")),("typo",t("rPtksrl","chorme")),("sum",t("3만 5천 * 12","72 f in c")),("place",t("절반","half")),("emoji",t("이모지 하트","emoji heart")),
                            ("word",t("뜻 산책","define dachshund")),("timer",t("타이머 25분 회의 준비","timer 25 min standup"))] {
            model.search(text); panel.fit(model.shown.count); save(name,panel)
        }
        model.search(t("신제품","launch")); model.selected = model.shown.firstIndex { $0.kind == .file } ?? 0
        model.toggleMenu(); model.type(t("ㅂㅅ","copy")); panel.fit(model.menu?.count ?? 0,menu:true); save("acts",panel)
        save("windows",narrow)
        model.pane = .look; save("themes",settings,on:.white)
    }
    static func render(_ folder: URL) {
        try? FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        if CommandLine.arguments.contains("--site") { NSApp.appearance = NSAppearance(named:.aqua); site(folder); exit(0) }
        NSApp.appearance = NSAppearance(named:CommandLine.arguments.contains("--dark") ? .darkAqua : .aqua)
        let model = model()
        // The looks that can be chosen, for a picture of each.
        if CommandLine.arguments.contains("--large") { model.prefs.scale = .larger; model.prefs.tint = .green; model.prefs.browser = "com.google.Chrome"; model.prefs.assistant = .claude }
        func argument(_ name: String) -> String? { let all = CommandLine.arguments; return all.firstIndex(of:name).flatMap { $0+1 < all.count ? all[$0+1] : nil } }
        if CommandLine.arguments.contains("--solid") { model.prefs.fill = .full }
        if let skin = argument("--skin").flatMap(Skin.init) { model.prefs.skin = skin }
        if let color = argument("--color"), NSColor(code:color) != nil { model.prefs.custom = color; model.prefs.tint = .custom }
        Theme.use(model.prefs)
        let panel = RunPanel(model,interactive:false)
        // The whole page instead of the part that fits.
        let tall = argument("--tall").flatMap(Double.init).map { CGFloat($0) } ?? SettingsView.size.height
        let settings = NSWindow(contentRect:CGRect(origin:.zero,size:CGSize(width:SettingsView.size.width,height:tall)),styleMask:[.borderless],backing:.buffered,defer:false)
        settings.isReleasedWhenClosed = false
        // Glass is made by the window server, so it is only seen on the screen. This covers a part of it with colours for a moment and takes a picture of that part.
        if CommandLine.arguments.contains("--glass"), let area = NSScreen.main?.visibleFrame {
            let frame = CGRect(x:area.midX-380,y:area.midY-260,width:760,height:520)
            let back = NSPanel(contentRect:frame,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
            back.contentView = NSHostingView(rootView:LinearGradient(colors:[.cyan,.purple,.orange],startPoint:.topLeading,endPoint:.bottomTrailing)
                .overlay { VStack(spacing:14) { ForEach(0..<14,id:\.self) { Text(String(repeating:"뒤에 있는 글 \($0) ",count:9)).font(.system(size:18)).lineLimit(1).foregroundStyle($0%2 == 0 ? .black : .white) } } })
            back.level = .popUpMenu; back.orderFrontRegardless()
            for haze in Haze.allCases {
                (model.prefs.skin,model.prefs.haze) = (.liquid,haze); Theme.use(model.prefs)
                model.search("ㅅㅈ"); panel.fit(model.shown.count)
                panel.setFrameOrigin(CGPoint(x:frame.midX-panel.frame.width/2,y:frame.midY-panel.frame.height/2)); panel.orderFrontRegardless()
                RunLoop.main.run(until:Date()+0.8)
                let shot = Process(); shot.executableURL = URL(fileURLWithPath:"/usr/sbin/screencapture")
                shot.arguments = ["-x","-R\(Int(frame.minX)),\(Int(NSScreen.screens[0].frame.maxY-frame.maxY)),760,520",folder.appendingPathComponent("glass-\(haze.rawValue).png").path]
                try? shot.run(); shot.waitUntilExit()
            }
            exit(0)
        }
        // The search alone, once in every theme.
        if CommandLine.arguments.contains("--skins") {
            panel.setFrameOrigin(CGPoint(x:-30000,y:-30000)); panel.orderBack(nil)
            for skin in Skin.allCases {
                model.prefs.skin = skin; Theme.use(model.prefs)
                model.search("ㅅㅈ"); panel.fit(model.shown.count)
                RunLoop.main.run(until:Date()+0.3)
                guard let view = panel.contentView, let rep = view.bitmapImageRepForCachingDisplay(in:view.bounds) else { continue }
                view.cacheDisplay(in:view.bounds,to:rep)
                try? rep.representation(using:.png,properties:[:])?.write(to:folder.appendingPathComponent(skin.rawValue + ".png"))
            }
            exit(0)
        }
        let clips = clips(), board = ClipPanel(clips,interactive:false)
        clips.access = true
        settings.contentView = NSHostingView(rootView:SettingsView(height:tall,model:model,updater:model.updater,clips:clips))
        for window in [panel,settings,board] { window.setFrameOrigin(CGPoint(x:-30000,y:-30000)); window.orderBack(nil) }
        let only = argument("--only")?.split(separator:",").map(String.init)
        func save(_ name: String, _ window: NSWindow) {
            guard only?.contains(name) != false else { return }
            RunLoop.main.run(until:Date()+0.5)
            guard let view = window.contentView, let rep = view.bitmapImageRepForCachingDisplay(in:view.bounds) else { return }
            view.cacheDisplay(in:view.bounds,to:rep)
            try? rep.representation(using:.png,properties:[:])?.write(to:folder.appendingPathComponent(name + ".png"))
        }
        func search(_ text: String, _ name: String) { model.search(text); panel.fit(model.shown.count); save(name,panel) }
        panel.fit(0); save("First",panel)
        search("ㅅㅈ","DachsRun"); search("zmfha","Swapped"); search("3만 5천 * 12","Sum"); search("닥스훈트 산책","Web")
        for _ in 0..<3 { model.search("크롬"); model.run() }
        model.search("메모"); model.run()
        search("","Usual")
        model.readOpen = { ["com.microsoft.VSCode","com.google.Chrome","com.apple.Safari","com.bananapanya.dachsdeck","com.apple.iCal"].map { OpenApp(bundle:$0) } }
        model.show(); panel.fit(model.shown.count); save("Open",panel)
        model.readWindows = { $0(windows()) }
        model.show(); panel.fit(model.shown.count); save("Windows",panel)
        search("vsc","WindowsFound"); model.selected = 1; model.toggleMenu(); panel.fit(model.menu?.count ?? 0,menu:true); save("WindowActs",panel)
        search("기획서","WindowByName"); search("100일 뒤","Date"); search("절반","Snaps"); search("테마","Themes")
        model.readWindows = { _ in }
        let chrome = "/Applications/Google Chrome.app"
        model.readTabs = { $0([Tab(title:"닥스훈트 산책 코스 - 네이버 블로그",browser:"Google Chrome",path:chrome,current:true),Tab(title:"크롬 확장 프로그램 문서",browser:"Google Chrome",path:chrome),
                               Tab(title:"강아지 산책 시간",browser:"Safari",path:"/Applications/Safari.app")],true) }
        search("산책","Tabs"); search("크롬","TabsAndApp")
        model.prefs.spots = [Spot.samples[0],Spot(names:"업무 보드, 지라",address:"https://jira.example.com/board"),Spot(names:"블로그",address:"블로그 주소")]
        model.prefs.nicks = [Nick(id:"app:com.google.Chrome",title:"Google Chrome",names:"업무용, 회사"),Nick(id:"app:gone",title:"지운 앱",names:"옛날")]
        model.prefs.snips = [Snip(id:"account",names:"계좌, 통장",text:"닥스은행 123-456-789\n예금주 닥스"),Snip(id:"empty",names:"회신",text:"")]
        model.prefs.hots = [Hot(id:"snap:left",title:"왼쪽 절반으로",key:Shortcut(code:kVK_LeftArrow,flags:controlKey | optionKey)),Hot(id:"app:gone",title:"지운 앱")]
        search("계좌","Snippet"); search("이모지 하트","Emoji"); search("볼륨 30","Volume")
        search("지도 강남역","Place"); search("업무","Names")
        search("뜻 산책","Word"); search("dachshund 뜻","WordSound"); search("#FF8800","Color"); search("타이머 25분 회의 준비","Timer")
        let bells = Alarms(store())
        for alarm in [Alarm(name:"회의 준비",span:1500,due:Date()-1),Alarm(span:600,due:Date()-1)] { bells.add(alarm) }
        model.alarms = { [Alarm(id:"a",name:"빨래",span:3600,due:Date()+1500)] }
        search("타이머 ","Timers")
        model.alarms = { [] }
        let bell = BellPanel(bells); bell.fit(); bell.setFrameOrigin(CGPoint(x:-30000,y:-30000)); bell.orderBack(nil); save("Bell",bell); bell.orderOut(nil)
        let item = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName:"dog",accessibilityDescription:nil); DachsRun.count("24:58",on:item)
        if let window = item.button?.window { save("Countdown",window) }
        NSStatusBar.system.removeStatusItem(item)
        model.readTabs = { _ in }; model.readOpen = { [] }; model.show()
        model.pane = .own; save("SettingsOwn",settings); model.pane = .general
        model.prefs.spots = []; model.prefs.nicks = []
        search("기획","Files"); search("32평","Amount"); search("재시","Commands")
        model.search("닥스훈트 산책"); model.selected = model.shown.count-1; model.toggleMenu()
        panel.fit(model.menu?.count ?? 0,menu:true); save("Ask",panel)
        model.search("없는 말입니다"); panel.fit(model.shown.count); save("Nothing",panel)
        model.search("크롬"); model.running = { _ in true }; model.toggleMenu()
        panel.fit(model.menu?.count ?? 0,menu:true); save("Acts",panel)
        model.type("ㅂㅅ"); panel.fit(model.menu?.count ?? 0,menu:true); save("ActsFound",panel)
        model.type("없는 동작"); panel.fit(model.menu?.count ?? 0,menu:true); save("ActsNone",panel)
        model.search("")
        save("Settings",settings)
        let guide = NSWindow(contentRect:CGRect(origin:.zero,size:WelcomeView.size),styleMask:[.borderless],backing:.buffered,defer:false)
        guide.isReleasedWhenClosed = false
        guide.contentView = NSHostingView(rootView:WelcomeView(model:model).background(Color(nsColor:.windowBackgroundColor)))
        guide.setFrameOrigin(CGPoint(x:-30000,y:-30000)); guide.orderBack(nil)
        save("Welcome",guide)
        // As macOS 27.3 has it, with no app allowed yet and with only some.
        let asked = Reach.questions
        for (name,given) in [("WelcomeOverride",false),("WelcomeSomeApps",true)] {
            Reach.questions = Grant.Questions(scoped:true,trusted:{ given },allowed:{ _ in false },ask:{ _ in })
            guide.setContentSize(WelcomeView.size)
            guide.contentView = NSHostingView(rootView:WelcomeView(model:model).background(Color(nsColor:.windowBackgroundColor)))
            save(name,guide)
        }
        settings.contentView = NSHostingView(rootView:SettingsView(height:tall,model:model,updater:model.updater,clips:clips))
        model.pane = .clips; save("SettingsSomeApps",settings)
        Reach.questions = asked
        settings.contentView = NSHostingView(rootView:SettingsView(height:tall,model:model,updater:model.updater,clips:clips))
        model.pane = .look; save("SettingsLook",settings)
        model.pane = .web; save("SettingsWeb",settings)
        model.pane = .keys; save("SettingsKeys",settings)
        model.prefs.scroll = Scrolling(wheel:true); model.prefs.hangul = .command; model.inputs = InputState(wheel:.on,hangul:.on,source:"F18")
        model.pane = .input; save("SettingsInput",settings)
        model.prefs.scroll = Scrolling(); model.prefs.hangul = .off; model.inputs = InputState()
        model.updater.available = "0.2.0"
        model.pane = .clips; model.prefs.clips = true; save("SettingsClips",settings)
        model.pane = .update; save("SettingsUpdate",settings)
        save("Clips",board)
        clips.step(3); save("ClipsImage",board)
        clips.step(1); save("ClipsFiles",board)
        clips.search("ㄱㅎㅇ"); save("ClipsFound",board)
        clips.search("없는 말"); save("ClipsNone",board)
        clips.search(""); clips.access = false; clips.on = false; save("ClipsOff",board)
        panel.fit(model.shown.count); save("NewVersion",panel)
        let room = CGSize(width:1480,height:800), around = OverviewView.bar+OverviewView.foot+2
        let list = overview(CGSize(width:OverviewView.list,height:900),.list), narrow = OverviewPanel(list,interactive:false)
        narrow.setFrame(CGRect(x:-30000,y:-30000,width:OverviewView.list,height:list.spread.height+around),display:true)
        narrow.orderBack(nil)
        save("List",narrow)
        if let window = list.windows.first(where:{ $0.id == 2 }) { list.drag(window,CGSize(width:30,height:205),CGPoint(x:200,y:list.spread.cards[2].frame.midY)); save("ListDragging",narrow); list.cancelDrag() }
        list.control = false; list.seeing = false; list.search("ㅅ")
        narrow.setFrame(CGRect(x:-30000,y:-30000,width:OverviewView.list,height:list.spread.height+around),display:true)
        save("ListFound",narrow)
        let spread = overview(room,.previews), wide = OverviewPanel(spread,interactive:false)
        wide.setFrame(CGRect(x:-30000,y:-30000,width:room.width,height:room.height+around),display:true)
        wide.orderBack(nil)
        save("PreviewsBare",wide)
        for window in spread.windows { spread.pictures[window.id] = picture(window) }
        save("Previews",wide)
        if let window = spread.windows.first(where:{ $0.id == 2 }) { spread.drag(window,CGSize(width:900,height:60),CGPoint(x:1200,y:400)); save("Dragging",wide) }
        exit(0)
    }
}
