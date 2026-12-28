import AppKit
import Carbon.HIToolbox
import SwiftUI

/// What the keys type on the keyboard layout in use. A key code names a place on the keyboard, not a letter.
/// Called on the main thread, like every input source call.
enum Keyboard {
    static func letter(_ code: Int, command: Bool = false) -> String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source,kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let layout = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        var dead: UInt32 = 0, length = 0
        var units = [UniChar](repeating:0,count:4)
        let status = layout.withUnsafeBytes {
            UCKeyTranslate($0.bindMemory(to:UCKeyboardLayout.self).baseAddress,UInt16(code),UInt16(kUCKeyActionDisplay),UInt32(command ? cmdKey >> 8 : 0),
                           UInt32(LMGetKbdType()),OptionBits(1 << kUCKeyTranslateNoDeadKeysBit),&dead,units.count,&length,&units)
        }
        guard status == noErr, length > 0, units[0] > 32, units[0] != 127 else { return nil }
        return String(utf16CodeUnits:units,count:length)
    }
    /// The key that types this letter while ⌘ is down. On Dvorak, ⌘V is not where it is on other keyboards.
    static func code(typing wanted: String) -> Int? {
        (0..<64).first { letter($0,command:true)?.lowercased() == wanted }
    }
}

/// The key that opens the search from any app.
struct Shortcut: Codable, Equatable {
    /// A place on the keyboard. Negative when no key is set.
    var code: Int
    /// Carbon modifiers.
    var flags: Int

    /// ⌥Space. ⌘Space belongs to Spotlight, and ⌃Space changes the input source.
    static let standard = Shortcut(code:kVK_Space,flags:optionKey)
    /// ⇧⌥Space, next to the one for the search.
    static let windows = Shortcut(code:kVK_Space,flags:optionKey | shiftKey)
    /// ⇧⌘V, as clipboard apps have it.
    static let clips = Shortcut(code:kVK_ANSI_V,flags:cmdKey | shiftKey)
    static let off = Shortcut(code:-1,flags:0)
    var isOff: Bool { code < 0 }
    var isFunction: Bool { Self.functions.contains(code) }

    private static let held: [(Int,NSEvent.ModifierFlags,String)] = [(controlKey,.control,"⌃"),(optionKey,.option,"⌥"),(shiftKey,.shift,"⇧"),(cmdKey,.command,"⌘")]
    private static let functions = [kVK_F1,kVK_F2,kVK_F3,kVK_F4,kVK_F5,kVK_F6,kVK_F7,kVK_F8,kVK_F9,kVK_F10,kVK_F11,kVK_F12,kVK_F13,kVK_F14,kVK_F15,
                                    kVK_F16,kVK_F17,kVK_F18,kVK_F19,kVK_F20]
    private static let named: [Int:String] = [kVK_Space:"Space",kVK_Return:"↩",kVK_ANSI_KeypadEnter:"⌤",kVK_Tab:"⇥",kVK_Delete:"⌫",kVK_ForwardDelete:"⌦",
                                              kVK_Escape:"esc",kVK_LeftArrow:"←",kVK_RightArrow:"→",kVK_UpArrow:"↑",kVK_DownArrow:"↓",
                                              kVK_Home:"↖",kVK_End:"↘",kVK_PageUp:"⇞",kVK_PageDown:"⇟"]
    init(code: Int, flags: Int) {
        self.code = code
        self.flags = flags
    }
    init(code: Int, _ pressed: NSEvent.ModifierFlags) {
        self.init(code:code,flags:Self.held.reduce(0) { pressed.contains($1.1) ? $0 | $1.0 : $0 })
    }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy:CodingKeys.self)
        code = min(127,max(-1,try box.decode(Int.self,forKey:.code)))
        flags = try box.decode(Int.self,forKey:.flags) & (controlKey | optionKey | shiftKey | cmdKey)
    }

    static func marks(_ flags: Int) -> String { held.filter { flags & $0.0 != 0 }.map(\.2).joined() }
    static func marks(_ pressed: NSEvent.ModifierFlags) -> String { held.filter { pressed.contains($0.1) }.map(\.2).joined() }
    var label: String {
        guard !isOff else { return t("끔","Off") }
        let key = Self.named[code] ?? Self.functions.firstIndex(of:code).map { "F\($0+1)" } ?? Keyboard.letter(code)?.uppercased() ?? t("키 \(code)","Key \(code)")
        return Self.marks(flags) + key
    }
    /// Why this key should not open the list, or nil when it may.
    var refusal: String? {
        if isOff || Self.functions.contains(code) { return nil }
        let strong = flags & (cmdKey | controlKey | optionKey)
        // ⇧ and ⌥ type letters. ⌥Space only types another space, which nobody misses.
        // ⌘Space is Spotlight's, no app's own, and free once it is turned off there.
        if code == kVK_Space, flags == cmdKey || strong == optionKey { return nil }
        // ⌥⇧ with a letter types a sign that few people use, so it is theirs to give up. With an arrow or ⌫ it selects or deletes words.
        if flags == optionKey | shiftKey, Self.named[code] == nil { return nil }
        if strong == 0 || strong == optionKey { return t("⌘나 ⌃, 또는 ⌥⇧와 함께 누르세요.","Press it together with ⌘, ⌃ or ⌥⇧.") }
        if flags == cmdKey { return t("⌘와 키 하나는 앱마다 쓰는 단축키입니다. ⇧, ⌥, ⌃ 가운데 하나를 더하세요.","Apps use ⌘ with a single key themselves. Add ⇧, ⌥ or ⌃.") }
        return nil
    }
    /// macOS itself uses this key, for a screenshot or Spotlight for example, and gets it first.
    var system: Bool {
        var list: Unmanaged<CFArray>?
        guard !isOff, CopySymbolicHotKeys(&list) == noErr, let keys = list?.takeRetainedValue() as? [[String:Any]] else { return false }
        return keys.contains {
            $0[kHISymbolicHotKeyEnabled as String] as? Bool == true && $0[kHISymbolicHotKeyCode as String] as? Int == code
                && $0[kHISymbolicHotKeyModifiers as String] as? Int == flags
        }
    }
}

final class Hotkey {
    private static let signature: OSType = 0x4452554E
    private var handler: EventHandlerRef?
    private var ref: EventHotKeyRef?
    var pressed: () -> Void = {}
    private let number: UInt32
    /// Each key has its own number, since every handler hears of every key.
    init(_ number: UInt32 = 1) {
        self.number = number
        var kind = EventTypeSpec(eventClass:OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(),{ _,event,pointer in
            guard let event, let pointer else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            guard GetEventParameter(event,EventParamName(kEventParamDirectObject),EventParamType(typeEventHotKeyID),nil,
                                    MemoryLayout<EventHotKeyID>.size,nil,&id) == noErr, id.signature == Hotkey.signature else { return OSStatus(eventNotHandledErr) }
            let key = Unmanaged<Hotkey>.fromOpaque(pointer).takeUnretainedValue()
            guard key.number == id.id else { return OSStatus(eventNotHandledErr) }
            key.pressed()
            return noErr
        },1,&kind,Unmanaged.passUnretained(self).toOpaque(),&handler)
    }
    deinit {
        if let ref { UnregisterEventHotKey(ref) }
        if let handler { RemoveEventHandler(handler) }
    }
    /// Another app holds the key for itself. macOS still lets it be registered here, and it often arrives all the same.
    private(set) var contested = false
    /// False when the key could not be taken.
    func install(_ key: Shortcut) -> Bool {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
        contested = false
        guard !key.isOff else { return true }
        contested = register(key,OptionBits(kEventHotKeyExclusive)) == OSStatus(eventHotKeyExistsErr)
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
        return register(key,0) == noErr
    }
    private func register(_ key: Shortcut, _ options: OptionBits) -> OSStatus {
        RegisterEventHotKey(UInt32(key.code),UInt32(key.flags),EventHotKeyID(signature:Self.signature,id:number),GetApplicationEventTarget(),options,&ref)
    }
}

/// A button that takes the next keys pressed as the shortcut. ⌫ turns the shortcut off and esc leaves it as it was.
final class KeyButton: NSButton {
    var key = Shortcut.off { didSet { show() } }
    var chosen: (Shortcut) -> Void = { _ in }
    var refused: (String) -> Void = { _ in }
    /// Why a key may not be used, or nil when it may. A key that opens the search from anywhere has other rules than one in the list.
    var rule: (Shortcut) -> String? = { $0.refusal }
    /// What the key does, for VoiceOver.
    var name = t("DachsRun 여는 단축키","Hotkey that opens DachsRun")
    /// The old key must not open the list while a new one is being pressed.
    var waits: (Bool) -> Void = { _ in }
    /// While it waits, macOS leaves its own keys alone, so that ⇧⌘Space or ⌥⌘Space arrives here instead of opening something.
    /// It does so only for an app with the Accessibility permission, and only while that app is in front.
    private var quiet: UnsafeMutableRawPointer?
    private(set) var waiting = false {
        didSet {
            guard waiting != oldValue else { return }
            if waiting { quiet = PushSymbolicHotKeyMode(OptionBits(kHIHotKeyModeAllDisabled)) }
            else if let token = quiet { PopSymbolicHotKeyMode(token); quiet = nil }
            waits(waiting)
            show()
        }
    }

    override var acceptsFirstResponder: Bool { true }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self,name:NSWindow.didResignKeyNotification,object:nil)
        if let window { NotificationCenter.default.addObserver(self,selector:#selector(stop),name:NSWindow.didResignKeyNotification,object:window) }
        else { waiting = false }
    }
    override func resignFirstResponder() -> Bool {
        waiting = false
        return super.resignFirstResponder()
    }
    @objc func toggle() {
        waiting.toggle()
        if waiting { window?.makeFirstResponder(self) }
    }
    @objc private func stop() { waiting = false }
    private func show(_ pressed: NSEvent.ModifierFlags = []) {
        title = waiting ? (Shortcut.marks(pressed).isEmpty ? t("키를 누르세요","Press keys") : Shortcut.marks(pressed) + "…") : key.label
        setAccessibilityLabel(name + ", " + title)
    }
    // ⌘ keys come here before the menus see them.
    override func performKeyEquivalent(with event: NSEvent) -> Bool { waiting ? take(event) : super.performKeyEquivalent(with:event) }
    override func keyDown(with event: NSEvent) { if !waiting || !take(event) { super.keyDown(with:event) } }
    override func flagsChanged(with event: NSEvent) {
        if waiting { show(event.modifierFlags) }
        super.flagsChanged(with:event)
    }
    private func take(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown else { return false }
        let made = Shortcut(code:Int(event.keyCode),event.modifierFlags)
        if made.flags == 0, made.code == kVK_Escape { waiting = false; return true }
        if made.flags == 0, made.code == kVK_Delete || made.code == kVK_ForwardDelete {
            waiting = false
            chosen(.off)
            return true
        }
        if let reason = rule(made) { refused(reason); return true }
        waiting = false
        chosen(made)
        return true
    }
}

struct KeyField: NSViewRepresentable {
    @Binding var key: Shortcut
    var refused: (String) -> Void = { _ in }
    var waits: (Bool) -> Void = { _ in }
    var rule: (Shortcut) -> String? = { $0.refusal }
    var name = t("DachsRun 여는 단축키","Hotkey that opens DachsRun")
    /// Waits for the keys as soon as it is there.
    var begins = false
    func makeNSView(context: Context) -> KeyButton {
        let button = KeyButton(title:"",target:nil,action:#selector(KeyButton.toggle))
        button.target = button
        button.bezelStyle = .rounded
        button.toolTip = t("눌러서 바꾸기 · ⌫로 끄기 · esc로 취소","Click to change · ⌫ turns it off · esc cancels")
        button.key = key
        return button
    }
    func updateNSView(_ button: KeyButton, context: Context) {
        button.chosen = { key = $0 }
        button.refused = refused
        button.waits = waits
        button.rule = rule
        if button.name != name { button.name = name; button.key = key }
        if button.key != key { button.key = key }
        if begins { DispatchQueue.main.async { if button.window != nil, !button.waiting { button.toggle() } } }
    }
}
