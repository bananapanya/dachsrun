import AppKit

/// Where a picture of the screen goes.
enum Keeping: String, Codable, CaseIterable {
    case clipboard, file
    var name: String { self == .clipboard ? t("클립보드","Clipboard") : t("파일","File") }
}

/// Pictures of the screen, taken by the tool behind the keys of macOS.
enum Capture: String, CaseIterable {
    case area, window, screen, tools

    private var words: (String,String,[String]) {
        switch self {
        case .area: return (t("영역 캡처","Capture Area"),"rectangle.dashed",["영역 캡처","영역 캡쳐","화면 캡처","화면 캡쳐","캡처","캡쳐","화면 찍기","Capture Area","Area Screenshot"])
        // A name that began with 창 would come before 열린 창 보기.
        case .window: return (t("고른 창 캡처","Capture Window"),"macwindow",["고른 창 캡처","고른 창 캡쳐","윈도우 캡처","윈도우 캡쳐","Capture Window","Window Screenshot"])
        case .screen: return (t("전체 화면 캡처","Capture Screen"),"display",["전체 화면 캡처","전체 화면 캡쳐","전체 캡처","전체 캡쳐","Capture Screen","Screen Capture","Full Screenshot"])
        case .tools: return (t("캡처 도구 열기","Open Capture Tools"),"camera.viewfinder",["캡처 도구 열기","캡쳐 도구 열기","캡처 막대","화면 녹화","Open Capture Tools","Record Screen","Screen Recording"])
        }
    }
    var entry: Entry {
        let (name,symbol,others) = words
        return Entry(id:"capture:"+rawValue,kind:.command,title:name,detail:self == .tools ? t("macOS의 캡처 막대","The capture bar of macOS") : t("화면 캡처","Screen capture"),icon:.symbol(symbol),action:.capture(self),
                     fields:([name] + others.filter { $0 != name }).map(Field.init))
    }

    static let tool = "/usr/sbin/screencapture"
    static let app = URL(fileURLWithPath:"/System/Applications/Utilities/Screenshot.app")
    /// What the tool is told. The place is that of the display, counted from the upper left corner of the first one. No file means the clipboard.
    func arguments(_ place: CGRect, _ file: URL?) -> [String] {
        let what: [String]
        switch self {
        // The way it starts is named, since it otherwise starts as it was last used.
        case .area: what = ["-i","-J","selection"]
        case .window: what = ["-i","-J","window"]
        case .screen, .tools: what = ["-R",[place.minX,place.minY,place.width,place.height].map { String(Int($0.rounded())) }.joined(separator:",")]
        }
        return what + (file.map { [$0.path] } ?? ["-c"])
    }
    /// A display's place as the tool counts it, given the height of the first display.
    static func place(_ frame: CGRect, _ height: CGFloat) -> CGRect { CGRect(x:frame.minX,y:height-frame.maxY,width:frame.width,height:frame.height) }

    /// The folder chosen for screenshots in macOS, or the desktop.
    static func folder(_ chosen: String? = CFPreferencesCopyAppValue("location" as CFString,"com.apple.screencapture" as CFString) as? String) -> URL {
        var isFolder = ObjCBool(false)
        if let chosen, !chosen.isEmpty {
            let path = (chosen as NSString).expandingTildeInPath
            if FileManager.default.fileExists(atPath:path,isDirectory:&isFolder), isFolder.boolValue { return URL(fileURLWithPath:path,isDirectory:true) }
        }
        return FileManager.default.urls(for:.desktopDirectory,in:.userDomainMask)[0]
    }
    /// A name that is not in use there.
    static func file(_ folder: URL, _ now: Date = Date(), _ zone: TimeZone = .current) -> URL {
        let clock = DateFormatter()
        clock.locale = Locale(identifier:"en_US_POSIX")
        clock.timeZone = zone
        clock.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let name = t("스크린샷 ","Screenshot ") + clock.string(from:now)
        for count in 1... {
            let url = folder.appendingPathComponent(name + (count == 1 ? "" : " \(count)") + ".png")
            if !FileManager.default.fileExists(atPath:url.path) { return url }
        }
        return folder
    }
    /// What there is to say. The tool ends well even when nothing was saved, so its own words and what it left behind tell. Nil when it was given up with esc.
    static func said(_ made: Tool.Outcome?, _ file: URL?, kept: Bool) -> String? {
        if kept { return file.map { t("‘\(FileManager.default.displayName(atPath:$0.deletingLastPathComponent().path))’ 폴더에 저장했습니다","Saved in “\(FileManager.default.displayName(atPath:$0.deletingLastPathComponent().path))”") } ?? t("화면을 클립보드에 복사했습니다","The picture is on the clipboard") }
        guard let made, made.problem.isEmpty else {
            Log.note("capture \(made?.status ?? -1)")
            return t("화면을 캡처하지 못했습니다","The screen could not be captured")
        }
        return nil
    }
    /// Answers on the main thread, with nil when it was given up.
    func run(_ keeping: Keeping, _ place: CGRect, folder: URL = folder(), board: NSPasteboard = .general, _ done: @escaping (String?) -> Void) {
        let file = keeping == .file ? Self.file(folder) : nil, before = board.changeCount
        DispatchQueue.global(qos:.userInitiated).async {
            let made = Tool.run(Self.tool,arguments(place,file))
            DispatchQueue.main.async { done(Self.said(made,file,kept:file.map { FileManager.default.fileExists(atPath:$0.path) } ?? (board.changeCount != before))) }
        }
    }
}
