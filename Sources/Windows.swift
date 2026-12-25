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
    func title(_ displays: Int) -> String { (displays > 1 ? "모니터 \(display+1) · " : "") + (full ? "전체 화면" : "데스크탑 \(number)") }
}
struct Win: Identifiable, Equatable {
    let id: CGWindowID
    let pid: pid_t
    let app: String
    let title: String
    /// From the top left corner of the first display.
    let bounds: CGRect
    var desk: UInt64
    let path: String
    var name: String { title.isEmpty ? app : title }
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
    /// Ordinary windows, the front one first. Minimised windows are on no desktop and are left out.
    static func windows(_ desks: [Desk]) -> [Win] {
        let known = Set(desks.map(\.id)), own = getpid()
        var apps = [pid_t:NSRunningApplication]()
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular { apps[app.processIdentifier] = app }
        let list = CGWindowListCopyWindowInfo([.optionAll,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]] ?? []
        return list.compactMap { entry in
            guard entry[kCGWindowLayer as String] as? Int == 0, let id = entry[kCGWindowNumber as String] as? CGWindowID,
                  let pid = entry[kCGWindowOwnerPID as String] as? pid_t, pid != own, let app = apps[pid],
                  entry[kCGWindowAlpha as String] as? Double != 0, let box = entry[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation:box), bounds.width >= 100, bounds.height >= 60 else { return nil }
            let places = places(id).filter(known.contains)
            // A window on every desktop is listed where it can be seen.
            guard let place = places.first(where:{ place in desks.contains { $0.id == place && $0.shown } }) ?? places.first else { return nil }
            return Win(id:id,pid:pid,app:app.localizedName ?? "",title:(entry[kCGWindowName as String] as? String ?? "").trimmingCharacters(in:.whitespacesAndNewlines),
                       bounds:bounds,desk:place,path:app.bundleURL?.path ?? "")
        }
    }
}

/// Reaching into windows of other apps, once the user allows it.
enum Reach {
    static var control: Bool { AXIsProcessTrusted() }
    static var pictures: Bool { CGPreflightScreenCaptureAccess() }
    static func askControl() { _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:true] as CFDictionary) }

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
        var raw: CFTypeRef?, place: CFTypeRef?, extent: CFTypeRef?
        guard AXUIElementCopyAttributeValue(node,name as CFString,&raw) == .success, let raw, CFGetTypeID(raw) == AXUIElementGetTypeID() else { return nil }
        let button = raw as! AXUIElement
        guard AXUIElementCopyAttributeValue(button,kAXPositionAttribute as CFString,&place) == .success, AXUIElementCopyAttributeValue(button,kAXSizeAttribute as CFString,&extent) == .success,
              let place, let extent, CFGetTypeID(place) == AXValueGetTypeID(), CFGetTypeID(extent) == AXValueGetTypeID() else { return nil }
        var frame = CGRect.zero
        guard AXValueGetValue(place as! AXValue,.cgPoint,&frame.origin), AXValueGetValue(extent as! AXValue,.cgSize,&frame.size), frame.width > 0 else { return nil }
        return frame
    }
    static func focus(_ window: Win) {
        if control, let node = element(window) {
            AXUIElementSetAttributeValue(node,kAXMainAttribute as CFString,kCFBooleanTrue)
            AXUIElementPerformAction(node,kAXRaiseAction as CFString)
        } else { raise(window) }
        NSRunningApplication(processIdentifier:window.pid)?.activate()
    }
    /// Asks the window server to bring one window of an app forward. It goes to the desktop the window is on.
    private static func raise(_ window: Win) {
        let library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight",RTLD_LAZY)
        guard let find = dlsym(UnsafeMutableRawPointer(bitPattern:-2),"GetProcessForPID"), let front = dlsym(library,"_SLPSSetFrontProcessWithOptions") else { return }
        var serial = ProcessSerialNumber()
        guard unsafeBitCast(find,to:(@convention(c) (pid_t,UnsafeMutablePointer<ProcessSerialNumber>) -> OSStatus).self)(window.pid,&serial) == noErr else { return }
        _ = unsafeBitCast(front,to:(@convention(c) (UnsafeMutablePointer<ProcessSerialNumber>,CGWindowID,UInt32) -> CGError).self)(&serial,window.id,0x200)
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
