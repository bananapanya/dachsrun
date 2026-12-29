import AppKit
import Carbon.HIToolbox

/// What can be done with a row, or with the list. Every one but opening has a key that can be changed.
enum Act: String, CaseIterable {
    case open, fold, reveal, look, copy, path, with, rename, move, trash, secret, other, left, right, full, shut, quit, nick, hot, unlearn, menu, settings
    /// ↩ opens, and → and ← unfold and fold.
    static let editable = allCases.filter { ![.open,.fold].contains($0) }
    /// As many as one row can have at most: a file, or an app that is open, has several windows and is opened often.
    static let most = 9

    var name: String {
        switch self {
        case .open: return t("열기","Open")
        case .fold: return t("창 펼치기","Show Windows")
        case .reveal: return t("Finder에서 보기","Show in Finder")
        case .look: return t("훑어보기","Quick Look")
        case .copy: return t("복사","Copy")
        case .path: return t("경로 복사","Copy Path")
        case .with: return t("다른 앱으로 열기…","Open With…")
        case .rename: return t("이름 바꾸기…","Rename…")
        case .move: return t("폴더로 옮기기…","Move to Folder…")
        case .trash: return t("휴지통에 넣기","Move to Trash")
        case .secret: return t("시크릿 창에서 열기","Open in a Private Window")
        case .other: return t("앱과 웹 바꿔 열기","Switch Between App and Web")
        case .left: return t("왼쪽 절반에 놓기","Place on the Left Half")
        case .right: return t("오른쪽 절반에 놓기","Place on the Right Half")
        case .full: return t("화면에 꽉 차게 놓기","Fill the Screen")
        case .shut: return t("창 닫기","Close Window")
        case .quit: return t("앱 종료","Quit App")
        case .nick: return t("별명 짓기","Add Alias")
        case .hot: return t("전역 단축키 정하기","Set a Global Hotkey")
        case .unlearn: return t("자주 여는 항목에서 빼기","Forget How Often I Open This")
        case .menu: return t("동작 메뉴","Actions Menu")
        case .settings: return t("설정","Settings")
        }
    }
    var symbol: String {
        switch self {
        case .open: return "return"
        case .fold: return "macwindow.on.rectangle"
        case .reveal: return "folder"
        case .look: return "eye"
        case .copy: return "doc.on.doc"
        case .path: return "link"
        case .with: return "arrow.up.forward.app"
        case .rename: return "pencil"
        case .move: return "folder.badge.plus"
        case .trash: return "trash"
        case .secret: return "eye.slash"
        case .other: return "arrow.left.arrow.right"
        case .left: return Snap.left.symbol
        case .right: return Snap.right.symbol
        case .full: return Snap.full.symbol
        case .shut: return "xmark.square"
        case .quit: return "xmark.circle"
        case .nick: return "character.cursor.ibeam"
        case .hot: return "command"
        case .unlearn: return "clock.arrow.circlepath"
        case .menu: return "ellipsis.circle"
        case .settings: return "gearshape"
        }
    }
    /// Other words for it, by which it is found among the acts.
    var others: [String] {
        switch self {
        case .reveal: return ["파인더","위치","폴더 열기","Reveal"]
        case .look: return ["미리보기","Preview"]
        case .trash: return ["삭제","지우기","Delete"]
        case .move: return ["이동"]
        case .rename: return ["이름 변경"]
        case .left: return ["왼쪽으로","Left Half"]
        case .right: return ["오른쪽으로","Right Half"]
        case .full: return ["최대화","전체","Maximize"]
        case .quit: return ["끄기","Quit"]
        case .hot: return ["핫키","Shortcut"]
        case .unlearn: return ["기록 지우기","잊기","Remove"]
        default: return []
        }
    }
    /// Where a window is put, for the acts that put it somewhere.
    var snap: Snap? { [.left:Snap.left,.right:.right,.full:.full][self] }
    /// The keys other apps use for the same thing: Finder and Spotlight for the first four, Raycast for ⌘K.
    var standard: Shortcut {
        switch self {
        case .open: return Shortcut(code:kVK_Return,flags:0)
        case .reveal: return Shortcut(code:kVK_Return,flags:cmdKey)
        case .look: return Shortcut(code:kVK_ANSI_Y,flags:cmdKey)
        case .copy: return Shortcut(code:kVK_ANSI_C,flags:cmdKey)
        case .path: return Shortcut(code:kVK_ANSI_C,flags:cmdKey | optionKey)
        // Next to ⇧⌘N, which opens such a window in the browsers themselves.
        case .secret: return Shortcut(code:kVK_Return,flags:cmdKey | shiftKey)
        case .other: return Shortcut(code:kVK_Return,flags:cmdKey | optionKey)
        // Finder's ⌘⌫ for the Trash empties the search field here.
        case .fold, .with, .rename, .move, .trash, .left, .right, .full, .shut, .quit, .nick, .hot, .unlearn: return .off
        case .menu: return Shortcut(code:kVK_ANSI_K,flags:cmdKey)
        case .settings: return Shortcut(code:kVK_ANSI_Comma,flags:cmdKey)
        }
    }
}

extension Entry {
    /// The file behind the row, for Finder and a quick look.
    var file: URL? {
        switch action {
        case .app(let url), .file(let url): return url
        default: return nil
        }
    }
    /// What ↩ does, in a word.
    var verb: String {
        switch action {
        case .copy: return t("결과 복사","Copy Result")
        case .power, .update, .leave, .snap, .control, .capture, .script, .shortcut: return t("실행","Run")
        case .volume: return t("바꾸기","Set")
        case .paste: return t("붙여넣기","Paste")
        case .word: return t("사전에서 보기","Open in Dictionary")
        case .alarm: return t("시작","Start")
        case .unset: return t("끄기","Turn Off")
        case .ask: return t("묻기","Ask")
        case .skin, .look: return t("바꾸기","Switch")
        case .tab: return t("탭으로 이동","Go to Tab")
        case .window: return t("창으로 이동","Go to Window")
        default: return kind == .web ? t("검색","Search") : t("열기","Open")
        }
    }
    /// What ⌘C puts on the clipboard, when the row is no file.
    var text: String? {
        switch action {
        case .copy(let text), .paste(let text): return text
        case .word(_,let text): return text.isEmpty ? nil : text
        case .open(let url): return kind == .link || kind == .spot ? url.absoluteString : nil
        default: return nil
        }
    }
    /// Every act that makes sense here, the one for ↩ first. A private window only where the browser has one, the other of app and web only where both are.
    func acts(running: Bool = false, hides: Bool = false, both: Bool = false, folds: Bool = false) -> [Act] {
        switch action {
        // Nothing but going there can be done with a window on a desktop that is not shown.
        case .window(let window): return [.open] + (window.away.isEmpty ? [.left,.right,.full,.shut] : [])
        case .app: return [.open] + (folds ? [.fold] : []) + [.reveal,.copy,.path,.nick,.hot] + (running ? [.quit] : [])
        case .file: return [.open,.with,.reveal,.look,.copy,.path,.rename,.move,.trash]
        case .open: return [.open] + (hides ? [.secret] : []) + (kind == .link || kind == .spot ? [.copy,.nick] : []) + (kind == .spot ? [.hot] : [])
        case .paste: return [.open,.copy] + (kind == .snip ? [.nick,.hot] : [])
        case .word(_,let text): return [.open] + (text.isEmpty ? [] : [.copy])
        case .ask: return [.open] + (both ? [.other] : []) + (hides ? [.secret] : [])
        default: return [.open] + (nameable ? [.nick,.hot] : [])
        }
    }
}

extension Shortcut {
    private static let digits = [kVK_ANSI_1,kVK_ANSI_2,kVK_ANSI_3,kVK_ANSI_4,kVK_ANSI_5,kVK_ANSI_6,kVK_ANSI_7,kVK_ANSI_8,kVK_ANSI_9]
    /// True for the key as it was pressed in the list. Both ↩ keys count as one.
    func matches(_ code: Int, _ pressed: NSEvent.ModifierFlags) -> Bool {
        !isOff && Shortcut(code:code == kVK_ANSI_KeypadEnter ? kVK_Return : code,pressed) == self
    }
    /// Why this key should not act on the list, or nil when it may. The others are the keys already in use, with their names.
    func listRefusal(_ others: [(String,Shortcut)]) -> String? {
        if isOff { return nil }
        if let same = others.first(where:{ $0.1 == self }) { return t("‘\(same.0)’에 쓰는 키입니다. 다른 키를 고르세요.","“\(same.0)” uses this key. Choose another.") }
        if isFunction { return nil }
        // Without one of these the key would type a letter into the search.
        if flags & (cmdKey | controlKey) == 0 { return t("⌘나 ⌃와 함께 누르세요.","Press it together with ⌘ or ⌃.") }
        if flags == cmdKey, Self.digits.contains(code) { return t("⌘와 숫자는 번호로 열 때 씁니다.","⌘ with a number opens the row with that number.") }
        if flags == cmdKey && [kVK_ANSI_A,kVK_ANSI_V,kVK_ANSI_X,kVK_ANSI_Z,kVK_Delete].contains(code) || flags == cmdKey | shiftKey && code == kVK_ANSI_Z {
            return t("입력란에서 글을 고칠 때 쓰는 키입니다.","This key edits text in the search field.")
        }
        if flags == controlKey && [kVK_ANSI_N,kVK_ANSI_P].contains(code) || flags == cmdKey && [kVK_UpArrow,kVK_DownArrow].contains(code) { return t("목록에서 고를 때 쓰는 키입니다.","This key moves through the list.") }
        return nil
    }
}
