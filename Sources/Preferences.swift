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

struct Preferences: Codable, Equatable {
    var key = Shortcut.standard
    /// Opens the spread of windows.
    var windows = Shortcut.windows
    /// How that shows them.
    var showing = Showing.list
    var look = Look.system
    var engine = Engine.google
    /// Put what is opened often further up.
    var learns = true
    /// Look for files and folders as well.
    var files = true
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
        engine = value(.engine,engine)
        learns = value(.learns,learns)
        files = value(.files,files)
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
