import AppKit
import Carbon
import Quartz

/// What the Mac itself can be told to do. Restarting, shutting down and logging out go through the system's own question first.
enum Power: String, CaseIterable {
    case lock, sleep, dim, saver, restart, shutdown, logout, trash

    private var words: (String,String,[String]) {
        switch self {
        case .lock: return ("화면 잠금","lock",["잠금","Lock Screen","lock"])
        case .sleep: return ("잠자기","moon.zzz",["Sleep","절전","슬립"])
        case .dim: return ("디스플레이 끄기","moon",["모니터 끄기","Display Off"])
        case .saver: return ("화면 보호기 시작","sparkles.tv",["Screen Saver","스크린 세이버"])
        case .restart: return ("재시동","arrow.clockwise",["재시작","다시 시작","리부팅","Restart","reboot"])
        case .shutdown: return ("시스템 종료","power",["전원 끄기","Mac 끄기","Shut Down","shutdown"])
        case .logout: return ("로그아웃","rectangle.portrait.and.arrow.right",["Log Out","logout"])
        case .trash: return ("휴지통 열기","trash",["휴지통","Trash"])
        }
    }
    /// macOS asks before it goes on.
    var asks: Bool { [.restart,.shutdown,.logout].contains(self) }
    var entry: Entry {
        let (name,symbol,others) = words
        return Entry(id:"command:"+rawValue,kind:.command,title:name,detail:asks ? "시스템 · 확인 후" : "시스템",icon:.symbol(symbol),action:.power(self),
                     fields:([name] + others).map(Field.init))
    }

    /// Nil when it was done, or the reason it was not.
    func run() -> String? {
        switch self {
        case .lock: return Self.lock() ? nil : "화면을 잠그지 못했습니다"
        case .sleep: return Self.tool("/usr/bin/pmset",["sleepnow"]) ? nil : "잠자기로 들어가지 못했습니다"
        case .dim: return Self.tool("/usr/bin/pmset",["displaysleepnow"]) ? nil : "디스플레이를 끄지 못했습니다"
        case .saver: return NSWorkspace.shared.open(Self.saverApp) ? nil : "화면 보호기를 시작하지 못했습니다"
        case .restart: return Self.tell(AEEventID(kAEShowRestartDialog)) ? nil : "재시동을 요청하지 못했습니다"
        case .shutdown: return Self.tell(AEEventID(kAEShowShutdownDialog)) ? nil : "시스템 종료를 요청하지 못했습니다"
        case .logout: return Self.tell(AEEventID(kAELogOut)) ? nil : "로그아웃을 요청하지 못했습니다"
        case .trash:
            guard let trash = FileManager.default.urls(for:.trashDirectory,in:.userDomainMask).first, NSWorkspace.shared.open(trash) else { return "휴지통을 열지 못했습니다" }
            return nil
        }
    }

    static let saverApp = URL(fileURLWithPath:"/System/Library/CoreServices/ScreenSaverEngine.app")
    /// The call behind ⌃⌘Q. macOS has no public one.
    private static let locker: (@convention(c) () -> Int32)? = {
        guard let login = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login",RTLD_LAZY),
              let call = dlsym(login,"SACLockScreenImmediate") else { return nil }
        return unsafeBitCast(call,to:(@convention(c) () -> Int32).self)
    }()
    static var canLock: Bool { locker != nil }
    private static func lock() -> Bool { locker.map { $0() == 0 } ?? false }
    private static func tool(_ path: String, _ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath:path)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        return (try? process.run()) != nil
    }
    /// The process that shows the questions of the Apple menu.
    private static var loginWindow: NSAppleEventDescriptor {
        var number = ProcessSerialNumber(highLongOfPSN:0,lowLongOfPSN:UInt32(kSystemProcess))
        return NSAppleEventDescriptor(descriptorType:typeProcessSerialNumber,bytes:&number,length:MemoryLayout<ProcessSerialNumber>.size) ?? .null()
    }
    private static func tell(_ what: AEEventID) -> Bool {
        let event = NSAppleEventDescriptor(eventClass:AEEventClass(kCoreEventClass),eventID:what,targetDescriptor:loginWindow,
                                           returnID:AEReturnID(kAutoGenerateReturnID),transactionID:AETransactionID(kAnyTransactionID))
        return (try? event.sendEvent(options:.noReply,timeout:5)) != nil
    }
    /// Whether macOS lets this app ask. Asks nobody and sends nothing.
    static var mayTell: OSStatus {
        guard let target = loginWindow.aeDesc else { return OSStatus(paramErr) }
        return AEDeterminePermissionToAutomateTarget(target,typeWildCard,typeWildCard,false)
    }
}

/// A quick look at one file, as with ⌘Y in Finder.
final class Glance: NSObject, QLPreviewPanelDataSource {
    private var url: URL?
    func show(_ url: URL) {
        self.url = url
        // The panel belongs to whichever app is in front.
        NSApp.activate()
        guard let panel = QLPreviewPanel.shared() else { return }
        if panel.isVisible { panel.reloadData() } else { panel.makeKeyAndOrderFront(nil) }
    }
    var showing: Bool { QLPreviewPanel.sharedPreviewPanelExists() && QLPreviewPanel.shared()?.isVisible == true }
    func close() { if showing { QLPreviewPanel.shared()?.orderOut(nil) } }
    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { url == nil ? 0 : 1 }
    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! { url as NSURL? }
}
