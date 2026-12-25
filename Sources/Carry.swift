import AppKit
import Carbon.HIToolbox

/// Takes a window to a desktop that is not shown, or from one. macOS lets no other app do that, so this does what a hand would:
/// hold the window by its title bar and switch desktops with the keys for it. The desktop that was shown comes back afterwards.
@MainActor
enum Carry {
    struct Problem: Error { let text: String }
    /// The desktops to pass from one to the other on the same display, and which way.
    nonisolated static func way(_ desks: [Desk], _ from: UInt64, _ to: UInt64) -> Int? {
        guard let a = desks.first(where:{ $0.id == from }), let b = desks.first(where:{ $0.id == to }), a.display == b.display else { return nil }
        let row = desks.filter { $0.display == a.display }.map(\.id)
        return row.firstIndex(of:to)!-row.firstIndex(of:from)!
    }
    /// Places in the title bar without a button or a tab: above the yellow button, then right of the green one.
    nonisolated static func grips(_ window: CGRect, _ yellow: CGRect?, _ green: CGRect?) -> [CGPoint] {
        var all = [CGPoint]()
        if let yellow { all.append(CGPoint(x:yellow.midX,y:window.minY+max(4,(yellow.minY-window.minY)/2))) }
        if let green { all.append(CGPoint(x:green.maxX+6,y:green.midY)) }
        return all.filter(window.contains)
    }

    private static let source = CGEventSource(stateID:.hidSystemState)
    private static func mouse(_ kind: CGEventType, _ point: CGPoint) {
        let event = CGEvent(mouseEventSource:source,mouseType:kind,mouseCursorPosition:point,mouseButton:.left)
        // Without this a click could count as one with Control held.
        event?.flags = []
        event?.post(tap:.cghidEventTap)
    }
    private static func press(_ key: Desks.Switch) async {
        for down in [true,false] {
            let event = CGEvent(keyboardEventSource:source,virtualKey:key.code,keyDown:down)
            event?.flags = key.flags
            event?.post(tap:.cghidEventTap)
            await rest(0.02)
        }
        // The keys above leave Control held for whatever is clicked next.
        let up = CGEvent(keyboardEventSource:source,virtualKey:CGKeyCode(kVK_Control),keyDown:false)
        up?.type = .flagsChanged
        up?.flags = []
        up?.post(tap:.cghidEventTap)
    }
    private static func rest(_ seconds: Double) async { try? await Task.sleep(nanoseconds:UInt64(seconds*1_000_000_000)) }
    private static func until(_ limit: Double, _ done: () -> Bool) async -> Bool {
        let end = Date().addingTimeInterval(limit)
        while Date() < end { if done() { return true }; await rest(0.015) }
        return done()
    }
    private static func shown(_ display: Int) -> UInt64? { Desks.read().first { $0.display == display && $0.shown }?.id }

    /// Switches one display to a desktop, one step at a time as the keys do.
    private static func go(_ display: Int, _ desk: UInt64, holding: CGWindowID? = nil) async throws {
        for _ in 0..<32 {
            let desks = Desks.read()
            guard let now = desks.first(where:{ $0.display == display && $0.shown })?.id, let way = way(desks,now,desk) else { throw Problem(text:t("데스크탑을 찾지 못했습니다","The desktop was not found")) }
            if way == 0 { return }
            guard let key = Desks.key(way > 0) else { throw Problem(text:t("시스템 설정의 키보드 단축키에서 Mission Control의 ‘왼쪽 Space로 이동’과 ‘오른쪽 Space로 이동’을 켜세요","Turn on “Move left a space” and “Move right a space” under Keyboard Shortcuts › Mission Control in System Settings")) }
            if holding == nil, let area = Desks.area(desks.first { $0.id == now }!) {
                // The keys work on the display the pointer is on.
                let pointer = CGEvent(source:nil)?.location ?? .zero
                if !area.contains(pointer) { mouse(.mouseMoved,CGPoint(x:area.midX,y:area.midY)); await rest(0.06) }
            }
            await press(key)
            guard await until(1.5,{ let new = shown(display); return new != nil && new != now }) else { throw Problem(text:t("데스크탑을 바꾸지 못했습니다","The desktop could not be switched")) }
            if let holding {
                guard await until(1,{ Desks.place(holding) == shown(display) }) else { throw Problem(text:t("창이 따라오지 않았습니다","The window did not come along")) }
            }
            await rest(0.3)
        }
        throw Problem(text:t("데스크탑을 바꾸지 못했습니다","The desktop could not be switched"))
    }
    /// Presses the mouse on the title bar and moves it until the window comes along. Returns where the pointer is.
    private static func take(_ window: Win) async throws -> CGPoint {
        Reach.focus(window)
        await rest(0.25)
        guard let bounds = Desks.bounds(window.id) else { throw Problem(text:t("창이 닫혔습니다","The window has been closed")) }
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        for grip in grips(bounds,Reach.button(window,kAXMinimizeButtonAttribute),Reach.button(window,kAXZoomButtonAttribute)) {
            mouse(.mouseMoved,grip)
            await rest(0.06)
            // Whatever else lies there must not be clicked.
            guard NSWindow.windowNumber(at:CGPoint(x:grip.x,y:top-grip.y),belowWindowWithWindowNumber:0) == Int(window.id) else { continue }
            mouse(.leftMouseDown,grip)
            await rest(0.08)
            var point = grip
            for step in 1...16 {
                point.x = grip.x+CGFloat(min(step,10))*2
                mouse(.leftMouseDragged,point)
                await rest(0.02)
                if step >= 4, let now = Desks.bounds(window.id), now.minX != bounds.minX, now.size == bounds.size { return point }
            }
            mouse(.leftMouseDragged,grip)
            mouse(.leftMouseUp,grip)
            await rest(0.1)
        }
        throw Problem(text:t("창의 제목 막대를 잡지 못했습니다","The title bar of the window could not be held"))
    }

    /// Nil when the window has arrived, or what went wrong.
    static func run(_ window: Win, to desk: Desk) async -> String? {
        let first = Desks.read(), pointer = CGEvent(source:nil)?.location, before = NSWorkspace.shared.frontmostApplication
        guard let from = first.first(where:{ $0.id == window.desk }), !from.full, !desk.full, first.contains(where:{ $0.id == desk.id }) else { return t("전체 화면은 옮길 수 없습니다","Full screen windows cannot be moved") }
        // Keys and buttons the user still holds would mix with these.
        guard await until(2,{ CGEventSource.flagsState(.combinedSessionState).isDisjoint(with:[.maskCommand,.maskControl,.maskAlternate,.maskShift]) && !CGEventSource.buttonState(.combinedSessionState,button:.left) }) else { return t("키와 마우스 버튼을 놓고 다시 하세요","Let go of the keys and the mouse button and try again") }
        var problem: String?, held: CGPoint?
        do {
            try await go(from.display,from.id)
            if from.display != desk.display {
                guard let bounds = Desks.bounds(window.id), let old = Desks.area(from), let new = Desks.area(desk) else { throw Problem(text:t("모니터를 찾지 못했습니다","The display was not found")) }
                let now = Win(id:window.id,pid:window.pid,app:window.app,title:window.title,bounds:bounds,desk:window.desk,path:window.path)
                guard Reach.move(now,to:Reach.fit(bounds,from:old,to:new)), await until(1,{ Desks.place(window.id) == shown(desk.display) }) else { throw Problem(text:t("다른 모니터로 옮기지 못했습니다","It could not be moved to the other display")) }
            }
            if shown(desk.display) != desk.id {
                held = try await take(window)
                try await go(desk.display,desk.id,holding:window.id)
            }
        } catch { problem = (error as? Problem)?.text ?? error.localizedDescription }
        if let held { mouse(.leftMouseUp,held); await rest(0.15) }
        for old in first where old.shown && (old.display == from.display || old.display == desk.display) { try? await go(old.display,old.id) }
        if let pointer { mouse(.mouseMoved,pointer) }
        // An app whose window has just left would pull its new desktop into view.
        if let before, before.processIdentifier != window.pid { before.activate(); await rest(0.1) }
        return Desks.place(window.id) == desk.id ? nil : problem ?? t("창이 따라오지 않았습니다","The window did not come along")
    }
}
