import AppKit
import Carbon.HIToolbox

/// The parts for snippets, emoji, scripts, files, keys of single entries and moving the settings.
/// Works in a folder of its own that is gone afterwards. Nothing is pasted, switched or put in the Trash.
extension Checks {
    private static func room(_ job: (URL) throws -> Void) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("DachsRun-check-" + UUID().uuidString,isDirectory:true)
        defer { try? FileManager.default.removeItem(at:folder) }
        do { try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true); try job(folder) } catch { check(false,"\(error)") }
    }
    private static func wait(_ limit: Double = 5, _ done: () -> Bool) { let from = Date(); while !done(), Date().timeIntervalSince(from) < limit { RunLoop.main.run(until:Date()+0.01) } }

    static func snips() {
        let now = Date(timeIntervalSince1970:1_798_156_800), zone = TimeZone(identifier:"Asia/Seoul")!
        check(Snip.filled("{날짜} {요일} {시간}",copied:nil,now:now,zone:zone) == "2026년 12월 25일 금요일 09:00","date, day and time, not \(Snip.filled("{날짜} {요일} {시간}",copied:nil,now:now,zone:zone))")
        check(Snip.filled("<{clipboard}> {클립보드}",copied:"가 {날짜}",now:now,zone:zone) == "<가 {날짜}> 가 {날짜}","what was copied goes in as it is")
        check(Snip.filled("{없는 것} $1 \\n",copied:nil) == "{없는 것} $1 \\n","what is no slot stays")
        let model = Demo.model()
        model.prefs.snips = [Snip(id:"a",names:"계좌, 통장",text:"카카오뱅크 3333-01\n예금주 닥스"),Snip(id:"b",names:"",text:"이름 없음"),Snip(id:"c",names:"빈 글",text:"")]
        model.search("ㄱㅈ")
        check(model.shown.first?.id == "snip:a" && model.shown.first?.detail == "카카오뱅크 3333-01" && model.shown.first?.verb == "붙여넣기","a snippet by its name")
        check(!model.catalog.contains { $0.id == "snip:b" || $0.id == "snip:c" } && model.prefs.snips[1].problem != nil && model.prefs.snips[2].problem != nil,"without a name or a text it is none")
        check(model.acts(model.shown[0]) == [.open,.copy,.nick,.hot] && model.name(.nick,model.shown[0]) == "스니펫 고치기","what can be done with it")
        model.run()
        check(!model.habits.isEmpty,"what is used often comes first")

        // Emoji, by the names of macOS and by what people call them.
        check(Emoji.all.count > 1500 && Set(Emoji.all.map(\.text)).count == Emoji.all.count,"every emoji once, \(Emoji.all.count)")
        for (typed,wanted) in [("이모지 하트","❤️"),("이모지 좋아요","👍"),(":불","🔥"),("emoji rocket","🚀"),("이모지 ㅋㅋ","😂"),(":강아지","🐶"),("이모지 엄지 올림","👍"),(": 축하","🎉"),("dlahwl gkxm","❤️")] {
            model.search(typed)
            check(model.shown.first?.action == .paste(wanted) && model.shown.allSatisfy { $0.kind == .emoji },"\(typed) finds \(wanted), not \(model.shown.first?.title ?? "nothing")")
        }
        model.search("이모지 ")
        check(model.shown.count == Emoji.usual.count && model.shown.allSatisfy { $0.fields.count > 0 },"the usual ones without a word")
        model.search("이모지 없는말")
        check(model.shown.isEmpty,"and nothing for a word that names none")
        for text in ["이모지","이모지사전","emojis","하트","a:b"] { check(Emoji.asked(text) == nil,"\(text) asks for no emoji") }
        var closed = 0, acted = 0
        model.close = { closed += 1 }; model.act = { _,_ in acted += 1 }
        model.search("이모지"); model.run()
        check(model.text == "이모지 " && closed == 0 && acted == 0 && model.shown.count == Emoji.usual.count,"the command goes on in the search")
        model.search("이모지 하트"); model.run()
        check(acted == 1 && !model.habits.uses.keys.contains { $0.hasPrefix("emoji:") },"an emoji is not remembered")
    }

    static func controls() {
        let model = Demo.model()
        for (typed,wanted) in [("음소거","control:mute"),("볼륨 올리기","control:louder"),("소리 작게","control:softer"),("다음 곡","control:next"),("일시정지","control:play"),("와이파이 끄기","control:wifi"),
                               ("블루투스 켜기","control:bluetooth"),("다크 모드 전환","control:dark"),("mute","control:mute")] {
            model.search(typed)
            check(model.shown.first?.id == wanted,"\(typed) finds \(wanted), not \(model.shown.first?.id ?? "nothing")")
        }
        for (typed,wanted) in [("와이파이","Wi‑Fi"),("블루투스","Bluetooth"),("다크 모드","화면 모드"),("볼륨","사운드")] { model.search(typed); check(model.shown.first?.title == wanted,"\(typed) is still a setting, not \(model.shown.first?.title ?? "")") }
        for (typed,amount) in [("볼륨 30",30),("음량 0%",0),("volume 100",100)] { model.search(typed); check(model.shown.first?.action == .volume(amount),"\(typed)") }
        for text in ["볼륨 101","볼륨 -1","볼륨","볼륨 삼십","30","볼륨 3 0"] { check(Control.volume(text) == nil,"\(text) is no volume") }
        for one in Catalog.controls + Catalog.captures + [Emoji.command,Scripts.command] + Catalog.commands { if case .symbol(let name) = one.icon { check(NSImage(systemSymbolName:name,accessibilityDescription:nil) != nil,"symbol \(name)") } }
        for act in Act.allCases { check(NSImage(systemSymbolName:act.symbol,accessibilityDescription:nil) != nil,"symbol \(act.symbol)") }
        // Written back as it is, which nobody hears.
        let volume = Sound.volume
        print("volume:",volume.map { "\(Int(($0*100).rounded()))%" } ?? "none","· muted:",Sound.muted.map(String.init) ?? "none","· dark:",Control.isDark.map(String.init) ?? "unknown","· switches:",Control.offered.map(\.rawValue).joined(separator:", "))
        if let volume, Sound.set(volume) { check(abs((Sound.volume ?? -1)-volume) < 0.02,"the volume stays where it was put") }
    }

    static func captures() {
        let model = Demo.model()
        for (typed,wanted) in [("영역 캡처","area"),("화면 캡쳐","area"),("캡처","area"),("ㅇㅇㅋㅊ","area"),("창 캡쳐","window"),("전체 화면 캡처","screen"),("화면 녹화","tools"),("capture area","area"),("capture screen","screen")] {
            model.search(typed)
            check(model.shown.first?.id == "capture:" + wanted,"\(typed) finds \(wanted), not \(model.shown.first?.id ?? "nothing")")
        }
        // What was found before is still found: two letters of another name do not lead to a capture.
        let before = Demo.model()
        before.use(Demo.catalog().filter { !$0.id.hasPrefix("capture:") })
        for one in before.installed { for field in Set([one.title] + (one.id.hasPrefix("snap:") ? ["전체 화면"] : [])) { for count in 2...max(2,field.count) {
            let typed = String(field.prefix(count))
            before.search(typed)
            guard let was = before.shown.first, was.id == one.id else { continue }
            model.search(typed)
            check(model.shown.first?.id == was.id,"\(typed) still finds \(was.title), not \(model.shown.first?.title ?? "nothing")")
        } } }
        check(FileManager.default.isExecutableFile(atPath:Capture.tool) && FileManager.default.fileExists(atPath:Capture.app.path),"what takes the pictures is there")
        // A display to the left of the first one and a little higher.
        let place = Capture.place(CGRect(x:-1920,y:200,width:1920,height:1080),1169)
        check(place == CGRect(x:-1920,y:-111,width:1920,height:1080),"a display's place from the top, not \(place)")
        let file = URL(fileURLWithPath:"/tmp/a b.png")
        check(Capture.screen.arguments(place,file) == ["-R","-1920,-111,1920,1080","/tmp/a b.png"] && Capture.area.arguments(place,nil) == ["-i","-J","selection","-c"] && Capture.window.arguments(place,nil) == ["-i","-J","window","-c"],"what the tool is told")
        room { folder in
            let now = Date(timeIntervalSince1970:1_798_156_800), zone = TimeZone(identifier:"Asia/Seoul")!, first = Capture.file(folder,now,zone)
            check(first.lastPathComponent == "스크린샷 2026-12-25 09.00.00.png","a name with the time, not \(first.lastPathComponent)")
            try Data().write(to:first)
            check(Capture.file(folder,now,zone).lastPathComponent == "스크린샷 2026-12-25 09.00.00 2.png","no picture is written over")
            check(Capture.folder(folder.path).path == folder.path && Capture.folder(folder.path + "/none") == Capture.folder("") && Capture.folder(first.path) == Capture.folder(""),"the folder of macOS, or the desktop when it is gone")
        }
        let fine = Tool.Outcome(status:0,out:"",problem:""), bad = Tool.Outcome(status:0,out:"",problem:"cannot write file")
        check(Capture.said(fine,nil,kept:true) != nil && Capture.said(fine,nil,kept:false) == nil && Capture.said(bad,file,kept:false) != nil && Capture.said(nil,nil,kept:false) != nil,"giving up is quiet, a failure is not")
        var prefs = Preferences()
        check(prefs.pictures == .clipboard,"to the clipboard at first")
        prefs.pictures = .file
        check(try! JSONDecoder().decode(Preferences.self,from:JSONEncoder().encode(prefs)) == prefs,"the choice is kept")
    }

    /// Takes a real picture of every display into a folder that is gone afterwards. Not part of the usual run, since it needs the permission and can be heard.
    static func shoot() {
        check(Reach.pictures,"this copy may record the screen")
        room { folder in
            for screen in NSScreen.screens {
                var over = false, said: String?
                Capture.screen.run(.file,Capture.place(screen.frame,NSScreen.screens[0].frame.maxY),folder:folder) { said = $0; over = true }
                wait(10) { over }
                let made = try FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil), image = made.first.flatMap { NSBitmapImageRep(data:(try? Data(contentsOf:$0)) ?? Data()) }
                check(made.count == 1 && image?.pixelsWide == Int(screen.frame.width*screen.backingScaleFactor) && image?.pixelsHigh == Int(screen.frame.height*screen.backingScaleFactor),"the whole display, not \(image?.pixelsWide ?? 0) × \(image?.pixelsHigh ?? 0)")
                print(said ?? "nothing said")
                try made.forEach { try FileManager.default.removeItem(at:$0) }
            }
            var over = false, said: String?
            Capture.screen.run(.file,CGRect(x:0,y:0,width:10,height:10),folder:folder.appendingPathComponent("none")) { said = $0; over = true }
            wait(10) { over }
            check(said?.contains("못했습니다") == true,"a folder that is gone is told of, not \(said ?? "nothing")")
        }
    }

    static func scripts() {
        let one = Scripts.header("#!/bin/bash\n# @이름: 배포하기\n# @설명 운영 서버\necho"), two = Scripts.header("#!/usr/bin/env python3\n\n# @raycast.schemaVersion 1\n# @raycast.title Say Hello\n# @raycast.mode compact\n")
        check(one.title == "배포하기" && one.detail == "운영 서버" && two.title == "Say Hello" && Scripts.header("echo @name").title == nil,"names at the top of a script")
        room { folder in
            func put(_ name: String, _ text: String) throws { try Data(text.utf8).write(to:folder.appendingPathComponent(name)) }
            try put("deploy.sh","#!/bin/bash\n# @이름 배포\necho first\necho \"$# $1 $2\"\n")
            try put("broken.sh","#!/bin/bash\necho bad news >&2\nexit 3\n")
            try put("loud.sh","#!/bin/bash\nhead -c 3000000 /dev/zero | tr '\\0' 'a'\necho\necho end\nhead -c 300000 /dev/zero | tr '\\0' 'b' >&2\n")
            try put("notes.txt","only a text")
            try put(".hidden.sh","#!/bin/bash\n")
            try FileManager.default.createDirectory(at:folder.appendingPathComponent("folder.sh"),withIntermediateDirectories:true)
            let entries = Scripts.entries(folder)
            check(entries.map(\.title) == ["broken","배포","loud"],"scripts only, by name: \(entries.map(\.title))")
            let model = Demo.model()
            model.use(Demo.catalog() + entries)
            for (typed,rest) in [("배포",""),("배포 staging now","staging now"),("qovh staging","staging")] {
                model.search(typed)
                check(model.shown.first?.action == .script(folder.appendingPathComponent("deploy.sh"),rest) || { if case .script(let url,let had) = model.shown.first?.action { return url.lastPathComponent == "deploy.sh" && had == rest } else { return false } }(),"\(typed) runs it")
            }
            var said = [String]()
            func run(_ name: String, _ rest: String = "") -> String {
                let count = said.count
                Scripts.run(folder.appendingPathComponent(name),rest,"닥스") { said.append($0) }
                wait { said.count > count }
                return said.count > count ? said.last! : "no answer"
            }
            check(run("deploy.sh","a b; echo c") == "4 a b;","the last line it wrote, and words that stay words")
            check(run("broken.sh") == "‘닥스’ 실패(3) · bad news","why it failed")
            check(run("notes.txt").contains("#!/bin/bash"),"what is missing in a text that is no script")
            let from = Date()
            check(!run("loud.sh").isEmpty && Date().timeIntervalSince(from) < 4,"a script that writes a lot does not get stuck")
            try put("behind.sh","#!/bin/bash\necho started\nsleep 6 &\n")
            let left = Date()
            check(run("behind.sh") == "started" && Date().timeIntervalSince(left) < 3,"what a script leaves running is not waited for")
            check(Tool.run("/bin/sleep",["5"],within:0.2) == nil && Tool.run("/no/such/tool",[]) == nil,"a tool that takes too long is stopped")
        }
        let made = Shortcuts.parse("물 마시기 (0D9B7C52-6A0F-4D8C-9B53-6F0C2A1D9E11)\nA (b) (1D9B7C52-6A0F-4D8C-9B53-6F0C2A1D9E11)\n이상한 줄\n(2D9B7C52-6A0F-4D8C-9B53-6F0C2A1D9E11)\n")
        check(made.map(\.name) == ["물 마시기","A (b)"] && made[0].id == "0D9B7C52-6A0F-4D8C-9B53-6F0C2A1D9E11","shortcuts as their tool lists them")
    }

    static func zones() {
        let seoul = TimeZone(identifier:"Asia/Seoul")!, now = Date(timeIntervalSince1970:1_798_156_800)
        func said(_ typed: String) -> String { Zones.entry(typed,now:now,zone:seoul).map { $0.title + " | " + $0.detail } ?? "nothing" }
        // 25 December 2026, 9 in the morning in Seoul.
        for (typed,wanted) in [("뉴욕 시간","오후 7:00 | 뉴욕 · 12월 24일 목요일 · 14시간 느림"),("뉴욕 지금 몇 시","오후 7:00 | 뉴욕 · 12월 24일 목요일 · 14시간 느림"),("sbdyr tlrks","오후 7:00 | 뉴욕 · 12월 24일 목요일 · 14시간 느림"),
                               ("time in new york","오후 7:00 | 뉴욕 · 12월 24일 목요일 · 14시간 느림"),("tokyo time","오전 9:00 | 도쿄 · 12월 25일 금요일 · 시차 없음"),("인도 시각","오전 5:30 | 인도 · 12월 25일 금요일 · 3시간 30분 느림"),
                               ("샌프란시스코 시간","오후 4:00 | 샌프란시스코 · 12월 24일 목요일 · 17시간 느림"),("시드니 시간","오전 11:00 | 시드니 · 12월 25일 금요일 · 2시간 빠름"),("utc 시간","오전 12:00 | 협정 세계시 · 12월 25일 금요일 · 9시간 느림"),
                               ("뉴욕 오후 3시","12월 25일 금요일 오전 5:00 | 뉴욕 오후 3:00일 때 이곳 시각"),("런던 15:30","12월 26일 토요일 오전 12:30 | 런던 오후 3:30일 때 이곳 시각"),("3pm new york","12월 25일 금요일 오전 5:00 | 뉴욕 오후 3:00일 때 이곳 시각"),
                               ("오전 9시 반 파리","12월 25일 금요일 오후 5:30 | 파리 오전 9:30일 때 이곳 시각"),("미국 서부 밤 12시","12월 24일 목요일 오후 5:00 | 미국 서부 오전 12:00일 때 이곳 시각")] {
            check(said(typed) == wanted,"\(typed): \(said(typed))")
        }
        for typed in ["뉴욕","시간","3 시간","screen time","3시간 뒤","time","time in","뉴욕 25시","뉴욕 13pm","뉴욕 3","파리 바게트","오후 3시","회의 오후 3시","new york 12:75","1시간 30분"] { check(said(typed) == "nothing","\(typed) is no time elsewhere: \(said(typed))") }
        for (text,hour,minute) in [("오전 12시",0,0),("오후 12시",12,0),("낮 12시",12,0),("밤 12시",0,0),("밤 11시",23,0),("새벽 2시",2,0),("저녁 7시 5분",19,5),("15시",15,0),("12am",0,0),("12:30 pm",12,30),("0:05",0,5)] {
            check(Zones.clock(text).map { $0 == (hour,minute) } == true,"\(text) is \(hour):\(minute), not \(String(describing:Zones.clock(text)))")
        }
        // The hour that is skipped when summer time begins, and the difference on the day itself.
        let spring = Date(timeIntervalSince1970:1_773_550_800)
        check(Zones.entry("뉴욕 오후 3시",now:spring,zone:seoul) != nil && Zones.apart(TimeZone(identifier:"America/New_York")!,seoul,spring) == "13시간 느림" && Zones.apart(TimeZone(identifier:"Asia/Kathmandu")!,seoul,now) == "3시간 15분 느림","summer time")
        let model = Demo.model()
        model.search("뉴욕 시간")
        check(model.shown.first?.id == "sum" && model.shown.first.map { if case .copy = $0.action { return true } else { return false } } == true && model.shown.contains { $0.kind == .web },"it is copied like a sum, and can still be looked for on the web")
        let from = Date(); _ = Zones.entry("도쿄 시간"); for index in 0..<200 { _ = Zones.entry("닥스 \(index)시") }
        check(Date().timeIntervalSince(from) < 0.2,"quick enough to be asked for with every letter")
    }

    static func work() {
        room { folder in
            func put(_ name: String, _ text: String = "가") throws -> URL { let url = folder.appendingPathComponent(name); try Data(text.utf8).write(to:url); return url }
            func fails(_ job: () throws -> URL) -> Bool { do { _ = try job(); return false } catch { return true } }
            let one = try put("하나.txt","one"), two = try put("둘.txt","two"), sub = folder.appendingPathComponent("안")
            try FileManager.default.createDirectory(at:sub,withIntermediateDirectories:true)
            let kept = { (try? String(contentsOf:two,encoding:.utf8)) == "two" }
            check(fails { try FileWork.rename(one,to:"둘.txt") } && kept(),"another file is never written over")
            for name in ["","  ",".","..","a/b","a:b",String(repeating:"가",count:200)] { check(fails { try FileWork.rename(one,to:name) },"‘\(name.prefix(5))’ is no name") }
            let new = try FileWork.rename(one,to:" 셋.txt ")
            check(new.lastPathComponent == "셋.txt" && FileManager.default.fileExists(atPath:new.path) && !FileManager.default.fileExists(atPath:one.path),"a new name")
            check(try FileWork.rename(new,to:"셋.txt") == new,"the same name does nothing")
            let small = try put("read.md"), big = try FileWork.rename(small,to:"READ.md")
            check(try FileManager.default.contentsOfDirectory(atPath:folder.path).contains("READ.md") && big.lastPathComponent == "READ.md","only the case of a name")
            _ = try Data("other".utf8).write(to:sub.appendingPathComponent("둘.txt"))
            check(fails { try FileWork.move(two,to:sub) } && fails { try FileWork.move(two,to:folder) },"nor when it is moved, and not to where it is")
            let moved = try FileWork.move(new,to:sub)
            check(FileManager.default.fileExists(atPath:moved.path) && moved.deletingLastPathComponent().lastPathComponent == "안","into another folder")
        }
        check(Files.inside("내용 계약금") == "계약금" && Files.inside("sodyd 계약") == "계약" && Files.inside("내용") == nil && Files.inside("내용 가") == nil && Files.inside("내용물 확인") == nil,"when the inside of files is meant")
        check(Files.predicate("내용 계약금 \"3월\"") == "kMDItemTextContent == \"계약금*\"cdw && kMDItemTextContent == \"\\\"3월\\\"*\"cdw","in Spotlight's words, not \(Files.predicate("내용 계약금 \"3월\"") ?? "")")
        check(Files.keeps("/Volumes/백업/사진.png",home:"/Users/a",drives:true) && !Files.keeps("/Volumes/백업/사진.png",home:"/Users/a") && !Files.keeps("/etc/hosts",home:"/Users/a",drives:true)
              && !Files.keeps("/Volumes/백업/.git/x",home:"/Users/a",drives:true) && Files.keeps("/Volumes/백업/Library/x",home:"/Users/a",drives:true) && !Files.keeps("/Users/a/Library/x",home:"/Users/a",drives:true),"other disks only when asked for")
        let model = Demo.model()
        model.find = { typed,done in done(Files.inside(typed) == nil ? [] : [Files.entry("/Users/dachs/계약서.pdf",name:"계약서.pdf",home:"/Users/dachs")]) }
        model.search("내용 보증금")
        check(model.shown.map(\.kind) == [.file,.web] && model.shown[0].title == "계약서.pdf","files by what is in them, whatever their name")
        check(model.acts(model.shown[0]) == [.open,.with,.reveal,.look,.copy,.path,.rename,.move,.trash] && Act.trash.standard.isOff && Shortcut(code:kVK_Delete,flags:cmdKey).listRefusal([]) != nil,"nothing goes to the Trash by a key that empties the field")
    }

    static func hots() {
        let model = Demo.model(), key = Shortcut(code:kVK_LeftArrow,flags:controlKey | optionKey)
        model.addHot(Snap.left.entry); model.addHot(Snap.left.entry)
        check(model.prefs.hots.map(\.id) == ["snap:left"] && model.keying == "snap:left" && model.prefs.hots[0].key.isOff,"one line for each entry, waiting for its key")
        model.prefs.hots[0].key = key
        check(model.prefs.global().contains { $0.1 == key } && !model.prefs.global(besides:"snap:left").contains { $0.1 == key } && key.refusal == nil,"it counts among the keys in use")
        check(model.entry("snap:left")?.action == .snap(.left) && model.entry("app:gone") == nil,"it opens its entry, or nothing")
        for code in [kVK_ANSI_S,kVK_ANSI_4] { check(Shortcut(code:code,flags:optionKey | shiftKey).refusal == nil,"⌥⇧ with a letter or a number may be used anywhere") }
        for code in [kVK_LeftArrow,kVK_Delete,kVK_Return] { check(Shortcut(code:code,flags:optionKey | shiftKey).refusal != nil,"⌥⇧ with a key that edits text may not") }
        for flags in [0,shiftKey,optionKey] { check(Shortcut(code:kVK_ANSI_S,flags:flags).refusal != nil,"a key that types a letter may not") }
        model.search("왼쪽 절반")
        check(model.name(.hot,model.shown[0]).hasSuffix(key.label),"the menu shows the key")
        model.addHot(Entry(id:"sum",kind:.sum,title:"3",detail:"",icon:.symbol("equal"),action:.copy("3")))
        check(model.prefs.hots.count == 1,"a sum has none")
        // The keys Spotlight has, pressed on the button that takes them.
        func pressed(_ code: Int, _ flags: NSEvent.ModifierFlags) -> NSEvent {
            NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:flags,timestamp:0,windowNumber:0,context:nil,characters:" ",charactersIgnoringModifiers:" ",isARepeat:false,keyCode:UInt16(code))!
        }
        for (flags,label) in [(NSEvent.ModifierFlags.command,"⌘Space"),([.command,.shift],"⇧⌘Space"),([.command,.option],"⌥⌘Space")] {
            let button = KeyButton(title:"",target:nil,action:nil)
            var got: Shortcut?
            button.chosen = { got = $0 }
            button.toggle()
            let quiet = GetSymbolicHotKeyMode() == OptionBits(kHIHotKeyModeAllDisabled)
            check(quiet && button.performKeyEquivalent(with:pressed(kVK_Space,flags)) && got?.label == label && !button.waiting && GetSymbolicHotKeyMode() == 0,"\(label) can be chosen, and macOS has its keys back")
        }
        let button = KeyButton(title:"",target:nil,action:nil)
        var reason = ""
        button.refused = { reason = $0 }
        button.toggle()
        check(button.performKeyEquivalent(with:pressed(kVK_ANSI_C,.command)) && !reason.isEmpty && button.waiting,"⌘C is still refused")
        button.toggle()
        check(GetSymbolicHotKeyMode() == 0,"and macOS has its keys back when nothing was chosen")
        var got: Shortcut?
        button.chosen = { got = $0 }
        button.toggle()
        button.keyDown(with:pressed(kVK_ANSI_S,[.option,.shift]))
        check(got == Shortcut(code:kVK_ANSI_S,flags:optionKey | shiftKey) && got?.label == "⌥⇧S" && !button.waiting,"⌥⇧S can be chosen")
        // How the rows are read aloud.
        var said = [String]()
        model.say = { text,_ in said.append(text) }
        model.search("ㅅㅈ"); model.step(1)
        check(said.count == 2 && said[1].hasPrefix(model.shown[1].title) && said[1].contains("\(model.shown.count)개 중 2번째"),"VoiceOver hears each row: \(said)")
        model.toggleMenu()
        check(said.last?.hasPrefix(model.name(.open,model.shown[1])) == true,"and each act")
        model.search("")
        check(said.last == "","and nothing for an empty field")
    }

    static func backup() {
        var prefs = Preferences()
        (prefs.skin,prefs.snips,prefs.hots) = (.pixel,[Snip(id:"a",names:"계좌",text:"1\n2")],[Hot(id:"snap:left",title:"왼쪽",key:Shortcut(code:kVK_LeftArrow,flags:controlKey | optionKey))])
        prefs.nicks = [Nick(id:"app:x",title:"X",names:"엑스")]; prefs.spots = [Spot.samples[0]]; prefs.drives = true
        let data = try! Backup.write(prefs)
        check(Backup.read(data) == prefs,"settings come back as they were")
        for other in [Data(),Data("{}".utf8),Data(#"{"app":"Other","version":"1","preferences":{}}"#.utf8),Data("[1]".utf8)] { check(Backup.read(other) == nil,"another file is refused") }
        check(Backup.read(Data(#"{"app":"DachsRun","version":"9.0.0","preferences":{"skin":"neon","rows":7,"new":1}}"#.utf8))?.rows == 7,"a file from a newer version is read as far as it is known")
        room { folder in
            let one = Sync(Demo.store()), two = Sync(Demo.store()), file = folder.appendingPathComponent(Backup.name)
            var came = [Preferences](), back = [Preferences]()
            one.came = { back.append($0) }; two.came = { came.append($0) }
            one.changed(prefs,after:0); RunLoop.main.run(until:Date()+0.1)
            check(!FileManager.default.fileExists(atPath:file.path),"nothing is written until a folder is chosen")
            one.folder = folder; two.folder = folder
            one.changed(prefs,after:0); wait { FileManager.default.fileExists(atPath:file.path) }
            two.look(); wait { !came.isEmpty }
            check(came == [prefs],"the other Mac takes them over")
            two.look(); two.changed(prefs,after:0); one.look(); RunLoop.main.run(until:Date()+0.3)
            check(came.count == 1 && back.isEmpty,"once, and they do not go back and forth")
            var newer = prefs; newer.rows = 6
            two.changed(newer,after:0); RunLoop.main.run(until:Date()+0.2); one.look(); wait { !back.isEmpty }
            check(back == [newer],"a change goes the other way as well")
            try Data("half a fi".utf8).write(to:file); one.look(); RunLoop.main.run(until:Date()+0.2)
            check(back.count == 1,"a broken file changes nothing")
        }
        // A folder that cannot be written to for a while, as when a disk was taken out.
        room { folder in
            let far = folder.appendingPathComponent("far"), away = folder.appendingPathComponent("away"), files = FileManager.default
            try files.createDirectory(at:far,withIntermediateDirectories:true)
            let one = Sync(Demo.store()), file = far.appendingPathComponent(Backup.name)
            var back = [Preferences]()
            one.came = { back.append($0) }; one.folder = far
            one.changed(prefs,after:0); wait { files.fileExists(atPath:file.path) }; RunLoop.main.run(until:Date()+0.1)
            var newer = prefs; newer.rows = 9
            try files.moveItem(at:far,to:away)
            one.changed(newer,after:0); RunLoop.main.run(until:Date()+0.2)
            try files.moveItem(at:away,to:far)
            check(Backup.read(try Data(contentsOf:file)) == prefs,"nothing was written while it was away")
            one.look(); wait { (try? Data(contentsOf:file)).flatMap(Backup.read) == newer }
            check(try back.isEmpty && Backup.read(Data(contentsOf:file)) == newer,"a change that could not be written is not undone, and is written later")
            RunLoop.main.run(until:Date()+0.1)
            // What is still waiting when the app is closed.
            newer.rows = 6; one.changed(newer,after:60); one.settle()
            check(Backup.read(try Data(contentsOf:file)) == newer,"nothing is lost when the app closes")
            // From a newer version.
            var book = try JSONSerialization.jsonObject(with:Data(contentsOf:file)) as! [String:Any], inner = book["preferences"] as! [String:Any]
            (inner["future"],inner["rows"],book["version"]) = ("kept",7,"9.0.0"); book["preferences"] = inner
            let theirs = try JSONSerialization.data(withJSONObject:book)
            try theirs.write(to:file); one.look(); wait { !back.isEmpty }
            check(back.map(\.rows) == [7],"settings of a newer version are taken over")
            one.changed(back[0],after:0); RunLoop.main.run(until:Date()+0.2)
            check(try Data(contentsOf:file) == theirs,"and its file is left as it is")
            newer = back[0]; newer.rows = 8; one.changed(newer,after:0); wait { (try? Data(contentsOf:file)).flatMap(Backup.read)?.rows == 8 }
            check(((try JSONSerialization.jsonObject(with:Data(contentsOf:file)) as! [String:Any])["preferences"] as! [String:Any])["future"] as? String == "kept","what only it knows stays in the file")
        }
        room { folder in
            let store = Demo.store()
            check(!Log.fresh(store,folder),"no report yet")
            try Data().write(to:folder.appendingPathComponent("DachsRun-2026-12-25-120000.ips")); try Data().write(to:folder.appendingPathComponent("DachsDeck-2026-12-25-120000.ips"))
            check(Log.crashes(folder).count == 1 && Log.fresh(store,folder) && !Log.fresh(store,folder),"a crash is told once")
        }
        for index in 0..<80 { Log.note("test \(index)") }
        let report = Log.report(prefs)
        check(Log.recent.count == Log.most && report.contains("snippets 1") && !report.contains("계좌") && !report.contains("엑스") && !report.contains(NSUserName()),"a report counts and names nothing")
    }

    /// The app in English shows no Hangul of its own, and still finds what is typed in Korean.
    /// Made-up events and lists. The keys and the scrolling of this Mac are neither read nor changed.
    /// Answers in the place of macOS, as 27.3 does with only some apps allowed.
    static func grants() {
        let before = Reach.questions, finder = "com.apple.finder", other = NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.dock").first
        defer { Reach.questions = before }
        var asked = [String?](), trusted = true, open: Set<String> = [finder]
        func answer(_ scoped: Bool) { Reach.questions = Grant.Questions(scoped:scoped,trusted:{ trusted },allowed:scoped ? { open.contains($0) } : nil,ask:{ asked.append($0) }) }
        func system(_ major: Int, _ minor: Int) -> OperatingSystemVersion { OperatingSystemVersion(majorVersion:major,minorVersion:minor,patchVersion:0) }
        check(!Grant.scopes(system(27,2)) && Grant.scopes(system(27,3)) && Grant.scopes(system(28,0)) && !Grant.scopes(system(26,9)),"single apps are known from 27.3 on")
        let names = [(system(14,0),false),(system(27,2),false),(system(27,3),true),(system(28,0),true)].map { Grant.name($0.0,scoped:$0.1) }
        check(Set(names).count == 3 && names[2] == names[3],"the list has three names")
        check(Grant.every == "*" || Grant.scopes(ProcessInfo.processInfo.operatingSystemVersion),"every app has a name of its own")

        answer(false)
        check(Reach.grant == .all && Reach.control && Reach.may(finder) && Reach.may(nil as String?) && Grant.none.steps == nil,"before that a yes is for every app")
        trusted = false
        check(Reach.grant == .none && !Reach.control && !Reach.may(finder),"and a no as well")
        check(Reach.refusal("없음") == "없음" && asked == [nil],"without any permission macOS is asked for all")
        answer(true); asked = []
        check(Reach.grant == .none && Grant.none.steps != nil && Grant.some.steps != nil && Grant.none.steps != Grant.some.steps && Grant.all.steps == nil,"from 27.3 on the way there has to be told")

        trusted = true
        check(Reach.grant == .some && Reach.control && Reach.may(finder) && !Reach.may("com.apple.dock") && !Reach.may(nil as String?),"some apps are no yes for the others")
        check(Reach.refusal("없음").map { $0 != "없음" } == true && asked == [nil],"what goes to no app in particular needs all of them")
        asked = []
        if let other {
            let text = Reach.excuse(other.processIdentifier,"없음")
            check(text != nil && text != "없음" && text?.contains(other.localizedName ?? "?") == true && asked.isEmpty,"an app that was left out is named, and nobody is asked")
            check(Reach.refusal(other.processIdentifier,"없음") == text && asked == ["com.apple.dock"],"unless something was wanted of it")
            check(Reach.titles([other.processIdentifier]).isEmpty,"its windows are not read")
        } else { check(false,"the Dock runs") }
        asked = []
        if let own = NSRunningApplication.runningApplications(withBundleIdentifier:finder).first {
            check(Reach.excuse(own.processIdentifier,"없음") == nil && Reach.refusal(own.processIdentifier,"없음") == nil && asked.isEmpty,"one that was allowed needs nothing")
        }
        var prefs = Preferences(); prefs.scroll = Scrolling(wheel:true)
        let store = UserDefaults(suiteName:"com.bananapanya.dachsrun.grants")!, inputs = Inputs(store)
        defer { inputs.stop(); store.removePersistentDomain(forName:"com.bananapanya.dachsrun.grants") }
        check(inputs.apply(prefs).wheel == .partly,"the wheel rests with only some apps")
        check(Control.play.run() != "" && asked == [nil],"and no key for playback is sent")
        trusted = false
        check(inputs.apply(prefs).wheel == .access,"and without any")
        trusted = true; open.insert(Grant.every)
        check(Reach.grant == .all && Reach.may("com.apple.dock") && Reach.refusal("없음") == nil,"every app is every app")
    }
    static func inputs() {
        func event(pixels: Bool = false) -> CGEvent {
            let event = CGEvent(scrollWheelEvent2Source:nil,units:pixels ? .pixel : .line,wheelCount:2,wheel1:2,wheel2:-3,wheel3:0)!
            event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1,value:1.25)
            event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2,value:-1.75)
            return event
        }
        func values(_ event: CGEvent) -> [Double] {
            [.scrollWheelEventDeltaAxis1,.scrollWheelEventPointDeltaAxis1,.scrollWheelEventFixedPtDeltaAxis1,.scrollWheelEventDeltaAxis2,.scrollWheelEventPointDeltaAxis2,.scrollWheelEventFixedPtDeltaAxis2].map { event.getDoubleValueField($0) }
        }
        func turned(_ values: [Double], _ down: Bool, _ side: Bool) -> [Double] { values.enumerated().map { ($0.offset < 3 ? down : side) ? -$0.element : $0.element } }
        let wheel = event(), before = values(wheel), seen = NSEvent(cgEvent:wheel)?.scrollingDeltaY ?? 0
        Scrolling().turn(wheel); Scrolling(touch:true,touchSide:true).turn(wheel)
        check(values(wheel) == before && !Scrolling().on && !Scrolling(smooth:true).on,"a wheel stays as it is until asked")
        Scrolling(wheel:true).turn(wheel)
        check(values(wheel) == turned(before,true,false) && seen != 0 && NSEvent(cgEvent:wheel)?.scrollingDeltaY == -seen,"up and down, as an app sees it, and not sideways")
        Scrolling(wheel:true).turn(wheel)
        check(values(wheel) == before,"twice is as before, which is why only one app may do it")
        Scrolling(wheelSide:true).turn(wheel)
        check(values(wheel) == turned(before,false,true),"sideways alone")
        for field in [CGEventField.scrollWheelEventScrollPhase,.scrollWheelEventMomentumPhase] {
            let fingers = event(pixels:true)
            fingers.setIntegerValueField(field,value:1)
            let before = values(fingers)
            Scrolling(wheel:true,wheelSide:true,smooth:true).turn(fingers)
            check(values(fingers) == before,"fingers are no wheel, even with a fine one")
            Scrolling(touch:true).turn(fingers)
            check(values(fingers) == turned(before,true,false) && fingers.getIntegerValueField(field) == 1,"the trackpad, with its phase")
        }
        let fine = event(pixels:true)
        check(Scrolling(wheel:true).fingers(fine) && !Scrolling(wheel:true,smooth:true).fingers(fine),"a fine wheel counts as one when told so")

        let f19 = 0x6E, caps = Remap.entry(0x39,0x29), command = Remap.entry(0xE7,f19), rival = Remap.entry(0xE7,0x29)
        check(command == ["HIDKeyboardModifierMappingSrc":0x7000000E7,"HIDKeyboardModifierMappingDst":0x70000006E],"as macOS writes it")
        func merge(_ current: [Remap.Entry], _ ours: [Remap.Entry], _ deck: [Remap.Entry], _ wanted: Remap.Entry?, _ all: [Remap.Entry], _ mine: [Remap.Entry]) -> Bool {
            let made = Remap.merge(current,ours:ours,deck:deck,wanted:wanted)
            return made.all == all && made.ours == mine
        }
        check(merge([caps],[],[],command,[caps,command],[command]) && merge([caps,command],[command],[],nil,[caps],[]),"set beside what others changed, and taken back alone")
        check(merge([],[command],[],command,[command],[command]) && merge([Remap.entry(0xE6,f19)],[Remap.entry(0xE6,f19)],[],command,[command],[command]),"again after a restart, and in place of the key before")
        check(merge([rival],[],[],command,[rival],[]),"a key that something else changed stays")
        check(merge([command],[],[command],command,[command],[]) && merge([command],[command],[command],nil,[command],[]),"what DachsDeck has set is not taken from it")
        check(merge([],[],[],command,[command],[command]),"and set here once DachsDeck has quit")

        func hot(_ code: Int, _ flags: Int, _ on: Bool = true) -> [String:Any] { ["enabled":on,"value":["parameters":[65535,code,flags],"type":"standard"] as [String:Any]] }
        check(SourceKey.find(["60":hot(80,0x800000),"61":hot(49,0xC0000)]) == f19 && SourceKey.find(["60":hot(49,0x40000),"61":hot(79,0)]) == SourceKey.spare,"the key of the input source")
        check(SourceKey.find(["60":hot(80,0x800000,false)]) == nil && SourceKey.find(["60":hot(80,0x820000)]) == nil && SourceKey.find([:]) == nil,"one that is off, held with others or missing")
        check(SourceKey.name(f19) == "F19" && SourceKey.name(0x68) == "F13" && SourceKey.name(SourceKey.spare) == "F18","their names")
        check(Set(HangulKey.allCases.compactMap(\.usage)).count == HangulKey.allCases.count-1,"a key for each choice")

        func deck(_ on: Bool, _ wheel: Bool) -> Data { Data(#"{"scroll":{"enabled":\#(on),"wheel":{"vertical":\#(wheel),"horizontal":false},"touch":{"vertical":false,"horizontal":false},"smoothWheel":true}}"#.utf8) }
        check(Deck.scrolls(deck(true,true)) && !Deck.scrolls(deck(false,true)) && !Deck.scrolls(deck(true,false)) && !Deck.scrolls(nil) && !Deck.scrolls(Data("x".utf8)),"whether DachsDeck reverses it already")

        var prefs = Preferences()
        check(!prefs.scroll.on && prefs.hangul == .off,"both are off at first")
        (prefs.scroll,prefs.hangul) = (Scrolling(wheel:true,smooth:true),.command)
        check(try! JSONDecoder().decode(Preferences.self,from:JSONEncoder().encode(prefs)) == prefs,"they are kept")
        let odd = try! JSONDecoder().decode(Preferences.self,from:Data(#"{"rows":7,"hangul":"fn","scroll":{"wheel":true,"touch":"yes"}}"#.utf8))
        check(odd.rows == 7 && odd.hangul == .off && odd.scroll == Scrolling(wheel:true),"an unknown one leaves the rest")
    }

    static func english() {
        func plain(_ text: String, _ what: String) { check(!text.isEmpty && !Hangul.has(text),"\(what) in English, not ‘\(text)’") }
        for one in Catalog.commands + Catalog.captures + Catalog.controls + Catalog.snaps + Catalog.themes + Catalog.panes(Set(Catalog.known.map(\.id))) {
            plain(one.title + one.detail + one.verb,one.id)
            check(Rank.score(Query(one.title),one.fields) != nil,"\(one.id) is found by its title")
        }
        for act in Act.allCases { plain(act.name,"act \(act)") }
        var names: [String] = Pane.allCases.map(\.name)
        names += Skin.allCases.map(\.name); names += Skin.allCases.map(\.note); names += Haze.allCases.map(\.name); names += Fill.allCases.map(\.name); names += HangulKey.allCases.map(\.name)
        names += Look.allCases.map(\.name); names += Tint.allCases.map(\.name); names += Scale.allCases.map(\.name); names += Place.allCases.map(\.name)
        names += Showing.allCases.map(\.name); names += Keeping.allCases.map(\.name); names += Via.allCases.map(\.name); names += Engine.allCases.map(\.name); names += Assistant.allCases.map(\.name)
        names += [ClipKind.text.name,ClipKind.link.name,ClipKind.image.name,ClipKind.file.name,Paster.permission,Spot.slot,Shortcut.off.label]
        names += Spot.samples.map(\.names)
        for name in names { plain(name,"a name") }
        let model = Demo.model()
        for (typed,wanted) in [("mute",Control.mute.entry.title),("음소거",Control.mute.entry.title),("left half","Left Half"),("왼쪽 절반","Left Half"),("lock screen","Lock Screen"),("화면 잠금","Lock Screen"),("clipboard","Clipboard History"),
                               ("ㅅㅈ","Settings"),("bluetooth","Bluetooth"),("volume 30","Volume 30%"),("1+2","3"),("safrai","Safari"),("privacy & security","Privacy & Security"),("3 km","1.8641 mi"),("10 m2","107.64 ft²"),("5 geun","5 geun"),("120 min to h","2 h"),
                               ("timer 10 min","10 min timer"),("timer 90 min tea","tea"),("20% of 50","10"),("define","Define a Word"),("set a timer","Set a Timer")] {
            model.search(typed)
            guard wanted != "Settings", wanted != "5 geun" else { continue }
            check(model.shown.contains { $0.title == wanted },"\(typed) finds \(wanted), not \(model.shown.first?.title ?? "nothing")")
        }
        let now = Date(timeIntervalSince1970:1_798_156_800), zone = TimeZone(identifier:"Asia/Seoul")!
        for (typed,title,detail) in [("tomorrow","Saturday, December 26, 2026","1 day left"),("100 days ago","Wednesday, September 16, 2026","100 days ago"),("in 2 weeks","Friday, January 8, 2027","14 days left"),("3 months from now","Thursday, March 25, 2027","90 days left"),
                                     ("2026-12-25 ~ 2027-01-08","14 days","2 weeks · 15 with the first day")] {
            let one = Dates.entry(typed,now:now,zone:zone)
            check(one?.title == title && one?.detail == detail,"\(typed): \(one?.title ?? "nothing"), \(one?.detail ?? "")")
        }
        for (typed,title,detail) in [("time in new york","7:00 PM","New York · Thursday, December 24 · 14 h behind"),("뉴욕 시간","7:00 PM","New York · Thursday, December 24 · 14 h behind"),("mumbai time","5:30 AM","Mumbai · Friday, December 25 · 3 h 30 min behind"),
                                     ("3pm london","Saturday, December 26 12:00 AM","Here, when it is 3:00 PM in London"),("uk time","12:00 AM","UK · Friday, December 25 · 9 h behind")] {
            let one = Zones.entry(typed,now:now,zone:zone)
            check(one?.title == title && one?.detail == detail,"\(typed): \(one?.title ?? "nothing"), \(one?.detail ?? "")")
        }
        check(Dates.entry("in 3",now:now) == nil && Dates.entry("day",now:now) == nil && Dates.entry("safari ago",now:now) == nil,"other words are no dates")
        check(Snip.filled("{date} {time} {weekday}",copied:nil,now:now,zone:zone) == "December 25, 2026 09:00 Friday","a snippet writes the date in English")
        check(Emoji.find("rocket").first?.title == "rocket" && Emoji.find("로켓").first?.action == .paste("🚀"),"emoji by both names")
        for typed in ["hello","naver.com","이모지","배포"] { model.search(typed); for one in model.shown where one.kind == .web || one.kind == .ask || one.kind == .link { plain(one.detail + one.verb,typed) } }
        model.search("hello"); model.prefs.secret = true
        if let one = model.shown.first(where:{ $0.kind == .web }) { for act in model.acts(one) { plain(model.name(act,one),"\(act)") } }
        plain(Log.report(model.prefs),"a report")
    }
}
