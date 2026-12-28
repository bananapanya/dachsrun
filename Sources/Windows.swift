import AppKit
import ScreenCaptureKit

/// One desktop of one display.
struct Desk: Identifiable, Equatable {
    let id: UInt64
    let display: Int
    /// Counted on its own display, from 1, as Mission Control does.
    let number: Int
    var shown = false
    var full = false
    /// The identifier macOS gives the display.
    var screen = ""
    func title(_ displays: Int) -> String { (displays > 1 ? t("모니터 \(display+1) · ","Display \(display+1) · ") : "") + (full ? t("전체 화면","Full Screen") : t("데스크탑 \(number)","Desktop \(number)")) }
}
struct Win: Identifiable, Equatable {
    /// In sight on its desktop, put away in the Dock, or gone with an app that was hidden as a whole.
    enum State { case shown, docked, hidden }
    let id: CGWindowID
    let pid: pid_t
    let app: String
    var title: String
    /// From the top left corner of the first display.
    let bounds: CGRect
    var desk: UInt64
    let path: String
    var bundle = ""
    var state = State.shown
    /// The desktop it is on, while that one is not shown. Apps tell nothing of such a window, so it can be gone to and no more.
    var away = ""
    var name: String { title.isEmpty ? app : title }
    /// What is to be known of it besides its name, or nothing for one in plain sight.
    var note: String {
        switch state {
        case .docked: return t("최소화됨","Minimized")
        case .hidden: return t("앱 가려짐","App hidden")
        case .shown: return away
        }
    }
}

/// Which windows are on which desktop. macOS has no public way to ask, so this looks the calls up and does without them when they are gone.
enum Desks {
    private static let library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight",RTLD_LAZY)
    private static func call<T>(_ name: String, _ type: T.Type) -> T? { dlsym(library,name).map { unsafeBitCast($0,to:type) } }
    private static let connection = call("SLSMainConnectionID",(@convention(c) () -> Int32).self)?()
    private static let displaySpaces = call("SLSCopyManagedDisplaySpaces",(@convention(c) (Int32) -> Unmanaged<CFArray>?).self)
    private static let windowSpaces = call("SLSCopySpacesForWindows",(@convention(c) (Int32,Int32,CFArray) -> Unmanaged<CFArray>?).self)

    static func read() -> [Desk] {
        let raw = connection.flatMap { displaySpaces?($0)?.takeRetainedValue() as? [[String:Any]] } ?? []
        let all = parse(raw)
        return all.isEmpty ? [Desk(id:0,display:0,number:1,shown:true)] : all
    }
    static func parse(_ raw: [[String:Any]]) -> [Desk] {
        raw.enumerated().flatMap { index,display -> [Desk] in
            let now = (display["Current Space"] as? [String:Any])?["id64"] as? UInt64
            var number = 0
            return (display["Spaces"] as? [[String:Any]] ?? []).compactMap { space in
                guard let id = space["id64"] as? UInt64 else { return nil }
                let full = (space["type"] as? NSNumber)?.intValue == 4
                if !full { number += 1 }
                return Desk(id:id,display:index,number:number,shown:id == now,full:full,screen:display["Display Identifier"] as? String ?? "")
            }
        }
    }
    /// The part of the desktop's display that windows may use, from the top left corner of the first display.
    static func area(_ desk: Desk) -> CGRect? {
        let own = NSScreen.screens.first { screen in
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
                  let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return false }
            return CFUUIDCreateString(nil,uuid) as String == desk.screen
        }
        // With one set of desktops for all displays the identifier is Main.
        guard let screen = own ?? (desk.screen == "Main" ? NSScreen.screens.first : nil) else { return nil }
        return Reach.usable(screen)
    }
    private static func places(_ id: CGWindowID) -> [UInt64] {
        guard let connection, let windowSpaces else { return [0] }
        return windowSpaces(connection,7,[id] as CFArray)?.takeRetainedValue() as? [UInt64] ?? []
    }
    /// The desktop a window is on now, the shown one first.
    static func place(_ id: CGWindowID) -> UInt64? {
        let all = places(id)
        return read().first { $0.shown && all.contains($0.id) }?.id ?? all.first
    }
    /// Whether a window is still open, also where it cannot be seen. `bounds` answers only for one in sight.
    static func holds(_ id: CGWindowID) -> Bool { windows(read()).contains { $0.id == id } }
    static func bounds(_ id: CGWindowID) -> CGRect? {
        let list = CGWindowListCopyWindowInfo([.optionIncludingWindow],id) as? [[String:Any]]
        return (list?.first?[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation:$0) }
    }
    struct Switch: Equatable { let code: CGKeyCode; let flags: CGEventFlags }
    /// The user's own key for the next desktop to the right or left, nil when it is off.
    static func key(_ right: Bool) -> Switch? {
        let id: Int32 = right ? 81 : 79
        guard let on = call("CGSIsSymbolicHotKeyEnabled",(@convention(c) (Int32) -> Bool).self) ?? call("SLSIsSymbolicHotKeyEnabled",(@convention(c) (Int32) -> Bool).self),
              let value = call("CGSGetSymbolicHotKeyValue",(@convention(c) (Int32,UnsafeMutablePointer<UInt16>,UnsafeMutablePointer<UInt16>,UnsafeMutablePointer<UInt32>) -> Int32).self)
                ?? call("SLSGetSymbolicHotKeyValue",(@convention(c) (Int32,UnsafeMutablePointer<UInt16>,UnsafeMutablePointer<UInt16>,UnsafeMutablePointer<UInt32>) -> Int32).self), on(id) else { return nil }
        var letter: UInt16 = 0, code: UInt16 = 0, flags: UInt32 = 0
        return value(id,&letter,&code,&flags) == 0 ? Switch(code:code,flags:CGEventFlags(rawValue:UInt64(flags))) : nil
    }
    /// What the window server knows of a window beyond the public list.
    struct Flags { let attributes: UInt64, tags: UInt64 }
    private static func flags(_ ids: [CGWindowID]) -> [CGWindowID:Flags]? {
        guard let connection, !ids.isEmpty, let ask = call("SLSWindowQueryWindows",(@convention(c) (Int32,CFArray,Int32) -> Unmanaged<CFTypeRef>?).self),
              let copy = call("SLSWindowQueryResultCopyWindows",(@convention(c) (CFTypeRef) -> Unmanaged<CFTypeRef>?).self), let next = call("SLSWindowIteratorAdvance",(@convention(c) (CFTypeRef) -> Bool).self),
              let number = call("SLSWindowIteratorGetWindowID",(@convention(c) (CFTypeRef) -> UInt32).self), let tags = call("SLSWindowIteratorGetTags",(@convention(c) (CFTypeRef) -> UInt64).self),
              let attributes = call("SLSWindowIteratorGetAttributes",(@convention(c) (CFTypeRef) -> UInt64).self),
              let result = ask(connection,ids as CFArray,Int32(ids.count))?.takeRetainedValue(), let each = copy(result)?.takeRetainedValue() else { return nil }
        var all = [CGWindowID:Flags]()
        while next(each) { all[number(each)] = Flags(attributes:attributes(each),tags:tags(each)) }
        return all.isEmpty ? nil : all
    }
    /// Apps keep windows they have closed or never showed, and those are in the list as well. Nil for such a one.
    /// Seen on macOS 27.2: the second attribute is set for a window that is there, on a hidden desktop too, tag 60 for one in the Dock, and tag 39 for one that went with its app.
    static func state(_ flags: Flags?, seen: Bool, away: Bool, hidden: Bool, named: Bool) -> Win.State? {
        if let flags, flags.tags & 1 << 60 != 0 { return .docked }
        if let flags { return flags.attributes & 2 != 0 ? .shown : hidden && flags.tags & 1 << 39 != 0 ? .hidden : nil }
        // Without the flags a window that should be in sight and is not cannot be told from a closed one.
        return seen || away ? .shown : hidden && named ? .hidden : nil
    }
    /// Ordinary windows, the front one first and those in the Dock last.
    static func windows(_ desks: [Desk]) -> [Win] {
        let known = Set(desks.map(\.id)), own = getpid(), titled = Reach.pictures, displays = Set(desks.map(\.display)).count
        var apps = [pid_t:NSRunningApplication]()
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular { apps[app.processIdentifier] = app }
        let list = CGWindowListCopyWindowInfo([.optionAll,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]] ?? []
        let front = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]] ?? []
        // Only the list of what is in sight is known to be in order.
        let order = Dictionary(front.compactMap { $0[kCGWindowNumber as String] as? CGWindowID }.enumerated().map { ($1,$0) },uniquingKeysWith:min)
        let ordinary = list.filter { $0[kCGWindowLayer as String] as? Int == 0 && ($0[kCGWindowOwnerPID as String] as? pid_t).map { apps[$0] != nil } == true }
        let flags = flags(ordinary.compactMap { $0[kCGWindowNumber as String] as? CGWindowID })
        let found = ordinary.compactMap { entry -> Win? in
            guard let id = entry[kCGWindowNumber as String] as? CGWindowID,
                  let pid = entry[kCGWindowOwnerPID as String] as? pid_t, pid != own, let app = apps[pid],
                  entry[kCGWindowAlpha as String] as? Double != 0, let box = entry[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation:box), bounds.width >= 100, bounds.height >= 60 else { return nil }
            let places = places(id).filter(known.contains)
            // A window on every desktop is listed where it can be seen.
            guard let place = places.first(where:{ place in desks.contains { $0.id == place && $0.shown } }) ?? places.first, let desk = desks.first(where:{ $0.id == place }) else { return nil }
            let title = (entry[kCGWindowName as String] as? String ?? "").trimmingCharacters(in:.whitespacesAndNewlines)
            guard let state = state(flags?[id],seen:order[id] != nil,away:!desk.shown,hidden:app.isHidden,named:!titled || !title.isEmpty) else { return nil }
            return Win(id:id,pid:pid,app:app.localizedName ?? "",title:title,bounds:bounds,desk:place,path:app.bundleURL?.path ?? "",
                       bundle:app.bundleIdentifier ?? "",state:state,away:desk.shown ? "" : desk.title(displays))
        }
        return found.enumerated().sorted { a,b in
            let first = (a.element.state == .shown ? 0 : 1,order[a.element.id] ?? .max,a.offset), second = (b.element.state == .shown ? 0 : 1,order[b.element.id] ?? .max,b.offset)
            return first < second
        }.map(\.element)
    }
}

/// Reaching into windows of other apps, once the user allows it.
enum Reach {
    static var pictures: Bool { CGPreflightScreenCaptureAccess() }

    private static let number = dlsym(UnsafeMutableRawPointer(bitPattern:-2),"_AXUIElementGetWindow")
        .map { unsafeBitCast($0,to:(@convention(c) (AXUIElement,UnsafeMutablePointer<CGWindowID>) -> AXError).self) }
    /// Nil for a window on a hidden desktop, which apps leave out of their list.
    static func element(_ window: Win) -> AXUIElement? {
        guard let number else { return nil }
        let app = AXUIElementCreateApplication(window.pid)
        AXUIElementSetMessagingTimeout(app,0.5)
        var raw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app,kAXWindowsAttribute as CFString,&raw) == .success else { return nil }
        return (raw as? [AXUIElement])?.first { var id: CGWindowID = 0; return number($0,&id) == .success && id == window.id }
    }
    /// Where a button of the title bar is.
    static func button(_ window: Win, _ name: String) -> CGRect? {
        guard let node = element(window) else { return nil }
        var raw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(node,name as CFString,&raw) == .success, let raw, CFGetTypeID(raw) == AXUIElementGetTypeID() else { return nil }
        return frame(raw as! AXUIElement).flatMap { $0.width > 0 ? $0 : nil }
    }
    /// Goes to a window, out of the Dock and to its desktop where it has to. False when it is closed.
    @discardableResult
    static func focus(_ window: Win) -> Bool {
        guard Desks.holds(window.id) else { return false }
        let app = NSRunningApplication(processIdentifier:window.pid)
        if app?.isHidden == true { app?.unhide() }
        let control = may(app?.bundleIdentifier)
        if control, let node = element(window) {
            lift(node)
            app?.activate()
        } else if !control, window.away.isEmpty, !window.path.isEmpty {
            // Without the permission nothing puts one window before another. Opening the app shows its front one, where `raise` would give the keys to one that stays covered.
            NSWorkspace.shared.openApplication(at:URL(fileURLWithPath:window.path),configuration:NSWorkspace.OpenConfiguration())
        } else { bring(window) }
        return true
    }
    /// The way to a window its app does not tell of, as on a desktop that is not shown.
    static func bring(_ window: Win) {
        if !raise(window) { NSRunningApplication(processIdentifier:window.pid)?.activate() }
        // The app tells of the window once its desktop is in view, and only then can it be put before the others.
        if may(window.pid) { lift(window,tries:12) }
    }
    private static func lift(_ node: AXUIElement) {
        if flag(node,kAXMinimizedAttribute) { AXUIElementSetAttributeValue(node,kAXMinimizedAttribute as CFString,kCFBooleanFalse) }
        AXUIElementSetAttributeValue(node,kAXMainAttribute as CFString,kCFBooleanTrue)
        AXUIElementPerformAction(node,kAXRaiseAction as CFString)
    }
    private static func lift(_ window: Win, tries: Int) {
        guard tries > 0 else { return }
        DispatchQueue.main.asyncAfter(deadline:.now()+0.1) {
            // Whoever went on to another app in the meantime stays there.
            if let front = NSWorkspace.shared.frontmostApplication?.processIdentifier, front != window.pid, tries < 8 { return }
            if let node = element(window) { lift(node) } else { lift(window,tries:tries-1) }
        }
    }
    /// Asks the window server for one window of an app. That makes the app the one in use and gives the keys to the window, but leaves it where it lies among the others.
    private static func raise(_ window: Win) -> Bool {
        let library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight",RTLD_LAZY)
        guard let find = dlsym(UnsafeMutableRawPointer(bitPattern:-2),"GetProcessForPID"), let front = dlsym(library,"_SLPSSetFrontProcessWithOptions") else { return false }
        var serial = ProcessSerialNumber()
        guard unsafeBitCast(find,to:(@convention(c) (pid_t,UnsafeMutablePointer<ProcessSerialNumber>) -> OSStatus).self)(window.pid,&serial) == noErr else { return false }
        guard unsafeBitCast(front,to:(@convention(c) (UnsafeMutablePointer<ProcessSerialNumber>,CGWindowID,UInt32) -> CGError).self)(&serial,window.id,0x200) == .success else { return false }
        // That is for the app. Which of its windows takes the keys is told with a press and a release on that window, as window managers do.
        if let post = dlsym(library,"SLPSPostEventRecordTo") {
            var record = [UInt8](repeating:0,count:0xf8)
            (record[0x04],record[0x3a]) = (0xf8,0x10)
            for index in 0x20..<0x30 { record[index] = 0xff }
            withUnsafeBytes(of:window.id) { for (index,byte) in $0.enumerated() { record[0x3c+index] = byte } }
            for kind in [UInt8(1),2] {
                record[0x08] = kind
                _ = unsafeBitCast(post,to:(@convention(c) (UnsafeMutablePointer<ProcessSerialNumber>,UnsafeMutablePointer<UInt8>) -> CGError).self)(&serial,&record)
            }
        }
        return true
    }
    private static func flag(_ node: AXUIElement, _ name: String) -> Bool {
        var raw: CFTypeRef?
        return AXUIElementCopyAttributeValue(node,name as CFString,&raw) == .success && (raw as? Bool) == true
    }
    /// The window that is typed into now, or the main one of the app in front.
    static func current() -> AXUIElement? {
        guard let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != getpid() else { return nil }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root,0.5)
        for name in [kAXFocusedWindowAttribute,kAXMainWindowAttribute] {
            var raw: CFTypeRef?
            if AXUIElementCopyAttributeValue(root,name as CFString,&raw) == .success, let raw, CFGetTypeID(raw) == AXUIElementGetTypeID() { return (raw as! AXUIElement) }
        }
        return nil
    }
    /// From the top left corner of the first display.
    static func frame(_ node: AXUIElement) -> CGRect? {
        var place: CFTypeRef?, extent: CFTypeRef?, frame = CGRect.zero
        guard AXUIElementCopyAttributeValue(node,kAXPositionAttribute as CFString,&place) == .success, AXUIElementCopyAttributeValue(node,kAXSizeAttribute as CFString,&extent) == .success,
              let place, let extent, CFGetTypeID(place) == AXValueGetTypeID(), CFGetTypeID(extent) == AXValueGetTypeID(),
              AXValueGetValue(place as! AXValue,.cgPoint,&frame.origin), AXValueGetValue(extent as! AXValue,.cgSize,&frame.size) else { return nil }
        return frame
    }
    /// Lays a window where it was asked to go. Nil when it is there, or the reason it is not.
    private static var origins = Origins()
    static func lay(_ node: AXUIElement?, _ snap: Snap) -> String? {
        // An app that may not be reached tells of no window, so without one the app in front is meant.
        var owner: pid_t = 0
        if let node { AXUIElementGetPid(node,&owner) } else { owner = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0 }
        if !control || (owner != 0 && owner != getpid()), let problem = refusal(owner,t("창을 옮기려면 시스템 설정의 ‘\(Paster.permission)’에서 DachsRun을 허용하세요","To move windows, allow DachsRun under “\(Paster.permission)” in System Settings")) { return problem }
        guard let node, let now = frame(node) else {
            // An app that is set to ask first refuses until the user has answered macOS.
            return node == nil && grant == .some ? t("창을 읽지 못했습니다. macOS가 물으면 허용한 뒤 다시 하세요","The window could not be read. If macOS asks, allow it and try again") : t("옮길 창이 없습니다","There is no window to move")
        }
        guard !flag(node,"AXFullScreen") else { return t("전체 화면은 옮길 수 없습니다","Full screen windows cannot be moved") }
        let areas = NSScreen.screens.map(usable)
        var id: CGWindowID = 0
        let known = number?(node,&id) == .success
        if snap == .back, !known || origins.first(id) == nil { return t("되돌릴 자리가 없습니다. 창 배치로 옮긴 창만 되돌립니다","There is nowhere to put it back. Only windows placed by DachsRun can be") }
        guard let wanted = snap == .back ? origins.first(id).map({ Origins.seen($0,areas) }) : snap.frame(now,areas) else { return t("모니터가 하나뿐입니다","There is only one display") }
        guard put(node,wanted), let new = frame(node) else { return t("이 창은 옮길 수 없습니다","This window cannot be moved") }
        if known { if snap == .back { origins.forget(id) } else { origins.note(id,from:now,to:new) } }
        // An app may hold on to a least size, but the window has to be where it was sent.
        return abs(new.minX-wanted.minX) <= max(20,new.width-wanted.width+2) && abs(new.minY-wanted.minY) <= max(20,new.height-wanted.height+2) ? nil : t("이 창은 옮길 수 없습니다","This window cannot be moved")
    }
    /// The size is set again at the new place, since macOS may have cut it to fit the old one.
    private static func put(_ node: AXUIElement, _ frame: CGRect) -> Bool {
        var point = frame.origin, size = frame.size
        guard let place = AXValueCreate(.cgPoint,&point), let extent = AXValueCreate(.cgSize,&size) else { return false }
        AXUIElementSetAttributeValue(node,kAXSizeAttribute as CFString,extent)
        guard AXUIElementSetAttributeValue(node,kAXPositionAttribute as CFString,place) == .success else { return false }
        AXUIElementSetAttributeValue(node,kAXSizeAttribute as CFString,extent)
        return true
    }
    /// Presses the red button, so that the app can still ask about what is not saved. False when there is none to press.
    static func close(_ window: Win) -> Bool {
        guard control, let node = element(window) else { return false }
        var raw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(node,kAXCloseButtonAttribute as CFString,&raw) == .success, let raw, CFGetTypeID(raw) == AXUIElementGetTypeID() else { return false }
        return AXUIElementPerformAction(raw as! AXUIElement,kAXPressAction as CFString) == .success
    }
    /// The names of the windows of some apps, for when the list of the window server comes without. Asks every app, so not on the main thread.
    static func titles(_ apps: [pid_t]) -> [CGWindowID:String] {
        guard control, let number else { return [:] }
        // Asking one that was not allowed could bring up a question of macOS.
        let apps = grant == .all ? apps : apps.filter(may), lock = NSLock()
        var all = [CGWindowID:String]()
        // One app that does not answer must not hold back the others.
        DispatchQueue.concurrentPerform(iterations:apps.count) { index in
            let root = AXUIElementCreateApplication(apps[index])
            AXUIElementSetMessagingTimeout(root,0.5)
            var raw: CFTypeRef?
            guard AXUIElementCopyAttributeValue(root,kAXWindowsAttribute as CFString,&raw) == .success, let windows = raw as? [AXUIElement] else { return }
            for window in windows {
                var id: CGWindowID = 0, title: CFTypeRef?
                AXUIElementSetMessagingTimeout(window,0.5)
                guard number(window,&id) == .success, AXUIElementCopyAttributeValue(window,kAXTitleAttribute as CFString,&title) == .success, let title = title as? String, !title.isEmpty else { continue }
                lock.lock(); all[id] = title; lock.unlock()
            }
        }
        return all
    }
    /// The same place on another display, made smaller only when it would not fit.
    static func fit(_ bounds: CGRect, from: CGRect, to: CGRect) -> CGRect {
        let size = CGSize(width:min(bounds.width,to.width),height:min(bounds.height,to.height))
        func place(_ low: CGFloat, _ span: CGFloat, _ start: CGFloat, _ room: CGFloat, _ new: CGFloat, _ length: CGFloat) -> CGFloat {
            let part = room > span ? min(1,max(0,(low-start)/(room-span))) : 0
            return new+part*length
        }
        return CGRect(x:round(place(bounds.minX,bounds.width,from.minX,from.width,to.minX,to.width-size.width)),
                      y:round(place(bounds.minY,bounds.height,from.minY,from.height,to.minY,to.height-size.height)),width:size.width,height:size.height)
    }
    /// The part of a display that windows may use, from the top left corner of the first display.
    static func area(_ point: CGPoint) -> CGRect? {
        NSScreen.screens.map(usable)
            .min { hypot($0.midX-point.x,$0.midY-point.y) < hypot($1.midX-point.x,$1.midY-point.y) }
    }
    static func usable(_ screen: NSScreen) -> CGRect {
        let area = screen.visibleFrame, top = NSScreen.screens.first?.frame.maxY ?? area.maxY
        return CGRect(x:area.minX,y:top-area.maxY,width:area.width,height:area.height)
    }
    static func move(_ window: Win, to frame: CGRect) -> Bool {
        guard let node = element(window) else { return false }
        var point = frame.origin, size = frame.size
        guard let place = AXValueCreate(.cgPoint,&point), let extent = AXValueCreate(.cgSize,&size) else { return false }
        if size != window.bounds.size { AXUIElementSetAttributeValue(node,kAXSizeAttribute as CFString,extent) }
        return AXUIElementSetAttributeValue(node,kAXPositionAttribute as CFString,place) == .success
    }

    /// Small pictures of windows, also of those on hidden desktops. Kept only while the overview is open.
    static func pictures(_ ids: Set<CGWindowID>, side: CGFloat, _ done: @escaping (CGWindowID,NSImage) -> Void) -> Task<Void,Never> {
        Task.detached(priority:.userInitiated) {
            guard let content = try? await SCShareableContent.excludingDesktopWindows(true,onScreenWindowsOnly:false) else { return }
            await withTaskGroup(of:Void.self) { group in
                for window in content.windows where ids.contains(window.windowID) {
                    group.addTask {
                        guard !Task.isCancelled else { return }
                        let how = SCStreamConfiguration(), scale = min(1,side/max(window.frame.width,window.frame.height,1))
                        how.width = max(1,Int(window.frame.width*scale)); how.height = max(1,Int(window.frame.height*scale))
                        how.showsCursor = false
                        how.ignoreShadowsSingleWindow = true
                        guard let image = try? await SCScreenshotManager.captureImage(contentFilter:SCContentFilter(desktopIndependentWindow:window),configuration:how), !Task.isCancelled else { return }
                        await MainActor.run { done(window.windowID,NSImage(cgImage:image,size:.zero)) }
                    }
                }
            }
        }
    }
}

/// Where windows lay before they were given a place, for as long as the app runs.
struct Origins {
    private var kept = [CGWindowID:(first: CGRect, last: CGRect)](), order = [CGWindowID]()
    static let most = 200
    func first(_ id: CGWindowID) -> CGRect? { kept[id]?.first }
    /// From one place to the next the first one counts. A window that was moved by hand since then begins anew.
    mutating func note(_ id: CGWindowID, from: CGRect, to: CGRect) {
        let same = kept[id].map { abs($0.last.minX-from.minX) < 3 && abs($0.last.minY-from.minY) < 3 && abs($0.last.width-from.width) < 3 && abs($0.last.height-from.height) < 3 } ?? false
        kept[id] = (same ? kept[id]!.first : from,to)
        order.removeAll { $0 == id }
        order.append(id)
        if order.count > Self.most { kept[order.removeFirst()] = nil }
    }
    mutating func forget(_ id: CGWindowID) { kept[id] = nil; order.removeAll { $0 == id } }
    /// The display it lay on may be gone.
    static func seen(_ frame: CGRect, _ displays: [CGRect]) -> CGRect {
        displays.contains { let both = $0.intersection(frame); return both.width >= 80 && both.height >= 40 } ? frame : Snap.middle.frame(frame,displays) ?? frame
    }
}

/// A place for a window on its display.
enum Snap: String, CaseIterable {
    case left, right, top, bottom, full, middle, next, topLeft, topRight, bottomLeft, bottomRight, firstThird, middleThird, lastThird, firstTwo, lastTwo, back
    private var words: (String,String,[String]) {
        switch self {
        case .left: return (t("왼쪽 절반으로","Left Half"),"rectangle.lefthalf.filled",["왼쪽 절반으로","왼쪽으로 창 옮기기","Left Half"])
        case .right: return (t("오른쪽 절반으로","Right Half"),"rectangle.righthalf.filled",["오른쪽 절반으로","오른쪽으로 창 옮기기","Right Half"])
        case .top: return (t("위쪽 절반으로","Top Half"),"rectangle.tophalf.filled",["위쪽 절반으로","위로 창 옮기기","Top Half"])
        case .bottom: return (t("아래쪽 절반으로","Bottom Half"),"rectangle.bottomhalf.filled",["아래쪽 절반으로","아래로 창 옮기기","Bottom Half"])
        case .full: return (t("화면에 꽉 차게","Fill Screen"),"rectangle.fill",["화면에 꽉 차게","최대화","크게 창 키우기","Maximize"])
        case .middle: return (t("화면 가운데로","Center on Screen"),"rectangle.center.inset.filled",["화면 가운데로","가운데로 창 옮기기","Center"])
        case .next: return (t("다음 모니터로","Next Display"),"display.2",["다음 모니터로","다른 모니터로 창 옮기기","Next Display"])
        case .topLeft: return (t("왼쪽 위 4분의 1로","Top Left Quarter"),"rectangle.inset.topleft.filled",["왼쪽 위 4분의 1로","왼쪽 위 1/4","좌상단","Top Left Quarter"])
        case .topRight: return (t("오른쪽 위 4분의 1로","Top Right Quarter"),"rectangle.inset.topright.filled",["오른쪽 위 4분의 1로","오른쪽 위 1/4","우상단","Top Right Quarter"])
        case .bottomLeft: return (t("왼쪽 아래 4분의 1로","Bottom Left Quarter"),"rectangle.inset.bottomleft.filled",["왼쪽 아래 4분의 1로","왼쪽 아래 1/4","좌하단","Bottom Left Quarter"])
        case .bottomRight: return (t("오른쪽 아래 4분의 1로","Bottom Right Quarter"),"rectangle.inset.bottomright.filled",["오른쪽 아래 4분의 1로","오른쪽 아래 1/4","우하단","Bottom Right Quarter"])
        case .firstThird: return (t("왼쪽 3분의 1로","Left Third"),"rectangle.leftthird.inset.filled",["왼쪽 3분의 1로","왼쪽 1/3","Left Third"])
        case .middleThird: return (t("가운데 3분의 1로","Center Third"),"rectangle.split.3x1",["가운데 3분의 1로","가운데 1/3","Center Third"])
        case .lastThird: return (t("오른쪽 3분의 1로","Right Third"),"rectangle.rightthird.inset.filled",["오른쪽 3분의 1로","오른쪽 1/3","Right Third"])
        case .firstTwo: return (t("왼쪽 3분의 2로","Left Two Thirds"),"rectangle.lefthalf.inset.filled",["왼쪽 3분의 2로","왼쪽 2/3","Left Two Thirds"])
        case .lastTwo: return (t("오른쪽 3분의 2로","Right Two Thirds"),"rectangle.righthalf.inset.filled",["오른쪽 3분의 2로","오른쪽 2/3","Right Two Thirds"])
        case .back: return (t("원래 자리로","Put Back"),"arrow.uturn.backward",["원래 자리로","창 되돌리기","원래 크기로","Put Back","Restore Window"])
        }
    }
    var symbol: String { words.1 }
    var entry: Entry {
        let (name,symbol,others) = words
        return Entry(id:"snap:"+rawValue,kind:.command,title:name,detail:t("쓰던 창 옮기기","Moves the window in use"),icon:.symbol(symbol),action:.snap(self),fields:([name] + others.filter { $0 != name }).map(Field.init))
    }
    /// Where the window goes, on the display it lies on for the most part. Nil when there is no other display.
    func frame(_ window: CGRect, _ displays: [CGRect]) -> CGRect? {
        func shared(_ area: CGRect) -> CGFloat { let both = area.intersection(window); return both.isNull ? 0 : both.width*both.height }
        func far(_ area: CGRect) -> CGFloat { hypot(area.midX-window.midX,area.midY-window.midY) }
        guard let here = displays.indices.max(by:{ (shared(displays[$0]),-far(displays[$0])) < (shared(displays[$1]),-far(displays[$1])) }) else { return nil }
        let area = displays[here], half = CGSize(width:(area.width/2).rounded(.down),height:(area.height/2).rounded(.down))
        /// From one line of a grid to another. Neighbours share a line, so that no gap is left.
        func part(_ x: ClosedRange<CGFloat>, _ y: ClosedRange<CGFloat> = 0...1) -> CGRect {
            let left = (area.width*x.lowerBound).rounded(.down), right = (area.width*x.upperBound).rounded(.down), top = (area.height*y.lowerBound).rounded(.down), bottom = (area.height*y.upperBound).rounded(.down)
            return CGRect(x:area.minX+left,y:area.minY+top,width:right-left,height:bottom-top)
        }
        switch self {
        case .left: return CGRect(x:area.minX,y:area.minY,width:half.width,height:area.height)
        case .right: return CGRect(x:area.minX+half.width,y:area.minY,width:area.width-half.width,height:area.height)
        case .top: return CGRect(x:area.minX,y:area.minY,width:area.width,height:half.height)
        case .bottom: return CGRect(x:area.minX,y:area.minY+half.height,width:area.width,height:area.height-half.height)
        case .full: return area
        case .middle:
            let size = CGSize(width:min(window.width,area.width),height:min(window.height,area.height))
            return CGRect(x:(area.midX-size.width/2).rounded(),y:(area.midY-size.height/2).rounded(),width:size.width,height:size.height)
        case .topLeft: return part(0...0.5,0...0.5)
        case .topRight: return part(0.5...1,0...0.5)
        case .bottomLeft: return part(0...0.5,0.5...1)
        case .bottomRight: return part(0.5...1,0.5...1)
        case .firstThird: return part(0...1/3)
        case .middleThird: return part(1/3...2/3)
        case .lastThird: return part(2/3...1)
        case .firstTwo: return part(0...2/3)
        case .lastTwo: return part(1/3...1)
        // Known only to the window itself.
        case .back: return nil
        case .next: return displays.count > 1 ? Reach.fit(window,from:area,to:displays[(here+1)%displays.count]) : nil
        }
    }
}

/// The windows of other apps, for the search.
enum OpenWindows {
    /// Answers at once, and a second time when names were missing and the apps could tell them.
    static func read(_ done: @escaping ([Win]) -> Void) {
        let all = Desks.windows(Desks.read()), bare = Set(all.filter { $0.title.isEmpty }.map(\.pid))
        done(all)
        guard Reach.control, !bare.isEmpty else { return }
        DispatchQueue.global(qos:.userInitiated).async {
            let names = Reach.titles(Array(bare))
            let named = all.map { window -> Win in
                var window = window
                if window.title.isEmpty, let name = names[window.id] { window.title = name.trimmingCharacters(in:.whitespacesAndNewlines) }
                return window
            }
            if named != all { DispatchQueue.main.async { done(named) } }
        }
    }
}
