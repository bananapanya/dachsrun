import AppKit
import IOKit
import IOKit.hid
import IOKit.hidsystem
import SwiftUI
import os

/// Which way each device scrolls, against what macOS is set to. Taken over from DachsDeck.
struct Scrolling: Codable, Equatable {
    var wheel = false, wheelSide = false
    var touch = false, touchSide = false
    /// A fine wheel looks like a trackpad to macOS.
    var smooth = false
    var on: Bool { wheel || wheelSide || touch || touchSide }
    init(wheel: Bool = false, wheelSide: Bool = false, touch: Bool = false, touchSide: Bool = false, smooth: Bool = false) {
        (self.wheel,self.wheelSide,self.touch,self.touchSide,self.smooth) = (wheel,wheelSide,touch,touchSide,smooth)
    }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy:CodingKeys.self)
        func value(_ key: CodingKeys) -> Bool { (try? box.decodeIfPresent(Bool.self,forKey:key)) ?? false }
        self.init(wheel:value(.wheel),wheelSide:value(.wheelSide),touch:value(.touch),touchSide:value(.touchSide),smooth:value(.smooth))
    }

    /// Pixels alone do not tell a device. A phase or a momentum belongs to fingers.
    func fingers(_ event: CGEvent) -> Bool {
        if event.getIntegerValueField(.scrollWheelEventScrollPhase) != 0 || event.getIntegerValueField(.scrollWheelEventMomentumPhase) != 0 { return true }
        return event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0 && !smooth
    }
    /// Changes the event itself. No second one is ever sent.
    func turn(_ event: CGEvent) {
        guard on, event.type == .scrollWheel else { return }
        let fingers = fingers(event)
        func reverse(_ line: CGEventField, _ point: CGEventField, _ fixed: CGEventField, _ raw: CGEventField, _ fast: CGEventField) {
            // Apps read different ones of these. All are read first, since setting one changes others.
            let lines = event.getIntegerValueField(line), points = event.getIntegerValueField(point)
            let part = event.getDoubleValueField(fixed), hard = event.getDoubleValueField(raw), speed = event.getDoubleValueField(fast)
            event.setIntegerValueField(line,value:0 &- lines)
            event.setIntegerValueField(point,value:0 &- points)
            event.setDoubleValueField(fixed,value:-part)
            if hard != 0 { event.setDoubleValueField(raw,value:-hard) }
            if speed != 0 { event.setDoubleValueField(fast,value:-speed) }
        }
        if fingers ? touch : wheel {
            reverse(.scrollWheelEventDeltaAxis1,.scrollWheelEventPointDeltaAxis1,.scrollWheelEventFixedPtDeltaAxis1,.scrollWheelEventRawDeltaAxis1,.scrollWheelEventAcceleratedDeltaAxis1)
        }
        if fingers ? touchSide : wheelSide {
            reverse(.scrollWheelEventDeltaAxis2,.scrollWheelEventPointDeltaAxis2,.scrollWheelEventFixedPtDeltaAxis2,.scrollWheelEventRawDeltaAxis2,.scrollWheelEventAcceleratedDeltaAxis2)
        }
    }
}

/// Stands between the devices and the apps while a direction is reversed. On a thread of its own: every scroll on the Mac waits for it,
/// and the main thread is at times busy with the windows of other apps.
final class Wheel {
    private let rule = OSAllocatedUnfairLock(initialState:Scrolling())
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private static let loop: CFRunLoop = {
        let ready = DispatchSemaphore(value:0)
        var loop: CFRunLoop!
        let thread = Thread {
            loop = CFRunLoopGetCurrent()
            // Without anything to wait for, the loop would end at once.
            RunLoop.current.add(NSMachPort(),forMode:.common)
            ready.signal()
            while true { CFRunLoopRun() }
        }
        thread.name = "DachsRun.wheel"
        thread.qualityOfService = .userInteractive
        thread.start()
        ready.wait()
        return loop
    }()
    var active: Bool { tap.map { CGEvent.tapIsEnabled(tap:$0) } ?? false }

    /// False when macOS does not let it.
    func start(_ scrolling: Scrolling) -> Bool {
        rule.withLock { $0 = scrolling }
        if active { return true }
        stop()
        guard let port = CGEvent.tapCreate(tap:.cgSessionEventTap,place:.headInsertEventTap,options:.defaultTap,eventsOfInterest:CGEventMask(1) << CGEventType.scrollWheel.rawValue,callback:{ _,type,event,pointer in
            guard let pointer else { return Unmanaged.passUnretained(event) }
            let wheel = Unmanaged<Wheel>.fromOpaque(pointer).takeUnretainedValue()
            if type == .scrollWheel { wheel.rule.withLock { $0 }.turn(event) }
            else if type == .tapDisabledByTimeout { DispatchQueue.main.async { if let tap = wheel.tap { CGEvent.tapEnable(tap:tap,enable:true) } } }
            return Unmanaged.passUnretained(event)
        },userInfo:Unmanaged.passUnretained(self).toOpaque()) else { return false }
        guard let source = CFMachPortCreateRunLoopSource(nil,port,0) else { CFMachPortInvalidate(port); return false }
        (tap,self.source) = (port,source)
        CFRunLoopAddSource(Self.loop,source,.commonModes)
        CFRunLoopWakeUp(Self.loop)
        CGEvent.tapEnable(tap:port,enable:true)
        return active
    }
    func stop() {
        if let tap { CGEvent.tapEnable(tap:tap,enable:false); CFMachPortInvalidate(tap) }
        if let source { CFRunLoopRemoveSource(Self.loop,source,.commonModes) }
        (tap,source) = (nil,nil)
    }
}

/// The key that switches between Hangul and English.
enum HangulKey: String, Codable, CaseIterable {
    case off, command, option, caps
    var name: String {
        switch self {
        case .off: return t("사용 안 함","Off")
        case .command: return t("오른쪽 ⌘","Right ⌘")
        case .option: return t("오른쪽 ⌥","Right ⌥")
        case .caps: return "Caps Lock"
        }
    }
    /// As USB keyboards number the keys, which is what macOS remaps.
    var usage: Int? {
        switch self {
        case .off: return nil
        case .command: return 0xE7
        case .option: return 0xE6
        case .caps: return 0x39
        }
    }
}

/// The key macOS itself switches the input source with. It is only read.
enum SourceKey {
    /// Stands in until macOS has one, so that pressing the chosen key in System Settings sets it.
    static let spare = 0x6D
    static func current() -> Int? {
        let domain = "com.apple.symbolichotkeys" as CFString
        CFPreferencesAppSynchronize(domain)
        return find(CFPreferencesCopyAppValue("AppleSymbolicHotKeys" as CFString,domain) as? [String:Any] ?? [:])
    }
    /// Only F13 to F20 pressed alone can stand in for one key. 60 is the previous source and 61 the next one.
    static func find(_ keys: [String:Any]) -> Int? {
        let functions = [105:0x68,107:0x69,113:0x6A,106:0x6B,64:0x6C,79:0x6D,80:0x6E,90:0x6F]
        for id in ["60","61"] {
            guard let entry = keys[id] as? [String:Any], (entry["enabled"] as? NSNumber)?.boolValue == true, let value = entry["value"] as? [String:Any],
                  let numbers = (value["parameters"] as? [NSNumber])?.map(\.intValue), numbers.count == 3, numbers[2] & 0x1E0000 == 0, let usage = functions[numbers[1]] else { continue }
            return usage
        }
        return nil
    }
    static func name(_ usage: Int) -> String { "F\(usage-0x5B)" }
}

/// DachsDeck does both of these too, and may be running beside this app.
enum Deck {
    static let id = "com.bananapanya.dachsdeck"
    static var running: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier:id).isEmpty }
    private static var store: UserDefaults? { UserDefaults(suiteName:id) }
    /// Whether it reverses scrolling. Reversed twice, everything would go the old way.
    static func scrolls(_ data: Data?) -> Bool {
        guard let data, let book = (try? JSONSerialization.jsonObject(with:data)) as? [String:Any], let scroll = book["scroll"] as? [String:Any], scroll["enabled"] as? Bool == true else { return false }
        return ["wheel","touch"].contains { (scroll[$0] as? [String:Any])?.values.contains { $0 as? Bool == true } == true }
    }
    static var scrolls: Bool { running && scrolls(store?.data(forKey:"preferences.v2")) }
    /// The keys it has changed and takes back when it quits.
    static var keys: [Remap.Entry] { running ? store?.array(forKey:"remap.applied") as? [Remap.Entry] ?? [] : [] }
}

/// Has macOS take one key for another. That stays until the Mac restarts, even without this app, so what was set is written down first
/// and taken back when quitting or, after a crash, by the next start.
final class Remap {
    typealias Entry = [String:Int]
    private static let property = "UserKeyMapping" as CFString, record = "remapped"
    static let from = "HIDKeyboardModifierMappingSrc", to = "HIDKeyboardModifierMappingDst"
    private let store: UserDefaults
    private lazy var client = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault)
    private var port: IONotificationPortRef?
    private var arrivals: io_iterator_t = 0
    private var wanted: Entry?
    init(_ store: UserDefaults) { self.store = store }
    deinit { unwatch() }

    static func entry(_ from: Int, _ to: Int) -> Entry { [Self.from:0x7_0000_0000 | from,Self.to:0x7_0000_0000 | to] }
    /// What macOS should have, and which of it is this app's to take back. A key that something else has changed stays as it is.
    static func merge(_ current: [Entry], ours: [Entry], deck: [Entry], wanted: Entry?) -> (all: [Entry], ours: [Entry]) {
        let others = current.filter { !ours.contains($0) || deck.contains($0) }
        guard let wanted, !others.contains(where:{ $0[from] == wanted[from] }) else { return (others,[]) }
        return (others + [wanted],[wanted])
    }
    static var karabiner: Bool {
        // Its settings window alone changes no key.
        let workers: Set = ["org.pqrs.Karabiner-Core-Service","org.pqrs.Karabiner-Console-User-Server","org.pqrs.Karabiner-Menu","org.pqrs.Karabiner-NotificationWindow"]
        return NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier.map(workers.contains) ?? false }
    }
    private func read() -> [Entry] {
        (IOHIDEventSystemClientCopyProperty(client,Self.property) as? [[String:Any]] ?? []).map { $0.compactMapValues { ($0 as? NSNumber)?.intValue } }
    }
    /// False when the key does something else in the end.
    @discardableResult
    func set(_ entry: Entry?, force: Bool = false) -> Bool {
        let ours = store.array(forKey:Self.record) as? [Entry] ?? []
        wanted = entry
        guard entry != nil || !ours.isEmpty else { unwatch(); return true }
        let current = read(), next = Self.merge(current,ours:ours,deck:Deck.keys,wanted:entry)
        if force || Set(next.all) != Set(current) {
            store.set(ours + next.ours.filter { !ours.contains($0) },forKey:Self.record)
            _ = IOHIDEventSystemClientSetProperty(client,Self.property,next.all as CFArray)
        }
        let result = read()
        // When macOS refused, the old note stays so that a later attempt can still clean up.
        if Set(result) == Set(next.all) { if next.ours.isEmpty { store.removeObject(forKey:Self.record) } else { store.set(next.ours,forKey:Self.record) } }
        if entry == nil { unwatch() } else { watch() }
        return entry.map(result.contains) ?? true
    }

    /// A keyboard that is connected later starts without the change.
    private func watch() {
        guard port == nil, let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        self.port = port
        IONotificationPortSetDispatchQueue(port,.main)
        let match = IOServiceMatching(kIOHIDDeviceKey) as NSMutableDictionary
        match[kIOHIDDeviceUsagePageKey] = kHIDPage_GenericDesktop
        match[kIOHIDDeviceUsageKey] = kHIDUsage_GD_Keyboard
        let status = IOServiceAddMatchingNotification(port,kIOFirstMatchNotification,match,{ pointer,iterator in
            Remap.drain(iterator)
            guard let pointer else { return }
            Unmanaged<Remap>.fromOpaque(pointer).takeUnretainedValue().arrived()
        },Unmanaged.passUnretained(self).toOpaque(),&arrivals)
        if status == KERN_SUCCESS { Self.drain(arrivals) } else { unwatch() }
    }
    private func unwatch() {
        if arrivals != 0 { IOObjectRelease(arrivals); arrivals = 0 }
        if let port { IONotificationPortDestroy(port) }
        port = nil
    }
    private static func drain(_ iterator: io_iterator_t) { while case let device = IOIteratorNext(iterator), device != 0 { IOObjectRelease(device) } }
    private func arrived() {
        // macOS picks up a new keyboard a moment after its driver does.
        DispatchQueue.main.asyncAfter(deadline:.now()+1) { [weak self] in if let self, let wanted = self.wanted { self.set(wanted,force:true) } }
    }
}

/// How the two are doing, for the settings.
struct InputState: Equatable {
    enum Wheel { case off, on, access, partly, deck, failed }
    enum Hangul { case off, on, setup, karabiner, taken }
    var wheel = Wheel.off, hangul = Hangul.off
    /// The key macOS switches the input source with.
    var source: String?
}

/// Reverses scrolling and changes the Hangul key as the settings have it.
final class Inputs {
    private let wheel = Wheel(), remap: Remap
    init(_ store: UserDefaults) { remap = Remap(store) }
    /// May be called at any time. It changes only what is not yet as it should be.
    func apply(_ prefs: Preferences) -> InputState {
        var state = InputState()
        if !prefs.scroll.on { wheel.stop() }
        // It stands between the devices and every app, so some of them are not enough.
        else if Reach.grant != .all { wheel.stop(); state.wheel = Reach.control ? .partly : .access }
        else if Deck.scrolls { wheel.stop(); state.wheel = .deck }
        else { state.wheel = wheel.start(prefs.scroll) ? .on : .failed }
        guard let usage = prefs.hangul.usage else { remap.set(nil); return state }
        if Remap.karabiner { remap.set(nil); state.hangul = .karabiner; return state }
        let source = SourceKey.current()
        state.source = source.map(SourceKey.name)
        state.hangul = !remap.set(Remap.entry(usage,source ?? SourceKey.spare)) ? .taken : source == nil ? .setup : .on
        return state
    }
    func stop() { wheel.stop(); remap.set(nil) }
}

struct InputSettings: View {
    @ObservedObject var model: RunModel
    var body: some View {
        Section(t("스크롤 방향 뒤집기","Reverse Scrolling")) {
            Toggle(t("마우스 휠","Mouse wheel"),isOn:$model.prefs.scroll.wheel)
            Toggle(t("마우스 휠 가로","Mouse wheel, sideways"),isOn:$model.prefs.scroll.wheelSide)
            Toggle(t("트랙패드","Trackpad"),isOn:$model.prefs.scroll.touch)
            Toggle(t("트랙패드 가로","Trackpad, sideways"),isOn:$model.prefs.scroll.touchSide)
            VStack(alignment:.leading,spacing:4) {
                Toggle(t("고해상도 휠도 마우스로 처리","Treat a high-resolution wheel as a mouse"),isOn:$model.prefs.scroll.smooth).disabled(!model.prefs.scroll.on)
                note(t("마우스 휠을 켰는데 방향이 그대로면 켜세요. Magic Mouse는 트랙패드로 칩니다.","Turn this on when the wheel still goes the old way. A Magic Mouse counts as a trackpad."))
            }
            if [.access,.partly].contains(model.inputs.wheel) { LabeledContent(t("방향을 바꾸는 권한","Permission to change the direction")) { GrantState(grant:model.inputs.wheel == .partly ? .some : .none) } }
            note(wheelNote,warns:[.access,.partly,.deck,.failed].contains(model.inputs.wheel))
        }
        Section(t("한영 전환 키","Hangul Key")) {
            Picker(t("한영 전환 키","Hangul Key"),selection:$model.prefs.hangul) { ForEach(HangulKey.allCases,id:\.self) { Text($0.name).tag($0) } }
            if model.inputs.hangul == .setup {
                LabeledContent(t("macOS에 한 번 지정","Set once in macOS")) {
                    Button(t("키보드 설정 열기…","Open Keyboard Settings…")) { if let url = URL(string:"x-apple.systempreferences:com.apple.Keyboard-Settings.extension") { NSWorkspace.shared.open(url) } }
                }
            }
            note(hangulNote,warns:[.setup,.karabiner,.taken].contains(model.inputs.hangul))
        }
    }
    private func note(_ text: String, warns: Bool = false) -> some View {
        Text(text).font(.system(size:11)).foregroundStyle(warns ? Color.orange : .secondary).fixedSize(horizontal:false,vertical:true)
    }
    private var wheelNote: String {
        switch model.inputs.wheel {
        case .off, .on: return t("시스템 설정의 ‘자연스러운 스크롤’과 반대로 움직입니다. 마우스와 트랙패드를 따로 정할 수 있습니다.","Scrolls against what “Natural scrolling” in System Settings says. The mouse and the trackpad can differ.")
        case .access: return t("시스템 설정의 ‘\(Paster.permission)’에서 DachsRun을 허용하면 바뀝니다.","It starts once DachsRun is allowed under “\(Paster.permission)” in System Settings.")
        case .partly: return t("일부 앱만 허용되어 있어 쉬고 있습니다. 스크롤은 모든 앱을 거치므로 DachsRun에 모든 앱을 허용해야 합니다.","This rests because only some apps are allowed. Scrolling passes every app, so DachsRun needs all of them.")
        case .deck: return t("DachsDeck이 스크롤 방향을 바꾸고 있어 쉬고 있습니다. DachsDeck의 스크롤 설정을 끄거나 DachsDeck을 종료하면 여기 설정을 씁니다.","DachsDeck is already changing the direction, so this rests. Turn it off in DachsDeck or quit DachsDeck to use it here.")
        case .failed: return t("스크롤을 연결하지 못해 방향이 그대로입니다. DachsRun을 종료하고 다시 열어 보세요.","Scrolling could not be reached, so the direction is unchanged. Quit DachsRun and open it again.")
        }
    }
    private var hangulNote: String {
        let key = model.prefs.hangul.name
        switch model.inputs.hangul {
        case .off: return t("키 하나로 한글과 영문을 바꿉니다. 연결된 모든 키보드에 적용합니다.","Switches between Hangul and English with one key, on every keyboard.")
        case .on: return t("\(key)를 누르면 macOS의 입력 소스 단축키(\(model.inputs.source ?? ""))로 바꿉니다. 이 키의 원래 기능은 쓸 수 없습니다. DachsRun을 종료하면 원래대로 돌아갑니다.","\(key) acts as the input source shortcut of macOS (\(model.inputs.source ?? "")) and no longer does what it did. It is itself again when DachsRun quits.")
        case .setup: return t("키보드 설정 › 키보드 단축키 › 입력 소스에서 ‘이전 입력 소스 선택’의 키를 두 번 클릭하고 \(key)를 누르세요. 한 번만 하면 됩니다.","In Keyboard Settings › Keyboard Shortcuts › Input Sources, double-click the keys of “Select the previous input source” and press \(key). This is needed only once.")
        case .karabiner: return t("Karabiner-Elements가 실행 중이라 쉬고 있습니다. 종료하면 바로 켜집니다.","Karabiner-Elements is running, so this rests. It starts when that quits.")
        case .taken: return t("다른 앱이 이 키를 이미 다른 키로 바꿔 두었습니다. 그 앱에서 끄거나 다른 키를 고르세요.","Another app has already changed this key. Turn it off there, or choose another.")
        }
    }
}
