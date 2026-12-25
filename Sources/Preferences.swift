import AppKit
import ServiceManagement

/// Light or dark, whatever the Mac is set to.
enum Look: String, Codable, CaseIterable {
    case system, light, dark
    var name: String {
        switch self {
        case .system: return "시스템 설정대로"
        case .light: return "밝게"
        case .dark: return "어둡게"
        }
    }
    var appearance: NSAppearance? { self == .system ? nil : NSAppearance(named:self == .dark ? .darkAqua : .aqua) }
}

/// The colour of the chosen row and of what is marked.
enum Tint: String, Codable, CaseIterable {
    case system, blue, purple, pink, red, orange, green, graphite
    var name: String {
        switch self {
        case .system: return "시스템 설정대로"
        case .blue: return "파랑"
        case .purple: return "보라"
        case .pink: return "분홍"
        case .red: return "빨강"
        case .orange: return "주황"
        case .green: return "초록"
        case .graphite: return "회색"
        }
    }
    var color: NSColor? {
        switch self {
        case .system: return nil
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
        case .small: return "작게"
        case .usual: return "보통"
        case .large: return "크게"
        case .larger: return "아주 크게"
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
    var name: String { self == .top ? "위쪽" : "가운데" }
}

/// The looks that every window reads. Set from the settings when they change.
enum Theme {
    static var tint = Tint.system
    static var scale = Scale.usual
    static func use(_ prefs: Preferences) { (tint,scale) = (prefs.tint,prefs.scale) }
    /// A measure of the search window, in whole points.
    static func sized(_ value: CGFloat) -> CGFloat { (value*scale.factor).rounded() }
}

struct Preferences: Codable, Equatable {
    /// How many rows the search shows at most. Each has a number from ⌘1 to ⌘9.
    static let rows = 6...9
    var key = Shortcut.standard
    /// Opens the spread of windows.
    var windows = Shortcut.windows
    /// How that shows them.
    var showing = Showing.list
    var look = Look.system
    var tint = Tint.system
    var scale = Scale.usual
    var place = Place.top
    var rows = 8
    var engine = Engine.google
    /// Put what is opened often further up.
    var learns = true
    /// Look for files and folders as well.
    var files = true
    /// The browser that opens addresses, by bundle identifier. Empty leaves it to macOS.
    var browser = ""
    /// Open them in a private window.
    var secret = false
    /// Offer to put what was typed to an assistant.
    var asks = true
    var assistant = Assistant.chatgpt
    var via = Via.app
    /// Only the keys that differ from the usual ones, by the name of what they do.
    var keys = [String:Shortcut]()
    var autoUpdate = false
    /// Keep what is copied. Off until it is asked for.
    var clips = false
    /// Opens what was copied. Taken only while that is kept.
    var clipKey = Shortcut.clips
    /// How long a copy stays. 0 keeps it until there are too many.
    var clipDays = 30
    init() {}
    /// Field by field, so that one unknown value does not reset the rest.
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy:CodingKeys.self)
        func value<T:Decodable>(_ key: CodingKeys, _ fallback: T) -> T { (try? box.decodeIfPresent(T.self,forKey:key)) ?? fallback }
        key = value(.key,key)
        windows = value(.windows,windows)
        showing = value(.showing,showing)
        look = value(.look,look)
        tint = value(.tint,tint)
        scale = value(.scale,scale)
        place = value(.place,place)
        rows = min(Self.rows.upperBound,max(Self.rows.lowerBound,value(.rows,rows)))
        engine = value(.engine,engine)
        learns = value(.learns,learns)
        files = value(.files,files)
        browser = value(.browser,browser)
        secret = value(.secret,secret)
        asks = value(.asks,asks)
        assistant = value(.assistant,assistant)
        via = value(.via,via)
        keys = value(.keys,keys)
        autoUpdate = value(.autoUpdate,autoUpdate)
        clips = value(.clips,clips)
        clipKey = value(.clipKey,clipKey)
        clipDays = value(.clipDays,clipDays)
    }
    func key(_ act: Act) -> Shortcut { keys[act.rawValue] ?? act.standard }
    mutating func set(_ act: Act, _ key: Shortcut) { keys[act.rawValue] = key == act.standard ? nil : key }
    /// The keys in use besides the one for this act, with their names. No two may be the same.
    func taken(besides act: Act) -> [(String,Shortcut)] {
        [("검색",key),("열린 창 보기",windows),("클립보드 기록",clipKey)] + Act.editable.filter { $0 != act }.map { ($0.name,key($0)) }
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
        case .requiresApproval: return "시스템 설정의 로그인 항목에서 허용하세요."
        case .notFound: return "응용 프로그램 폴더로 옮겨 다시 여세요."
        default: return ""
        }
    }
    static func set(_ on: Bool) -> String {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            return note
        } catch { return "변경 실패 · " + error.localizedDescription }
    }
}
