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
        for one in Catalog.controls + [Emoji.command,Scripts.command] + Catalog.commands { if case .symbol(let name) = one.icon { check(NSImage(systemSymbolName:name,accessibilityDescription:nil) != nil,"symbol \(name)") } }
        for act in Act.allCases { check(NSImage(systemSymbolName:act.symbol,accessibilityDescription:nil) != nil,"symbol \(act.symbol)") }
        // Written back as it is, which nobody hears.
        let volume = Sound.volume
        print("volume:",volume.map { "\(Int(($0*100).rounded()))%" } ?? "none","· muted:",Sound.muted.map(String.init) ?? "none","· dark:",Control.isDark.map(String.init) ?? "unknown","· switches:",Control.offered.map(\.rawValue).joined(separator:", "))
        if let volume, Sound.set(volume) { check(abs((Sound.volume ?? -1)-volume) < 0.02,"the volume stays where it was put") }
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
            check(Tool.run("/bin/sleep",["5"],within:0.2) == nil && Tool.run("/no/such/tool",[]) == nil,"a tool that takes too long is stopped")
        }
        let made = Shortcuts.parse("물 마시기 (0D9B7C52-6A0F-4D8C-9B53-6F0C2A1D9E11)\nA (b) (1D9B7C52-6A0F-4D8C-9B53-6F0C2A1D9E11)\n이상한 줄\n(2D9B7C52-6A0F-4D8C-9B53-6F0C2A1D9E11)\n")
        check(made.map(\.name) == ["물 마시기","A (b)"] && made[0].id == "0D9B7C52-6A0F-4D8C-9B53-6F0C2A1D9E11","shortcuts as their tool lists them")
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
        model.search("왼쪽 절반")
        check(model.name(.hot,model.shown[0]).hasSuffix(key.label),"the menu shows the key")
        model.addHot(Entry(id:"sum",kind:.sum,title:"3",detail:"",icon:.symbol("equal"),action:.copy("3")))
        check(model.prefs.hots.count == 1,"a sum has none")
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
    static func english() {
        func plain(_ text: String, _ what: String) { check(!text.isEmpty && !Hangul.has(text),"\(what) in English, not ‘\(text)’") }
        for one in Catalog.commands + Catalog.controls + Catalog.snaps + Catalog.themes + Catalog.panes(Set(Catalog.known.map(\.id))) {
            plain(one.title + one.detail + one.verb,one.id)
            check(Rank.score(Query(one.title),one.fields) != nil,"\(one.id) is found by its title")
        }
        for act in Act.allCases { plain(act.name,"act \(act)") }
        var names: [String] = Pane.allCases.map(\.name)
        names += Skin.allCases.map(\.name); names += Skin.allCases.map(\.note); names += Haze.allCases.map(\.name)
        names += Look.allCases.map(\.name); names += Tint.allCases.map(\.name); names += Scale.allCases.map(\.name); names += Place.allCases.map(\.name)
        names += Showing.allCases.map(\.name); names += Via.allCases.map(\.name); names += Engine.allCases.map(\.name); names += Assistant.allCases.map(\.name)
        names += [ClipKind.text.name,ClipKind.link.name,ClipKind.image.name,ClipKind.file.name,Paster.permission,Spot.slot,Shortcut.off.label]
        names += Spot.samples.map(\.names)
        for name in names { plain(name,"a name") }
        let model = Demo.model()
        for (typed,wanted) in [("mute",Control.mute.entry.title),("음소거",Control.mute.entry.title),("left half","Left Half"),("왼쪽 절반","Left Half"),("lock screen","Lock Screen"),("화면 잠금","Lock Screen"),("clipboard","Clipboard History"),
                               ("ㅅㅈ","Settings"),("bluetooth","Bluetooth"),("volume 30","Volume 30%"),("1+2","3"),("safrai","Safari"),("privacy & security","Privacy & Security"),("3 km","1.8641 mi"),("10 m2","107.64 ft²"),("5 geun","5 geun"),("120 min to h","2 h")] {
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
        check(Dates.entry("in 3",now:now) == nil && Dates.entry("day",now:now) == nil && Dates.entry("safari ago",now:now) == nil,"other words are no dates")
        check(Snip.filled("{date} {time} {weekday}",copied:nil,now:now,zone:zone) == "December 25, 2026 09:00 Friday","a snippet writes the date in English")
        check(Emoji.find("rocket").first?.title == "rocket" && Emoji.find("로켓").first?.action == .paste("🚀"),"emoji by both names")
        for typed in ["hello","naver.com","이모지","배포"] { model.search(typed); for one in model.shown where one.kind == .web || one.kind == .ask || one.kind == .link { plain(one.detail + one.verb,typed) } }
        model.search("hello"); model.prefs.secret = true
        if let one = model.shown.first(where:{ $0.kind == .web }) { for act in model.acts(one) { plain(model.name(act,one),"\(act)") } }
        plain(Log.report(model.prefs),"a report")
    }
}
