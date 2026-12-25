import AppKit
import AudioToolbox
import CoreAudio
import CoreBluetooth
import CoreWLAN

/// The volume of the output that is in use.
enum Sound {
    private static func address(_ what: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector:what,mScope:scope,mElement:kAudioObjectPropertyElementMain)
    }
    private static var device: AudioObjectID? {
        var place = address(kAudioHardwarePropertyDefaultOutputDevice,kAudioObjectPropertyScopeGlobal), id = AudioObjectID(0), size = UInt32(MemoryLayout<AudioObjectID>.size)
        return AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject),&place,0,nil,&size,&id) == noErr && id != 0 ? id : nil
    }
    private static func read<T>(_ what: AudioObjectPropertySelector, _ empty: T) -> T? {
        guard let device else { return nil }
        var place = address(what), value = empty, size = UInt32(MemoryLayout<T>.size)
        let status = withUnsafeMutablePointer(to:&value) { AudioObjectGetPropertyData(device,&place,0,nil,&size,$0) }
        return status == noErr ? value : nil
    }
    /// A monitor on a cable often has no volume of its own to set.
    private static func write<T>(_ what: AudioObjectPropertySelector, _ value: T) -> Bool {
        guard let device else { return false }
        var place = address(what), value = value, may = DarwinBoolean(false)
        guard AudioObjectIsPropertySettable(device,&place,&may) == noErr, may.boolValue else { return false }
        return withUnsafePointer(to:&value) { AudioObjectSetPropertyData(device,&place,0,nil,UInt32(MemoryLayout<T>.size),$0) } == noErr
    }
    /// From 0 to 1.
    static var volume: Float32? { read(kAudioHardwareServiceDeviceProperty_VirtualMainVolume,Float32(0)) }
    static func set(_ volume: Float32) -> Bool { write(kAudioHardwareServiceDeviceProperty_VirtualMainVolume,min(1,max(0,volume))) }
    static var muted: Bool? { read(kAudioDevicePropertyMute,UInt32(0)).map { $0 != 0 } }
    static func mute(_ on: Bool) -> Bool { write(kAudioDevicePropertyMute,UInt32(on ? 1 : 0)) }
}

/// Switches of the Mac that otherwise lie in the Control Center.
enum Control: String, CaseIterable {
    case mute, louder, softer, play, next, previous, dark, wifi, bluetooth

    private var words: (String,String,[String]) {
        switch self {
        case .mute: return (t("음소거 켜고 끄기","Toggle Mute"),"speaker.slash",["음소거","소리 끄기","무음","Mute"])
        case .louder: return (t("볼륨 올리기","Volume Up"),"speaker.wave.3",["소리 크게","음량 올리기","Volume Up"])
        case .softer: return (t("볼륨 내리기","Volume Down"),"speaker.wave.1",["소리 작게","음량 내리기","볼륨 줄이기","Volume Down"])
        case .play: return (t("재생 또는 일시정지","Play or Pause"),"playpause",["재생","일시정지","음악 멈추기","Play","Pause"])
        case .next: return (t("다음 곡","Next Track"),"forward.end",["다음 노래","Next Track","Skip"])
        case .previous: return (t("이전 곡","Previous Track"),"backward.end",["이전 노래","Previous Track"])
        case .dark: return (t("밝은 화면과 어두운 화면 바꾸기","Toggle Dark Mode"),"circle.righthalf.filled",["다크 모드 전환","다크 모드 켜기","다크 모드 끄기","Dark Mode Toggle"])
        case .wifi: return (t("Wi‑Fi 켜고 끄기","Toggle Wi‑Fi"),"wifi",["와이파이 켜기","와이파이 끄기","wifi toggle"])
        case .bluetooth: return (t("Bluetooth 켜고 끄기","Toggle Bluetooth"),"dot.radiowaves.left.and.right",["블루투스 켜기","블루투스 끄기","bluetooth toggle"])
        }
    }
    var entry: Entry {
        let (name,symbol,others) = words
        return Entry(id:"control:"+rawValue,kind:.command,title:name,detail:t("시스템 조작","System control"),icon:.symbol(symbol),action:.control(self),fields:([name] + others.filter { $0 != name }).map(Field.init))
    }
    /// 볼륨 30: the volume as a number.
    static func volume(_ typed: String) -> Entry? {
        let words = typed.lowercased().split(whereSeparator:\.isWhitespace)
        guard words.count == 2, ["볼륨","음량","소리","volume","qhffba"].contains(String(words[0])), let amount = Int(words[1].hasSuffix("%") ? words[1].dropLast() : words[1]), (0...100).contains(amount) else { return nil }
        return Entry(id:"volume",kind:.sum,title:t("볼륨 \(amount)%","Volume \(amount)%"),detail:t("소리 크기 바꾸기","Set the volume"),icon:.symbol(amount == 0 ? "speaker" : "speaker.wave.2"),action:.volume(amount))
    }
    static func set(_ amount: Int) -> String { Sound.set(Float32(amount)/100) ? t("볼륨 \(amount)%","Volume \(amount)%") : silent }
    private static var silent: String { t("이 출력 장치는 여기서 소리를 조절할 수 없습니다","This output has no volume that can be set here") }

    /// What there is to say when it is done, or why it was not.
    func run() -> String {
        switch self {
        case .mute:
            guard let now = Sound.muted, Sound.mute(!now) else { return Self.silent }
            return now ? t("음소거를 껐습니다","Sound is on") : t("음소거했습니다","Muted")
        case .louder, .softer:
            guard let now = Sound.volume else { return Self.silent }
            // A sixteenth, as with the keys on the keyboard.
            let wanted = min(1,max(0,now + (self == .louder ? 1 : -1)/16))
            guard Sound.set(wanted) else { return Self.silent }
            if self == .louder, Sound.muted == true { _ = Sound.mute(false) }
            return t("볼륨 \(Int((wanted*100).rounded()))%","Volume \(Int((wanted*100).rounded()))%")
        case .play, .next, .previous:
            guard Reach.control else {
                Reach.askControl()
                return t("재생을 조작하려면 시스템 설정의 ‘\(Paster.permission)’에서 DachsRun을 허용하세요","Allow DachsRun under “\(Paster.permission)” in System Settings to control playback")
            }
            Self.press(self == .play ? NX_KEYTYPE_PLAY : self == .next ? NX_KEYTYPE_NEXT : NX_KEYTYPE_PREVIOUS)
            return ""
        case .dark:
            guard let now = Self.isDark, let set = Self.call("SLSSetAppearanceThemeLegacy",(@convention(c) (Bool) -> Void).self) else { return t("이 macOS에서는 바꿀 수 없습니다","This macOS does not let it be switched") }
            set(!now)
            return ""
        case .wifi:
            guard let port = CWWiFiClient.shared().interface() else { return t("Wi‑Fi가 없는 Mac입니다","This Mac has no Wi‑Fi") }
            let on = port.powerOn()
            // Someone who works on this Mac from afar would be locked out.
            guard !on || Self.agreed(t("Wi‑Fi를 끌까요?","Turn Wi‑Fi off?"),t("이 Mac을 원격으로 쓰고 있다면 연결이 끊기고, 여기서 다시 켜야 합니다.","If you are using this Mac remotely, you will be disconnected and it has to be turned on again here.")) else { return "" }
            do { try port.setPower(!on) } catch { Log.note("wifi \((error as NSError).code)"); return t("Wi‑Fi를 바꾸지 못했습니다 · ","Wi‑Fi could not be switched · ") + error.localizedDescription }
            return on ? t("Wi‑Fi를 껐습니다","Wi‑Fi is off") : t("Wi‑Fi를 켰습니다","Wi‑Fi is on")
        case .bluetooth:
            guard let get = Self.blue("IOBluetoothPreferenceGetControllerPowerState",(@convention(c) () -> Int32).self),
                  let set = Self.blue("IOBluetoothPreferenceSetControllerPowerState",(@convention(c) (Int32) -> Void).self) else { return t("이 macOS에서는 바꿀 수 없습니다","This macOS does not let it be switched") }
            // Before macOS was asked for leave, the state that is read says nothing.
            switch CBManager.authorization {
            case .allowedAlways: break
            case .notDetermined:
                Self.asking = CBCentralManager(delegate:nil,queue:nil,options:[CBCentralManagerOptionShowPowerAlertKey:false])
                return t("Bluetooth 권한을 허용한 뒤 다시 고르세요","Allow Bluetooth, then choose this again")
            default: return t("시스템 설정의 개인정보 보호 및 보안 › Bluetooth에서 DachsRun을 허용하세요","Allow DachsRun under Privacy & Security › Bluetooth in System Settings")
            }
            let on = get() != 0
            // Without another keyboard or mouse there would be no way to turn it on again.
            guard !on || Self.agreed(t("Bluetooth를 끌까요?","Turn Bluetooth off?"),t("Bluetooth 키보드, 마우스, 이어폰의 연결이 끊깁니다. 다시 켜려면 다른 키보드나 마우스가 있어야 할 수 있습니다.","Bluetooth keyboards, mice and headphones are disconnected. You may need another keyboard or mouse to turn it on again.")) else { return "" }
            set(on ? 0 : 1)
            return on ? t("Bluetooth를 껐습니다","Bluetooth is off") : t("Bluetooth를 켰습니다","Bluetooth is on")
        }
    }

    /// Kept, since the question goes away with it.
    private static var asking: CBCentralManager?
    private static func agreed(_ question: String, _ more: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = question
        alert.informativeText = more
        alert.offer(t("끄기","Turn Off"))
        NSApp.activate()
        return alert.runModal() == .alertFirstButtonReturn
    }
    // Looked up like the calls for desktops. macOS has no public one for either, and without them the row says so.
    private static let light = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight",RTLD_LAZY)
    private static func call<T>(_ name: String, _ type: T.Type) -> T? { dlsym(light,name).map { unsafeBitCast($0,to:type) } }
    private static func blue<T>(_ name: String, _ type: T.Type) -> T? {
        dlsym(dlopen("/System/Library/Frameworks/IOBluetooth.framework/IOBluetooth",RTLD_LAZY),name).map { unsafeBitCast($0,to:type) }
    }
    static var isDark: Bool? { call("SLSGetAppearanceThemeLegacy",(@convention(c) () -> Bool).self)?() }
    /// Which of the switches this macOS offers. Asks and changes nothing.
    static var offered: [Control] {
        allCases.filter {
            switch $0 {
            case .dark: return isDark != nil && call("SLSSetAppearanceThemeLegacy",(@convention(c) (Bool) -> Void).self) != nil
            case .bluetooth: return blue("IOBluetoothPreferenceSetControllerPowerState",(@convention(c) (Int32) -> Void).self) != nil
            default: return true
            }
        }
    }
    /// A key of the keyboard that has no code of its own. Whatever plays now answers it.
    private static func press(_ key: Int32) {
        for down in [true,false] {
            let state = down ? 0xA : 0xB
            NSEvent.otherEvent(with:.systemDefined,location:.zero,modifierFlags:NSEvent.ModifierFlags(rawValue:UInt(state) << 8),timestamp:0,windowNumber:0,context:nil,subtype:8,
                               data1:Int(key) << 16 | state << 8,data2:-1)?.cgEvent?.post(tap:.cghidEventTap)
        }
    }
}
