import AppKit
import Carbon.HIToolbox

/// What can be done with a row, or with the list. Every one but opening has a key that can be changed.
enum Act: String, CaseIterable {
    case open, fold, reveal, look, copy, path, secret, other, left, right, full, shut, quit, nick, menu, settings
    /// ↩ opens, and → and ← unfold and fold.
    static let editable = allCases.filter { ![.open,.fold].contains($0) }

    var name: String {
        switch self {
        case .open: return "열기"
        case .fold: return "창 펼치기"
        case .reveal: return "Finder에서 보기"
        case .look: return "훑어보기"
        case .copy: return "복사"
        case .path: return "경로 복사"
        case .secret: return "시크릿 창에서 열기"
        case .other: return "앱과 웹 바꿔 열기"
        case .left: return "왼쪽 절반에 놓기"
        case .right: return "오른쪽 절반에 놓기"
        case .full: return "화면에 꽉 차게 놓기"
        case .shut: return "창 닫기"
        case .quit: return "앱 종료"
        case .nick: return "별명 짓기"
        case .menu: return "동작 메뉴"
        case .settings: return "설정"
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
        case .secret: return "eye.slash"
        case .other: return "arrow.left.arrow.right"
        case .left: return Snap.left.symbol
        case .right: return Snap.right.symbol
        case .full: return Snap.full.symbol
        case .shut: return "xmark.square"
        case .quit: return "xmark.circle"
        case .nick: return "character.cursor.ibeam"
        case .menu: return "ellipsis.circle"
        case .settings: return "gearshape"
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
        case .fold, .left, .right, .full, .shut, .quit, .nick: return .off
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
        case .copy: return "결과 복사"
        case .power, .update, .leave, .snap: return "실행"
        case .ask: return "묻기"
        case .skin, .look: return "바꾸기"
        case .tab: return "탭으로 이동"
        case .window: return "창으로 이동"
        default: return kind == .web ? "검색" : "열기"
        }
    }
    /// What ⌘C puts on the clipboard, when the row is no file.
    var text: String? {
        switch action {
        case .copy(let text): return text
        case .open(let url): return kind == .link || kind == .spot ? url.absoluteString : nil
        default: return nil
        }
    }
    /// Every act that makes sense here, the one for ↩ first. A private window only where the browser has one, the other of app and web only where both are.
    func acts(running: Bool = false, hides: Bool = false, both: Bool = false, folds: Bool = false) -> [Act] {
        switch action {
        // Nothing but going there can be done with a window on a desktop that is not shown.
        case .window(let window): return [.open] + (window.away.isEmpty ? [.left,.right,.full,.shut] : [])
        case .app: return [.open] + (folds ? [.fold] : []) + [.reveal,.copy,.path,.nick] + (running ? [.quit] : [])
        case .file: return [.open,.reveal,.look,.copy,.path]
        case .open: return [.open] + (hides ? [.secret] : []) + (kind == .link || kind == .spot ? [.copy,.nick] : [])
        case .ask: return [.open] + (both ? [.other] : []) + (hides ? [.secret] : [])
        default: return [.open] + (nameable ? [.nick] : [])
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
        if let same = others.first(where:{ $0.1 == self }) { return "‘\(same.0)’에 쓰는 키입니다. 다른 키를 고르세요." }
        if isFunction { return nil }
        // Without one of these the key would type a letter into the search.
        if flags & (cmdKey | controlKey) == 0 { return "⌘나 ⌃와 함께 누르세요." }
        if flags == cmdKey, Self.digits.contains(code) { return "⌘와 숫자는 번호로 열 때 씁니다." }
        if flags == cmdKey && [kVK_ANSI_A,kVK_ANSI_V,kVK_ANSI_X,kVK_ANSI_Z].contains(code) || flags == cmdKey | shiftKey && code == kVK_ANSI_Z {
            return "입력란에서 글을 고칠 때 쓰는 키입니다."
        }
        if flags == controlKey, [kVK_ANSI_N,kVK_ANSI_P].contains(code) { return "목록에서 고를 때 쓰는 키입니다." }
        return nil
    }
}
