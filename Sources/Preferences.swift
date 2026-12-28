import AppKit
import ServiceManagement

/// Light or dark, whatever the Mac is set to.
enum Look: String, Codable, CaseIterable {
    case system, light, dark
    var name: String {
        switch self {
        case .system: return t("자동","Auto")
        case .light: return t("라이트","Light")
        case .dark: return t("다크","Dark")
        }
    }
    var symbol: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max"
        case .dark: return "moon"
        }
    }
    var appearance: NSAppearance? { self == .system ? nil : NSAppearance(named:self == .dark ? .darkAqua : .aqua) }
}

/// The colour of the chosen row and of what is marked: the theme's own, one of these, or any other.
enum Tint: String, Codable, CaseIterable {
    case system, red, orange, yellow, green, teal, blue, indigo, purple, pink, graphite, custom
    var name: String {
        switch self {
        case .system: return t("테마 색","Theme Color")
        case .yellow: return t("노랑","Yellow")
        case .teal: return t("청록","Teal")
        case .indigo: return t("남색","Indigo")
        case .custom: return t("직접 고르기","Custom")
        case .blue: return t("파랑","Blue")
        case .purple: return t("보라","Purple")
        case .pink: return t("분홍","Pink")
        case .red: return t("빨강","Red")
        case .orange: return t("주황","Orange")
        case .green: return t("초록","Green")
        case .graphite: return t("회색","Graphite")
        }
    }
    /// Nil leaves it to the theme. Custom is the colour of one's own, as #RRGGBB.
    func color(_ custom: String) -> NSColor? {
        switch self {
        case .system: return nil
        case .custom: return NSColor(code:custom)
        case .yellow: return .systemYellow
        case .teal: return .systemTeal
        case .indigo: return .systemIndigo
        case .blue: return .systemBlue
        case .purple: return .systemPurple
        case .pink: return .systemPink
        case .red: return .systemRed
        case .orange: return .systemOrange
        case .green: return .systemGreen
        case .graphite: return .systemGray
        }
    }
}

/// How large the search window and its letters are.
enum Scale: String, Codable, CaseIterable {
    case small, usual, large, larger
    var name: String {
        switch self {
        case .small: return t("작게","Small")
        case .usual: return t("보통","Medium")
        case .large: return t("크게","Large")
        case .larger: return t("아주 크게","Extra Large")
        }
    }
    var factor: CGFloat {
        switch self {
        case .small: return 0.9
        case .usual: return 1
        case .large: return 1.15
        case .larger: return 1.3
        }
    }
}

/// Where on the display the search window opens.
enum Place: String, Codable, CaseIterable {
    case top, middle
    var name: String { self == .top ? t("위쪽","Top") : t("가운데","Center") }
}

/// A key that opens one thing from any app, without the search.
struct Hot: Codable, Equatable, Identifiable {
    /// The entry it opens.
    var id: String
    /// What that is called, for when it is gone.
    var title: String
    var key = Shortcut.off
}

struct Preferences: Codable, Equatable {
    /// How many rows the search shows at most. Each has a number from ⌘1 to ⌘9.
    static let rows = 6...9
    static let ownColor = "#E8590C"
    var key = Shortcut.standard
    /// Opens the spread of windows.
    var windows = Shortcut.windows
    /// How that shows them.
    var showing = Showing.list
    var look = Look.system
    var skin = Skin.plain
    /// How clear the glass of the liquid theme is.
    var haze = Haze.usual
    /// The colour behind Tint.custom, as #RRGGBB.
    var custom = Preferences.ownColor
    var tint = Tint.system
    /// Whether the chosen row is tinted or filled.
    var fill = Fill.soft
    var scale = Scale.usual
    var place = Place.top
    var rows = 8
    var engine = Engine.google
    /// Put what is opened often further up.
    var learns = true
    /// Look for files and folders as well.
    var files = true
    /// On other disks too, not only in the home folder.
    var drives = false
    /// Look for tabs of the open browsers as well.
    var tabs = true
    /// List the windows of an open app under it when it has several.
    var unfolds = true
    /// The browser that opens addresses, by bundle identifier. Empty leaves it to macOS.
    var browser = ""
    /// Open them in a private window.
    var secret = false
    /// Offer to put what was typed to an assistant.
    var asks = true
    var assistant = Assistant.chatgpt
    var via = Via.app
    /// Names of one's own for apps, settings and commands, and for places on the web.
    var nicks = [Nick]()
    var spots = [Spot]()
    /// Texts of one's own, pasted by their names.
    var snips = [Snip]()
    /// Keys for single things.
    var hots = [Hot]()
    /// Only the keys that differ from the usual ones, by the name of what they do.
    var keys = [String:Shortcut]()
    var autoUpdate = false
    /// Show the time left of the next timer in the menu bar.
    var countdown = true
    /// Keep what is copied. Off until it is asked for.
    var clips = false
    /// Opens what was copied. Taken only while that is kept.
    var clipKey = Shortcut.clips
    /// How long a copy stays. 0 keeps it until there are too many.
    var clipDays = 30
    /// Where a picture of the screen goes.
    var pictures = Keeping.clipboard
    /// Which way the wheel and the trackpad go.
    var scroll = Scrolling()
    /// The key that switches between Hangul and English.
    var hangul = HangulKey.off
    init() {}
    /// Field by field, so that one unknown value does not reset the rest.
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy:CodingKeys.self)
        func value<T:Decodable>(_ key: CodingKeys, _ fallback: T) -> T { (try? box.decodeIfPresent(T.self,forKey:key)) ?? fallback }
        key = value(.key,key)
        windows = value(.windows,windows)
        showing = value(.showing,showing)
        look = value(.look,look)
        skin = value(.skin,skin)
        haze = value(.haze,haze)
        custom = value(.custom,custom)
        if NSColor(code:custom) == nil { custom = Self.ownColor }
        tint = value(.tint,tint)
        fill = value(.fill,fill)
        scale = value(.scale,scale)
        place = value(.place,place)
        rows = min(Self.rows.upperBound,max(Self.rows.lowerBound,value(.rows,rows)))
        engine = value(.engine,engine)
        learns = value(.learns,learns)
        files = value(.files,files)
        drives = value(.drives,drives)
        tabs = value(.tabs,tabs)
        unfolds = value(.unfolds,unfolds)
        browser = value(.browser,browser)
        secret = value(.secret,secret)
        asks = value(.asks,asks)
        assistant = value(.assistant,assistant)
        via = value(.via,via)
        nicks = value(.nicks,nicks)
        spots = value(.spots,spots)
        snips = value(.snips,snips)
        hots = value(.hots,hots)
        keys = value(.keys,keys)
        autoUpdate = value(.autoUpdate,autoUpdate)
        countdown = value(.countdown,countdown)
        clips = value(.clips,clips)
        clipKey = value(.clipKey,clipKey)
        clipDays = value(.clipDays,clipDays)
        pictures = value(.pictures,pictures)
        scroll = value(.scroll,scroll)
        hangul = value(.hangul,hangul)
    }
    func key(_ act: Act) -> Shortcut { keys[act.rawValue] ?? act.standard }
    mutating func set(_ act: Act, _ key: Shortcut) { keys[act.rawValue] = key == act.standard ? nil : key }
    /// The keys in use besides the one for this act, with their names. No two may be the same.
    func taken(besides act: Act) -> [(String,Shortcut)] { global() + Act.editable.filter { $0 != act }.map { ($0.name,key($0)) } }
    /// The keys that work in every app, with what they open, besides the one for this entry.
    func global(besides id: String? = nil) -> [(String,Shortcut)] {
        [(t("검색","Search"),key),(t("열린 창 보기","Open Windows"),windows),(t("클립보드 기록","Clipboard History"),clipKey)] + hots.filter { $0.id != id }.map { ($0.title,$0.key) }
    }
    static func load(_ store: UserDefaults) -> Preferences {
        store.data(forKey:"preferences").flatMap { try? JSONDecoder().decode(Preferences.self,from:$0) } ?? Preferences()
    }
    func save(_ store: UserDefaults) { store.set(try? JSONEncoder().encode(self),forKey:"preferences") }
}

enum LoginItem {
    static var on: Bool { [.enabled,.requiresApproval].contains(SMAppService.mainApp.status) }
    static var note: String {
        switch SMAppService.mainApp.status {
        case .requiresApproval: return t("시스템 설정의 로그인 항목에서 허용하세요.","Allow it under Login Items in System Settings.")
        case .notFound: return t("응용 프로그램 폴더로 옮겨 다시 여세요.","Move DachsRun to the Applications folder and open it again.")
        default: return ""
        }
    }
    static func set(_ on: Bool) -> String {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            return note
        } catch { return t("변경 실패 · ","Could not be changed · ") + error.localizedDescription }
    }
}
