import AppKit

/// One text that a search compares.
struct Field {
    let units: [UInt16]
    /// Where words begin: after a space or a mark, and at a capital inside a word, as in DachsRun.
    let starts: [Int]
    init(_ text: String) {
        var units = [UInt16](), starts = [Int](), fresh = true, small = false
        for c in text.precomposedStringWithCanonicalMapping {
            guard c.isLetter || c.isNumber else {
                fresh = true
                units += Search.normalize(String(c))
                continue
            }
            if fresh || (small && c.isUppercase) { starts.append(units.count) }
            units += Search.normalize(String(c))
            (fresh,small) = (false,c.isLowercase)
        }
        self.units = units
        self.starts = starts
    }
    var initials: [UInt16] { starts.map { units[$0] } }
}

struct Entry: Identifiable {
    enum Kind { case app, pane, sum, link, web, ask, command, file, spot, tab, window, snip, emoji, script, word, alarm }
    enum Icon { case file(String), symbol(String), text(String), color(NSColor) }
    enum Action: Equatable { case app(URL), pane(String), copy(String), open(URL), ask(Assistant,String), windows, clips, file(URL), power(Power), settings, update, leave, looks, skin(Skin), look(Look), tab(Tab), window(Win), snap(Snap),
                                  control(Control), capture(Capture), volume(Int), paste(String), type(String), script(URL,String), shortcut(String), scripts, welcome, report,
                                  word(String,String), alarm(Bell.Wanted), unset(String) }
    let id: String
    let kind: Kind
    let title: String
    let detail: String
    let icon: Icon
    let action: Action
    /// The title first, then other names.
    var fields = [Field]()
    /// Names the user gave it, as they are compared. Typed whole, one of these comes before everything else.
    var own = [[UInt16]]()
    /// The app this window is listed under, by the identifier of its row.
    var under: String?
    /// How a word is said, beside the word itself.
    var note = ""

    static func app(_ name: String, _ others: [String], bundle: String, url: URL) -> Entry {
        let names = [name] + others.filter { $0 != name }
        return Entry(id:"app:"+bundle,kind:.app,title:name,detail:t("앱","App"),icon:.file(url.path),action:.app(url),fields:names.map(Field.init))
    }
}

/// Installed apps and System Settings, read from the usual folders. Nothing is written to disk.
enum Catalog {
    static func scan() -> [Entry] { commands + captures + controls + snaps + themes + apps() + panes(installed()) + Scripts.entries() + Shortcuts.entries() }
    static let controls = Control.offered.map(\.entry)
    static let captures = Capture.allCases.map(\.entry)
    /// Moves the window that was in use when the search opened.
    static let snaps = Snap.allCases.map(\.entry)
    static let windows = Entry(id:"command:windows",kind:.command,title:t("열린 창 보기","Open Windows"),detail:"DachsRun",icon:.symbol("rectangle.3.group"),action:.windows,
                               fields:(Tongue.both("열린 창 보기","Open Windows") + ["창 펼쳐 보기","데스크탑별 창","windows"]).map(Field.init))
    /// What DachsRun and the Mac do themselves. 설정 alone is left to System Settings.
    static let clips = Entry(id:"command:clips",kind:.command,title:t("클립보드 기록","Clipboard History"),detail:"DachsRun",icon:.symbol("doc.on.clipboard"),action:.clips,
                             fields:(Tongue.both("클립보드 기록","Clipboard History") + ["클립보드","복사한 것","붙여넣기 기록","paste"]).map(Field.init))
    static let commands: [Entry] = [windows,clips,Words.command,Bell.command,Emoji.command,Scripts.command] + Power.allCases.map(\.entry) + [
        Entry(id:"command:welcome",kind:.command,title:t("처음 안내 보기","Show Welcome"),detail:"DachsRun",icon:.symbol("sparkles.rectangle.stack"),action:.welcome,
              fields:(Tongue.both("처음 안내 보기","Show Welcome") + ["사용법","닥스런 도움말","Help"]).map(Field.init)),
        Entry(id:"command:report",kind:.command,title:t("문제 신고","Report a Problem"),detail:"DachsRun",icon:.symbol("exclamationmark.bubble"),action:.report,
              fields:(Tongue.both("문제 신고","Report a Problem") + ["닥스런 오류 신고"]).map(Field.init)),
        Entry(id:"command:settings",kind:.command,title:t("DachsRun 설정","DachsRun Settings"),detail:"DachsRun",icon:.symbol("gearshape"),action:.settings,
              fields:(Tongue.both("DachsRun 설정","DachsRun Settings") + ["닥스런 설정","환경설정","Settings","Preferences"]).map(Field.init)),
        Entry(id:"command:update",kind:.command,title:t("업데이트 확인","Check for Updates"),detail:"DachsRun",icon:.symbol("arrow.triangle.2.circlepath"),action:.update,
              fields:(Tongue.both("업데이트 확인","Check for Updates") + ["DachsRun 업데이트","닥스런 업데이트","새 버전","DachsRun Update"]).map(Field.init)),
        Entry(id:"command:leave",kind:.command,title:t("DachsRun 종료","Quit DachsRun"),detail:"DachsRun",icon:.symbol("xmark.circle"),action:.leave,
              fields:(Tongue.both("DachsRun 종료","Quit DachsRun") + ["닥스런 종료","DachsRun Quit"]).map(Field.init)),
    ]

    /// Changes the look without the settings. The first one opens them.
    static let themes: [Entry] = [Entry(id:"command:looks",kind:.command,title:t("테마 고르기","Choose a Theme"),detail:"DachsRun",icon:.symbol("paintpalette"),action:.looks,
                                        fields:(Tongue.both("테마 고르기","Choose a Theme") + ["테마","색 바꾸기","Themes"]).map(Field.init))]
        + Skin.allCases.map { Entry(id:"theme:"+$0.rawValue,kind:.command,title:$0.name + t(" 테마"," Theme"),detail:t("DachsRun 테마","DachsRun theme"),icon:.symbol($0.symbol),action:.skin($0),
                                    fields:[$0.name + t(" 테마"," Theme"),t("테마 ","Theme ") + $0.name,$0.rawValue + " theme"].map(Field.init)) }
        + Look.allCases.map { Entry(id:"look:"+$0.rawValue,kind:.command,title:$0 == .system ? t("자동 밝기","Auto Appearance") : $0.name + t(" 테마"," Theme"),detail:t("DachsRun 테마","DachsRun theme"),icon:.symbol($0.symbol),action:.look($0),
                                    fields:[$0.name + t(" 테마"," Theme"),$0.name + t(" 밝기"," Appearance"),t("테마 ","Theme ") + $0.name,$0.rawValue + " theme"].map(Field.init)) }

    static func apps() -> [Entry] {
        let files = FileManager.default
        // /Applications/Safari.app is a hidden link, so read the folder it points to as well.
        var folders = ["/Applications","/System/Applications","/System/Applications/Utilities","/System/Cryptexes/App/System/Applications",
                       "/System/Library/CoreServices/Applications",NSHomeDirectory()+"/Applications"].map { URL(fileURLWithPath:$0,isDirectory:true) }
        var found = [Entry](), bundles = Set([Bundle.main.bundleIdentifier ?? ""]), inner = Set<URL>()
        func add(_ url: URL) {
            guard let info = Bundle(url:url)?.infoDictionary, let bundle = info["CFBundleIdentifier"] as? String, bundles.insert(bundle).inserted else { return }
            let file = url.deletingPathExtension().lastPathComponent
            var name = files.displayName(atPath:url.path)
            if name.hasSuffix(".app") { name.removeLast(4) }
            var others = [file]
            for key in ["CFBundleName","CFBundleDisplayName"] { if let other = info[key] as? String, !others.contains(other) { others.append(other) } }
            found.append(.app(name,others + names(bundle,others),bundle:bundle,url:url))
        }
        add(URL(fileURLWithPath:"/System/Library/CoreServices/Finder.app"))
        while !folders.isEmpty {
            let folder = folders.removeFirst()
            for url in (try? files.contentsOfDirectory(at:folder,includingPropertiesForKeys:[.isDirectoryKey],options:.skipsHiddenFiles)) ?? [] {
                if url.pathExtension == "app" { add(url); continue }
                // Suites such as Adobe or Setapp keep their apps one folder down.
                if !inner.contains(folder), (try? url.resourceValues(forKeys:[.isDirectoryKey]).isDirectory) == true { inner.insert(url); folders.append(url) }
            }
        }
        return found
    }

    /// What an app is called besides what it is named, by its identifier or by one of its own names.
    static func names(_ bundle: String, _ own: [String]) -> [String] {
        (spoken[bundle] ?? []) + own.flatMap { called[$0.lowercased()] ?? [] }
    }
    /// By name, for apps that come from more than one place or whose identifier differs between versions.
    static let called: [String:[String]] = [
        "kakaotalk":["카카오톡","카톡"],"slack":["슬랙","스랙"],"line":["라인"],"whale":["웨일","네이버 웨일"],"naver whale":["웨일","네이버 웨일"],"visual studio code":["vscode"],"cursor":["커서"],"windsurf":["윈드서프"],"zed":["제드"],
        "sublime text":["서브라임"],"android studio":["안드로이드 스튜디오"],"pycharm":["파이참"],"webstorm":["웹스톰"],"datagrip":["데이터그립"],"dbeaver":["디비버"],"tableplus":["테이블플러스"],
        "sourcetree":["소스트리"],"github desktop":["깃허브 데스크탑"],"fork":["포크"],"insomnia":["인섬니아"],"orbstack":["오브스택"],"warp":["워프"],"ghostty":["고스티"],
        "zoom.us":["줌"],"microsoft teams":["팀즈"],"microsoft onenote":["원노트"],"onedrive":["원드라이브"],"dropbox":["드롭박스"],"google drive":["구글 드라이브"],"evernote":["에버노트"],
        "todoist":["투두이스트"],"things":["띵스"],"linear":["리니어"],"trello":["트렐로"],"asana":["아사나"],"canva":["캔바"],"sketch":["스케치"],"blender":["블렌더"],"framer":["프레이머"],
        "adobe acrobat":["아크로뱃"],"adobe acrobat reader":["아크로뱃 리더"],"adobe premiere pro":["프리미어"],"adobe after effects":["애프터 이펙트","애펙"],"adobe lightroom":["라이트룸"],"adobe indesign":["인디자인"],
        "final cut pro":["파이널 컷"],"logic pro":["로직"],"garageband":["개러지밴드"],"imovie":["아이무비"],"keynote":["키노트"],"pages":["페이지스"],"numbers":["넘버스"],
        "davinci resolve":["다빈치 리졸브"],"obs":["오비에스"],"vlc":["브이엘씨"],"iina":["이나"],"steam":["스팀"],"whatsapp":["왓츠앱"],"signal":["시그널"],"messenger":["메신저"],"skype":["스카이프"],
        "1password":["원패스워드"],"bitwarden":["비트워든"],"alfred":["알프레드"],"rectangle":["렉탱글"],"magnet":["마그넷"],"bettertouchtool":["베터터치툴"],"cleanmymac":["클린마이맥"],"parallels desktop":["패러렐즈"],
        "chatgpt":["챗지피티","지피티"],"codex":["코덱스"],"perplexity":["퍼플렉시티"],"gemini":["제미나이"],"finder":["파인더"],"xcode":["엑스코드"],"testflight":["테스트플라이트"],
    ]
    /// How Korean speakers say and type the names of apps that are only written in Latin letters.
    static let spoken: [String:[String]] = [
        "com.apple.Safari":["사파리"],"com.apple.AppStore":["앱스토어","앱 스토어"],"com.apple.finder":["파인더"],"com.apple.TV":["애플 티비"],"com.apple.Siri":["시리"],
        "com.google.Chrome":["크롬","구글 크롬"],"com.microsoft.edgemac":["엣지"],"org.mozilla.firefox":["파이어폭스"],"com.brave.Browser":["브레이브"],
        "company.thebrowser.Browser":["아크"],"com.tinyspeck.slackmacgap":["슬랙","스랙"],"notion.id":["노션"],"com.figma.Desktop":["피그마"],
        "com.microsoft.VSCode":["브이에스코드","비주얼 스튜디오 코드"],"com.todesktop.230313mzl4w4u92":["커서"],"com.apple.dt.Xcode":["엑스코드"],
        "com.jetbrains.intellij":["인텔리제이"],"com.hnc.Discord":["디스코드"],"us.zoom.xos":["줌"],"com.microsoft.teams2":["팀즈"],
        "com.microsoft.Word":["워드"],"com.microsoft.Excel":["엑셀"],"com.microsoft.Powerpoint":["파워포인트","피피티"],"com.microsoft.Outlook":["아웃룩"],
        "com.adobe.Photoshop":["포토샵"],"com.adobe.illustrator":["일러스트레이터"],"com.docker.docker":["도커"],"ru.keepcoder.Telegram":["텔레그램"],
        "com.spotify.client":["스포티파이"],"com.postmanlabs.mac":["포스트맨"],"com.googlecode.iterm2":["아이텀"],"md.obsidian":["옵시디언"],
        "com.anthropic.claudefordesktop":["클로드"],"com.openai.chat":["챗지피티"],"com.raycast.macos":["레이캐스트"],"com.apple.FaceTime":["페이스타임"],
        "com.bananapanya.dachsdeck":["닥스덱"],"com.bananapanya.dachshouse":["닥스하우스"],"com.bananapanya.dachsniff":["닥스니프"],
        "com.bananapanya.dachsclip":["닥스클립"],"com.bananapanya.dachsterm":["닥스텀"],
    ]

    // MARK: - System Settings

    struct Pane {
        let id: String, name: String, symbol: String, others: [String]
        /// As System Settings calls it. The English name is the first one without Hangul.
        var title: String { Tongue.english ? ([name] + others).first { !Hangul.has($0) } ?? name : name }
    }
    static let known: [Pane] = [
        Pane(id:"com.apple.wifi-settings-extension",name:"Wi‑Fi",symbol:"wifi",others:["wifi","와이파이","무선 인터넷"]),
        Pane(id:"com.apple.BluetoothSettings",name:"Bluetooth",symbol:"dot.radiowaves.left.and.right",others:["블루투스"]),
        Pane(id:"com.apple.Network-Settings.extension",name:"네트워크",symbol:"network",others:["Network","인터넷"]),
        Pane(id:"com.apple.NetworkExtensionSettingsUI.NESettingsUIExtension",name:"VPN",symbol:"lock.shield",others:["브이피엔"]),
        Pane(id:"com.apple.Battery-Settings.extension",name:"배터리",symbol:"battery.75percent",others:["Battery","전원","절전"]),
        Pane(id:"com.apple.systempreferences.GeneralSettings",name:"일반",symbol:"gear",others:["General"]),
        Pane(id:"com.apple.SystemProfiler.AboutExtension",name:"정보",symbol:"info.circle",others:["About","이 Mac에 관하여"]),
        Pane(id:"com.apple.Software-Update-Settings.extension",name:"소프트웨어 업데이트",symbol:"arrow.down.circle",others:["Software Update"]),
        Pane(id:"com.apple.settings.Storage",name:"저장 공간",symbol:"internaldrive",others:["Storage","용량"]),
        Pane(id:"com.apple.AirDrop-Handoff-Settings.extension",name:"AirDrop 및 연속성",symbol:"airplayaudio",others:["AirDrop & Handoff","에어드롭","Handoff","핸드오프"]),
        Pane(id:"com.apple.LoginItems-Settings.extension",name:"로그인 항목",symbol:"list.bullet",others:["Login Items","시작 프로그램","확장 프로그램"]),
        Pane(id:"com.apple.Localization-Settings.extension",name:"언어 및 지역",symbol:"globe",others:["Language & Region"]),
        Pane(id:"com.apple.Date-Time-Settings.extension",name:"날짜 및 시간",symbol:"clock",others:["Date & Time","시계"]),
        Pane(id:"com.apple.Sharing-Settings.extension",name:"공유",symbol:"person.2",others:["Sharing","화면 공유","파일 공유"]),
        Pane(id:"com.apple.Time-Machine-Settings.extension",name:"Time Machine",symbol:"clock.arrow.circlepath",others:["타임머신","백업"]),
        Pane(id:"com.apple.Startup-Disk-Settings.extension",name:"시동 디스크",symbol:"externaldrive",others:["Startup Disk"]),
        Pane(id:"com.apple.Transfer-Reset-Settings.extension",name:"전송 또는 재설정",symbol:"arrow.counterclockwise",others:["Transfer or Reset","초기화"]),
        Pane(id:"com.apple.Accessibility-Settings.extension",name:"손쉬운 사용",symbol:"accessibility",others:["Accessibility"]),
        Pane(id:"com.apple.Appearance-Settings.extension",name:"화면 모드",symbol:"circle.lefthalf.filled",others:["Appearance","다크 모드","라이트 모드"]),
        Pane(id:"com.apple.ControlCenter-Settings.extension",name:"메뉴 막대",symbol:"menubar.rectangle",others:["Menu Bar","제어 센터","Control Center"]),
        Pane(id:"com.apple.Siri-Settings.extension",name:"Siri",symbol:"mic",others:["시리"]),
        Pane(id:"com.apple.Spotlight-Settings.extension",name:"Spotlight",symbol:"magnifyingglass",others:["스포트라이트"]),
        Pane(id:"com.apple.Desktop-Settings.extension",name:"데스크탑 및 Dock",symbol:"dock.rectangle",others:["Desktop & Dock","독","바탕화면"]),
        Pane(id:"com.apple.Displays-Settings.extension",name:"디스플레이",symbol:"display",others:["Displays","모니터","해상도","밝기"]),
        Pane(id:"com.apple.Wallpaper-Settings.extension",name:"배경화면",symbol:"photo",others:["Wallpaper","화면 보호기"]),
        Pane(id:"com.apple.Notifications-Settings.extension",name:"알림",symbol:"bell",others:["Notifications"]),
        Pane(id:"com.apple.Sound-Settings.extension",name:"사운드",symbol:"speaker.wave.2",others:["Sound","소리","볼륨","마이크"]),
        Pane(id:"com.apple.Focus-Settings.extension",name:"집중 모드",symbol:"moon",others:["Focus","방해금지"]),
        Pane(id:"com.apple.Screen-Time-Settings.extension",name:"스크린 타임",symbol:"hourglass",others:["Screen Time"]),
        Pane(id:"com.apple.Lock-Screen-Settings.extension",name:"잠금 화면",symbol:"lock",others:["Lock Screen","화면 끄기"]),
        Pane(id:"com.apple.settings.PrivacySecurity.extension",name:"개인정보 보호 및 보안",symbol:"hand.raised",others:["Privacy & Security","권한"]),
        Pane(id:"com.apple.Touch-ID-Settings.extension",name:"Touch ID 및 암호",symbol:"touchid",others:["Touch ID & Password","지문","비밀번호","터치 아이디"]),
        Pane(id:"com.apple.Users-Groups-Settings.extension",name:"사용자 및 그룹",symbol:"person.crop.circle",others:["Users & Groups","계정"]),
        Pane(id:"com.apple.Internet-Accounts-Settings.extension",name:"인터넷 계정",symbol:"at",others:["Internet Accounts"]),
        Pane(id:"com.apple.systempreferences.AppleIDSettings",name:"Apple 계정",symbol:"person.crop.circle.badge.checkmark",others:["Apple Account","Apple ID","애플 계정","iCloud","아이클라우드"]),
        Pane(id:"com.apple.Keyboard-Settings.extension",name:"키보드",symbol:"keyboard",others:["Keyboard","입력 소스","한영 전환","키보드 단축키"]),
        Pane(id:"com.apple.Mouse-Settings.extension",name:"마우스",symbol:"computermouse",others:["Mouse","스크롤 방향"]),
        Pane(id:"com.apple.Trackpad-Settings.extension",name:"트랙패드",symbol:"rectangle.and.hand.point.up.left",others:["Trackpad","제스처"]),
        Pane(id:"com.apple.Print-Scan-Settings.extension",name:"프린터 및 스캐너",symbol:"printer",others:["Printers & Scanners","인쇄"]),
    ]
    /// The panes this Mac has. Their identifiers differ between macOS versions, and a wrong one would open the front page.
    static func installed() -> Set<String> {
        let folder = URL(fileURLWithPath:"/System/Library/ExtensionKit/Extensions",isDirectory:true)
        let all = (try? FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil)) ?? []
        return Set(all.compactMap { Bundle(url:$0)?.bundleIdentifier })
    }
    static func panes(_ installed: Set<String>) -> [Entry] {
        known.filter { installed.contains($0.id) }.map { pane in
            Entry(id:"pane:"+pane.id,kind:.pane,title:pane.title,detail:t("시스템 설정","System Settings"),icon:.symbol(pane.symbol),action:.pane(pane.id),
                  fields:([pane.title] + ([pane.name] + pane.others).filter { $0 != pane.title }).map(Field.init))
        }
    }
}

/// Places on the web to look something up. Nothing is sent before one is chosen.
enum Engine: String, Codable, CaseIterable {
    case google, naver, youtube
    var name: String {
        switch self {
        case .google: return "Google"
        case .naver: return t("네이버","Naver")
        case .youtube: return "YouTube"
        }
    }
    func url(_ text: String) -> URL {
        let (base,key): (String,String)
        switch self {
        case .google: (base,key) = ("https://www.google.com/search","q")
        case .naver: (base,key) = ("https://search.naver.com/search.naver","query")
        case .youtube: (base,key) = ("https://www.youtube.com/results","search_query")
        }
        var parts = URLComponents(string:base)!
        parts.queryItems = [URLQueryItem(name:key,value:text)]
        // A plus would arrive as a space.
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of:"+",with:"%2B")
        return parts.url!
    }
    func entry(_ text: String) -> Entry {
        Entry(id:"web:"+rawValue,kind:.web,title:t("‘\(text)’ 검색","Search for “\(text)”"),detail:name,icon:.symbol(self == .youtube ? "play.rectangle" : "magnifyingglass"),action:.open(url(text)))
    }
}

enum Address {
    /// An address typed as it is, with or without https in front.
    static func url(_ text: String) -> URL? {
        let text = text.trimmingCharacters(in:.whitespaces)
        guard text.count <= 2000, !text.contains(where:\.isWhitespace) else { return nil }
        if text.range(of:#"^https?://[^/]+"#,options:[.regularExpression,.caseInsensitive]) != nil { return URL(string:text) }
        if text.range(of:#"^localhost(:\d{1,5})?(/.*)?$"#,options:[.regularExpression,.caseInsensitive]) != nil { return URL(string:"http://"+text) }
        // A router or a machine nearby, which seldom has https.
        if text.range(of:#"^((25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(25[0-5]|2[0-4]\d|1?\d?\d)(:\d{1,5})?([/?#].*)?$"#,options:.regularExpression) != nil { return URL(string:"http://"+text) }
        guard text.range(of:#"^([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,24}(:\d{1,5})?([/?#].*)?$"#,options:[.regularExpression,.caseInsensitive]) != nil else { return nil }
        return URL(string:"https://"+text)
    }
    static func entry(_ text: String) -> Entry? {
        guard let url = url(text) else { return nil }
        return Entry(id:"link",kind:.link,title:url.absoluteString,detail:t("브라우저에서 열기","Open in the browser"),icon:.symbol("safari"),action:.open(url))
    }
}
