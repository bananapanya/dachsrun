import AppKit
import Combine
import Quartz
import SwiftUI

final class RunPanel: NSPanel {
    private let interactive: Bool
    private let model: RunModel
    override var canBecomeKey: Bool { interactive }
    override var canBecomeMain: Bool { false }
    init(_ model: RunModel, interactive: Bool = true) {
        self.interactive = interactive
        self.model = model
        super.init(contentRect:CGRect(x:0,y:0,width:RootView.width,height:RootView.height(0,false)),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        title = "DachsRun"
        isFloatingPanel = true
        isOpaque = false
        isReleasedWhenClosed = false
        backgroundColor = .clear
        hidesOnDeactivate = false
        hasShadow = true
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.transient,.ignoresCycle]
        animationBehavior = .none
        let view = NSHostingView(rootView:RootView(model:model,live:interactive))
        view.sizingOptions = []
        contentView = view
    }
    /// The search field stays where it is while the list below it grows and shrinks. A menu is the acts of one row.
    /// A list that is longer than the settings allow scrolls.
    func fit(_ rows: Int, menu: Bool = false) {
        let height = RootView.height(menu ? rows : min(rows,model.prefs.rows),menu), width = RootView.width
        guard frame.height != height || frame.width != width else { return }
        // A window that changes its size stays centred where it was.
        setFrame(CGRect(x:round(frame.midX-width/2),y:frame.maxY-height,width:width,height:height),display:true)
        invalidateShadow()
    }
    /// High enough that a full list still fits below. In the middle, a full list has as much room above as below.
    func place() {
        guard let area = Screen.pointer?.visibleFrame else { center(); return }
        let full = RootView.height(model.prefs.rows,false), wanted = model.prefs.place == .middle ? area.midY+full/2 : area.maxY-area.height*0.2
        let top = min(area.maxY-20,max(wanted,area.minY+full+20))
        setFrameTopLeftPoint(CGPoint(x:round(area.midX-frame.width/2),y:round(top)))
    }
    func focusSearch() {
        func find(_ view: NSView) -> FindField? { view as? FindField ?? view.subviews.lazy.compactMap(find).first }
        if let contentView, let field = find(contentView), field.currentEditor() == nil { makeFirstResponder(field) }
    }
}

/// A list as tall as it needs to be, or previews over most of the display. Sized before it is shown, so that the windows can be laid out at once.
final class OverviewPanel: NSPanel {
    private let interactive: Bool
    override var canBecomeKey: Bool { interactive }
    override var canBecomeMain: Bool { false }
    init(_ model: OverviewModel, interactive: Bool = true) {
        self.interactive = interactive
        super.init(contentRect:CGRect(x:0,y:0,width:900,height:600),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        title = "DachsRun 열린 창"
        isFloatingPanel = true
        isOpaque = false
        isReleasedWhenClosed = false
        backgroundColor = .clear
        hidesOnDeactivate = false
        hasShadow = true
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.transient,.ignoresCycle]
        animationBehavior = .none
        let view = NSHostingView(rootView:OverviewView(model:model,live:interactive))
        view.sizingOptions = []
        contentView = view
    }
    private static let around = OverviewView.bar+OverviewView.foot+2
    /// The most room a list may take.
    private var most: CGFloat = 600
    /// The room for the windows, after the panel has taken its place.
    func place(_ showing: Showing) -> CGSize {
        let area = (isVisible ? screen : Screen.pointer)?.visibleFrame ?? CGRect(x:0,y:0,width:1200,height:800)
        if showing == .list {
            most = round(area.height*0.8)-Self.around
            setFrame(CGRect(x:round(area.midX-OverviewView.list/2),y:round(area.maxY-area.height*0.1-frame.height),width:OverviewView.list,height:frame.height),display:false)
            return CGSize(width:frame.width,height:most)
        }
        setFrame(area.insetBy(dx:round(area.width*0.05),dy:round(area.height*0.05)),display:true)
        return CGSize(width:frame.width,height:frame.height-Self.around)
    }
    /// The search field stays where it is while the list grows and shrinks.
    func fit(_ spread: Spread) {
        guard spread.showing == .list else { return }
        let height = min(most,max(spread.height,Spread.row+2*Spread.edge))+Self.around
        if frame.height != height { setFrame(CGRect(x:frame.minX,y:frame.maxY-height,width:frame.width,height:height),display:true) }
        invalidateShadow()
    }
    func focusSearch() {
        func find(_ view: NSView) -> FindField? { view as? FindField ?? view.subviews.lazy.compactMap(find).first }
        if let contentView, let field = find(contentView), field.currentEditor() == nil { makeFirstResponder(field) }
    }
}

enum Screen {
    static var pointer: NSScreen? { NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation,$0.frame,false) } ?? .main }
}

@main
final class DachsRun: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var model: RunModel!
    private var panel: RunPanel!
    private var settings: NSWindow?
    private var item: NSStatusItem?
    private let hotkey = Hotkey(1), windowsKey = Hotkey(2), clipsKey = Hotkey(3)
    private var clips: ClipModel!
    private var clipPanel: ClipPanel!
    private var watcher: ClipWatcher!
    /// Where the clips are kept, and the name their key has in the keychain.
    private var vault: (folder: URL, service: String) = (Vault.home(),VaultKey.service)
    private var opened = false
    private let overview = OverviewModel()
    private var spread: OverviewPanel!
    private var capture: Task<Void,Never>?
    private var monitor: Any?
    private var watching: AnyCancellable?, watchingWindows: AnyCancellable?, watchingUpdate: AnyCancellable?
    private var toastPanel: NSPanel?
    private let files = FileSearch()
    private let look = Glance()
    private var updateDot: UpdateDot?
    private var idle: Timer?
    private var carrying = false

    static func main() {
        let app = NSApplication.shared, delegate = DachsRun()
        if CommandLine.arguments.contains("--stand") { Checks.stand(); return }
        app.setActivationPolicy(.accessory)
        app.mainMenu = editingMenu()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
    /// Never shown. The search field takes its editing keys from here.
    static func editingMenu() -> NSMenu {
        let menu = NSMenu(), edit = NSMenu(title:"편집"), window = NSMenu(title:"윈도우")
        for (title,action,key) in [("실행 취소",Selector(("undo:")),"z"),("실행 복귀",Selector(("redo:")),"Z"),("오려두기",#selector(NSText.cut(_:)),"x"),
                                   ("복사하기",#selector(NSText.copy(_:)),"c"),("붙여넣기",#selector(NSText.paste(_:)),"v"),("전체 선택",#selector(NSText.selectAll(_:)),"a")] {
            edit.addItem(withTitle:title,action:action,keyEquivalent:key)
        }
        window.addItem(withTitle:"닫기",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        for part in [edit,window] { menu.addItem(withTitle:part.title,action:nil,keyEquivalent:"").submenu = part }
        return menu
    }
    private static func argument(_ name: String) -> String? {
        let all = CommandLine.arguments
        return all.firstIndex(of:name).flatMap { $0+1 < all.count ? all[$0+1] : nil }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if CommandLine.arguments.contains("--check") { Checks.run(Self.argument("--check")); exit(0) }
        if let out = Self.argument("--render-demo") { Demo.render(URL(fileURLWithPath:out,isDirectory:true)); return }
        // A trial run has its own settings and habits.
        let trial = CommandLine.arguments.contains("--trial")
        let store = trial ? UserDefaults(suiteName:"com.bananapanya.dachsrun.trial") ?? .standard : .standard
        model = RunModel(store:store)
        panel = RunPanel(model)
        panel.delegate = self
        model.close = { [weak self] in self?.hide() }
        model.openSettings = { [weak self] in self?.showSettings() }
        model.act = { [weak self] in self?.act($0,$1) }
        model.find = { [files] in files.find($0,$1) }
        model.running = { Self.running($0).isEmpty == false }
        model.look = Outside.read
        model.readTabs = Tabs.read
        model.readOpen = OpenApps.read
        model.readWindows = OpenWindows.read
        Theme.use(model.prefs)
        model.changed = { [weak self] old in self?.apply(old) }
        model.choosingKey = { [weak self] choosing in
            guard let self else { return }
            if choosing { for key in [self.hotkey,self.windowsKey,self.clipsKey] { _ = key.install(.off) } } else { self.installKey() }
        }
        vault = (Vault.home(trial:trial),VaultKey.service + (trial ? ".trial" : ""))
        clips = ClipModel(history:ClipHistory(vault:nil),board:.general)
        clips.days = model.prefs.clipDays
        clipPanel = ClipPanel(clips)
        clipPanel.delegate = self
        watcher = ClipWatcher(.general)
        watcher.found = { [weak self] in self?.clips.take($0) }
        watcher.refused = { [weak self] in self?.toast("50MB보다 크거나 읽지 못한 항목이라 기록하지 않았습니다") }
        clips.wrote = { [weak self] in self?.watcher.skip($0) }
        clips.close = { [weak self] in self?.hideClips() }
        clips.toast = { [weak self] in self?.toast($0) }
        clips.openSettings = { [weak self] in self?.model.pane = .clips; self?.showSettings() }
        clips.enable = { [weak self] in self?.model.prefs.clips = true }
        // Give the app underneath a moment to become the key window again.
        clips.press = { DispatchQueue.main.asyncAfter(deadline:.now()+0.06) { Paster.press() } }
        clipsKey.pressed = { [weak self] in guard let self else { return }; if self.clipPanel.isVisible { self.hideClips() } else { self.showClips() } }
        if model.prefs.clips { startClips() }
        let prune = Timer.scheduledTimer(withTimeInterval:3600,repeats:true) { [weak self] _ in if self?.model.prefs.clips == true { self?.clips.prune() } }
        prune.tolerance = 300
        watching = model.$shown.combineLatest(model.$menu).sink { [weak self] shown,menu in self?.panel.fit(menu?.count ?? shown.count,menu:menu != nil) }
        hotkey.pressed = { [weak self] in self?.toggle() }
        spread = OverviewPanel(overview)
        spread.delegate = self
        overview.close = { [weak self] in self?.hideWindows() }
        overview.focus = { [weak self] in self?.go($0) }
        watchingWindows = overview.$spread.sink { [weak self] in self?.spread.fit($0) }
        overview.turned = { [weak self] in
            guard let self else { return }
            self.model.prefs.showing = self.overview.showing
            self.overview.fit(self.spread.place(self.overview.showing))
            self.takePictures()
        }
        overview.move = { [weak self] in self?.move($0,to:$1) ?? false }
        overview.carry = { [weak self] in self?.carry($0,to:$1) }
        overview.reload = { [weak self] in DispatchQueue.main.asyncAfter(deadline:.now()+0.4) { self?.readWindows() } }
        windowsKey.pressed = { [weak self] in guard let self else { return }; if self.spread.isVisible { self.hideWindows() } else { self.showWindows() } }
        monitor = NSEvent.addLocalMonitorForEvents(matching:.keyDown) { [weak self] event in
            guard let self else { return event }
            if self.spread.isVisible, event.window === self.spread {
                let open = (self.spread.firstResponder as? NSTextView)?.hasMarkedText() == true
                return self.overview.key(Int(event.keyCode),event.modifierFlags,composing:open,repeated:event.isARepeat) ? nil : event
            }
            if self.clipPanel.isVisible, event.window === self.clipPanel {
                let editor = self.clipPanel.firstResponder as? NSTextView
                return self.clips.key(Int(event.keyCode),event.modifierFlags,composing:editor?.hasMarkedText() == true,repeated:event.isARepeat,
                                      marked:(editor?.selectedRange().length ?? 0) > 0) ? nil : event
            }
            guard self.panel.isVisible, event.window === self.panel else { return event }
            let editor = self.panel.firstResponder as? NSTextView, range = editor?.selectedRange() ?? NSRange()
            return self.model.key(Int(event.keyCode),event.modifierFlags,composing:editor?.hasMarkedText() == true,repeated:event.isARepeat,
                                  marked:range.length > 0,ended:range.length == 0 && range.location >= (editor?.string.utf16.count ?? 0)) ? nil : event
        }
        NSApp.appearance = model.prefs.look.appearance
        makeItem()
        installKey()
        model.load()
        if let problem = UserDefaults.standard.string(forKey:"lastUpdateError") {
            // Shown apart from the status, which the first automatic check replaces.
            model.updater.lastFailure = "지난 업데이트 실패 · " + problem
            UserDefaults.standard.removeObject(forKey:"lastUpdateError")
        }
        watchingUpdate = model.updater.$available.combineLatest(model.updater.$staged).receive(on:RunLoop.main).sink { [weak self] available,staged in
            self?.markUpdate(available != nil || staged)
            self?.waitForIdle(staged)
        }
        model.updater.probe()
        model.updater.schedule(model.prefs.autoUpdate)
        // After an update the app comes back the way it was: in the menu bar, with no window in the way.
        if CommandLine.arguments.contains(UpdatePackage.relaunchFlag) {
            store.set(true,forKey:"launched")
            toast("DachsRun \(UpdatePackage.current) 업데이트 완료")
        } else if !store.bool(forKey:"launched") || trial {
            store.set(true,forKey:"launched")
            show()
        }
    }
    func applicationWillTerminate(_ notification: Notification) {
        guard model != nil else { return }
        // What was just copied is on disk before the app is gone.
        clips.history.settle()
        model.updater.installOnQuit()
    }
    // The quick look asks whoever is in front for the file to show.
    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { true }
    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) { panel.dataSource = look }
    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) { panel.dataSource = nil }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { if model != nil { show() }; return true }

    private func apply(_ old: Preferences) {
        let now = model.prefs
        if now.key != old.key || now.windows != old.windows || now.clipKey != old.clipKey || now.clips != old.clips { installKey(); markItem() }
        if now.clips != old.clips { if now.clips { startClips() } else { stopClips() } }
        if now.clipDays != old.clipDays { clips.days = now.clipDays }
        if model.prefs.look != old.look { NSApp.appearance = model.prefs.look.appearance }
        let stamp = Theme.stamp
        Theme.use(now)
        if Theme.stamp != stamp {
            // The other windows read the looks when they are drawn, so they are drawn again.
            overview.objectWillChange.send(); clips.objectWillChange.send()
            updateDot?.needsDisplay = true
            // The shadow follows the corners, which are drawn a moment later.
            DispatchQueue.main.async { [weak self] in for window in [self?.panel,self?.spread,self?.clipPanel] { window?.invalidateShadow() } }
        }
        if now.scale != old.scale || now.rows != old.rows || now.place != old.place {
            panel.fit(model.menu?.count ?? model.shown.count,menu:model.menu != nil)
            if panel.isVisible { panel.place() }
        }
        if model.prefs.autoUpdate != old.autoUpdate { model.updater.schedule(model.prefs.autoUpdate) }
    }
    private func installKey() {
        let prefs = model.prefs
        /// A key that another one of these already has is not taken a second time.
        func other(_ key: Shortcut, _ hotkey: Hotkey, _ name: String, besides: [(String,Shortcut)]) -> String {
            guard !key.isOff, let same = besides.first(where:{ $0.1 == key }) else { return install(key,hotkey,name) }
            _ = hotkey.install(.off)
            return "\(name): \(same.0) 같은 단축키입니다. 다른 키를 고르세요."
        }
        let first = install(prefs.key,hotkey,"검색"), second = other(prefs.windows,windowsKey,"열린 창 보기",besides:[("검색과",prefs.key)])
        // Only while copies are kept, so that the key stays with whatever else uses it.
        let third = other(prefs.clips ? prefs.clipKey : .off,clipsKey,"클립보드 기록",besides:[("검색과",prefs.key),("열린 창 보기와",prefs.windows)])
        if model.keyNote != first { model.keyNote = first }
        if model.windowsNote != second { model.windowsNote = second }
        if model.clipNote != third { model.clipNote = third }
    }
    private func install(_ key: Shortcut, _ hotkey: Hotkey, _ name: String) -> String {
        !hotkey.install(key) ? "\(name): \(key.label)를 쓸 수 없습니다. 다른 앱이 쓰고 있을 수 있습니다. 다른 키를 고르세요."
            : key.system ? "\(name): macOS가 \(key.label)를 쓰고 있습니다. 시스템 설정의 키보드 단축키에서 끄거나 다른 키를 고르세요." : ""
    }

    // MARK: - Doing

    private func act(_ entry: Entry, _ how: Act) {
        if let errand = model.outside.errand(entry,how,model.prefs) { run(errand); return }
        if how == .nick { model.nickname(entry); return }
        if case .window(let window) = entry.action, how != .open { arrange(window,how); return }
        if how != .open {
            switch (how,entry.file) {
            case (.reveal,let url?): NSWorkspace.shared.activateFileViewerSelecting([url])
            case (.look,let url?): look.show(url)
            case (.path,let url?): copy(url.path,"경로를 복사했습니다")
            case (.quit,let url?):
                let open = Self.running(url)
                // The app may still ask about what is not saved, and stay.
                toast(!open.isEmpty && !open.map({ $0.terminate() }).contains(false) ? "‘\(entry.title)’에 종료를 요청했습니다" : "‘\(entry.title)’ 종료하지 못했습니다")
            case (.copy,let url?):
                // As Finder copies it: the file for a folder, its name for a text.
                let item = NSPasteboardItem()
                item.setString(url.absoluteString,forType:.fileURL)
                item.setString(url.lastPathComponent,forType:.string)
                NSPasteboard.general.clearContents()
                toast(NSPasteboard.general.writeObjects([item]) ? "‘\(entry.title)’ 복사했습니다" : "복사하지 못했습니다")
            case (.copy,nil): if let text = entry.text { copy(text,"주소를 복사했습니다") }
            default: break
            }
            return
        }
        switch entry.action {
        case .app(let url):
            let how = NSWorkspace.OpenConfiguration()
            how.activates = true
            NSWorkspace.shared.openApplication(at:url,configuration:how) { [weak self] _,problem in
                guard let problem else { return }
                DispatchQueue.main.async { self?.toast("‘\(entry.title)’ 앱을 열지 못했습니다 · " + problem.localizedDescription) }
            }
        case .pane(let id): open(URL(string:"x-apple.systempreferences:" + id)!)
        case .file(let url): open(url)
        // An address or a question is an errand, and was run above.
        case .open, .ask: break
        case .windows: showWindows()
        case .clips: showClips()
        case .copy(let text): copy(text,"\(entry.title) 복사했습니다")
        case .power(let power): if let problem = power.run() { toast(problem) }
        case .settings: showSettings()
        case .update: checkUpdates()
        case .leave: NSApp.terminate(nil)
        case .tab(let tab): if !tab.show() { toast("그 탭으로 가지 못했습니다. 이미 닫혔을 수 있습니다") }
        case .window(let window): go(window)
        case .snap(let snap): if let problem = Reach.lay(Reach.current(),snap) { toast(problem) }
        case .looks: model.pane = .look; showSettings()
        case .skin(let skin): model.prefs.skin = skin; toast("‘\(skin.name)’ 테마로 바꿨습니다")
        case .look(let look): model.prefs.look = look; toast("밝기를 ‘\(look.name)’\(Hangul.toward(look.name)) 바꿨습니다")
        }
    }
    private func copy(_ text: String, _ done: String) {
        NSPasteboard.general.clearContents()
        toast(NSPasteboard.general.setString(text,forType:.string) ? done : "복사하지 못했습니다")
    }
    /// By its identifier, as the list knows it: Safari runs from another place than the one it is found at.
    private static func running(_ url: URL) -> [NSRunningApplication] {
        let bundle = Bundle(url:url)?.bundleIdentifier
        return NSWorkspace.shared.runningApplications.filter { app in bundle.map { $0 == app.bundleIdentifier } ?? (app.bundleURL?.standardizedFileURL.path == url.standardizedFileURL.path) }
    }
    private func open(_ url: URL) { if !NSWorkspace.shared.open(url) { toast("열지 못했습니다") } }
    /// Opens an address or a question where it was worked out to go. A private window is asked of the browser as it is started.
    private func run(_ errand: Errand) {
        if let problem = errand.problem { toast(problem); return }
        let place = errand.app.isEmpty ? nil : NSWorkspace.shared.urlForApplication(withBundleIdentifier:errand.app)
        if !errand.app.isEmpty, place == nil { toast("여는 앱을 찾지 못했습니다"); return }
        var note: String?
        if let text = errand.copies {
            NSPasteboard.general.clearContents()
            guard NSPasteboard.general.setString(text,forType:.string) else { toast("질문을 복사하지 못했습니다"); return }
            note = "질문을 복사했습니다. ⌘V로 붙여넣으세요"
        }
        let how = NSWorkspace.OpenConfiguration()
        how.activates = true
        let done: (NSRunningApplication?,Error?) -> Void = { [weak self] _,problem in
            DispatchQueue.main.async { if let text = problem.map({ "열지 못했습니다 · " + $0.localizedDescription }) ?? note { self?.toast(text) } }
        }
        switch (errand.url,place) {
        case (let url?,let place?):
            if let flag = errand.flag {
                // A browser that is open hands these words to itself and opens the window there.
                how.arguments = [flag,url.absoluteString]
                how.createsNewApplicationInstance = true
                NSWorkspace.shared.openApplication(at:place,configuration:how,completionHandler:done)
            } else { NSWorkspace.shared.open([url],withApplicationAt:place,configuration:how,completionHandler:done) }
        case (let url?,nil): NSWorkspace.shared.open(url,configuration:how,completionHandler:done)
        case (nil,let place?): NSWorkspace.shared.openApplication(at:place,configuration:how,completionHandler:done)
        case (nil,nil): break
        }
    }

    // MARK: - Windows

    private func go(_ window: Win) {
        if window.state == .docked, !Reach.control { Reach.askControl(); toast("최소화한 창을 꺼내려면 시스템 설정의 ‘\(Paster.permission)’에서 DachsRun을 허용하세요"); return }
        if !Reach.focus(window) { toast("‘\(window.name)’ 창은 이미 닫혔습니다") }
        else if !Reach.control { toast("고른 창을 맨 앞에 놓으려면 시스템 설정의 ‘\(Paster.permission)’에서 DachsRun을 허용하세요") }
    }
    /// Puts a window somewhere and goes to it, or closes it.
    private func arrange(_ window: Win, _ how: Act) {
        guard Reach.control else { Reach.askControl(); toast("창을 옮기거나 닫으려면 시스템 설정의 ‘\(Paster.permission)’에서 DachsRun을 허용하세요"); return }
        guard let snap = how.snap else {
            if how == .shut, !Reach.close(window) { toast("‘\(window.name)’ 창을 닫지 못했습니다") }
            return
        }
        guard Reach.focus(window) else { toast("‘\(window.name)’ 창은 이미 닫혔습니다"); return }
        // A window on its way out of the Dock takes no new place yet.
        DispatchQueue.main.asyncAfter(deadline:.now()+(window.state == .shown ? 0 : 0.6)) { [weak self] in
            if let problem = Reach.lay(Reach.element(window),snap) { self?.toast(problem) }
        }
    }
    private func toggle() { if panel.isVisible { hide() } else { show() } }
    private func show() {
        // The window on its way would lose the keys that carry it.
        guard !carrying else { return }
        hideClips()
        Icons.forget()
        model.show()
        panel.fit(model.shown.count)
        panel.place()
        look.close()
        panel.makeKeyAndOrderFront(nil)
        DispatchQueue.main.async { [weak self] in self?.panel.focusSearch() }
    }
    private func hide() { if panel.isVisible { panel.orderOut(nil); model.forget() } }
    func windowDidResignKey(_ notification: Notification) { if notification.object as? NSWindow === panel { hide() }
        if notification.object as? NSWindow === spread { hideWindows() }
        if notification.object as? NSWindow === clipPanel { hideClips() }
    }

    // MARK: - Clipboard

    /// Opens the history with its key, once. Nothing asks the keychain before copies are kept.
    private func startClips() {
        clips.on = true
        if !opened {
            opened = true
            do {
                let history = ClipHistory(vault:try Vault.open(vault.folder,service:vault.service))
                history.failed = { [weak self] in self?.toast("복사한 것을 저장하지 못했습니다 · " + $0.localizedDescription) }
                clips.use(history)
            } catch VaultKey.Failure.keychain(let status) {
                clips.warning = "키체인을 열지 못했습니다(오류 \(status)). 복사한 것은 앱을 끌 때까지만 남습니다"
            } catch { clips.warning = "기록 폴더를 열지 못했습니다. 복사한 것은 앱을 끌 때까지만 남습니다" }
        }
        watcher.start()
        checkBoard()
    }
    private func stopClips() {
        clips.on = false
        watcher.stop()
    }
    /// Every clip, whether or not this run has opened them.
    private func clearClips() {
        clips.clear()
        if !clips.history.saved { Vault.wipe(vault.folder) }
    }
    /// macOS can ask before each read, or refuse. Then copies would go missing without a word.
    private func checkBoard() {
        guard #available(macOS 15.4,*) else { return }
        let text = "macOS가 클립보드 읽기를 막고 있습니다. 시스템 설정의 개인정보 보호 및 보안에서 DachsRun을 허용하세요"
        if NSPasteboard.general.accessBehavior == .alwaysDeny { if clips.warning == nil { clips.warning = text } }
        else if clips.warning == text { clips.warning = nil }
    }
    private func showClips() {
        guard !carrying else { return }
        hide()
        hideWindows()
        clips.access = Reach.control
        if clips.on { watcher.look(); checkBoard() }
        clips.show()
        clipPanel.place()
        clipPanel.makeKeyAndOrderFront(nil)
        DispatchQueue.main.async { [weak self] in self?.clipPanel.focusSearch() }
    }
    private func hideClips() {
        guard clipPanel.isVisible else { return }
        clipPanel.orderOut(nil)
        clips.rest()
    }
    private func showWindows() {
        guard !carrying else { return }
        hide()
        hideClips()
        let showing = model.prefs.showing, size = spread.place(showing), desks = Desks.read()
        overview.names = Dictionary(model.catalog.compactMap { if case .app(let url) = $0.action { return (url.path,$0.fields) } else { return nil } },uniquingKeysWith:{ a,_ in a })
        overview.control = Reach.control
        overview.seeing = Reach.pictures
        overview.show(desks,Desks.windows(desks),in:size,showing)
        spread.makeKeyAndOrderFront(nil)
        DispatchQueue.main.async { [weak self] in self?.spread.focusSearch() }
        takePictures()
    }
    private func readWindows() {
        guard spread.isVisible, overview.dragged == nil else { return }
        let desks = Desks.read()
        overview.update(desks,Desks.windows(desks),in:spread.place(overview.showing))
    }
    private func takePictures() {
        capture?.cancel()
        // A list shows no pictures, so none are taken.
        guard overview.seeing, overview.showing == .previews else { return }
        capture = Reach.pictures(Set(overview.everyone),side:900) { [weak self] id,image in
            if self?.spread.isVisible == true { self?.overview.pictures[id] = image }
        }
    }
    private func hideWindows() {
        guard spread.isVisible else { return }
        spread.orderOut(nil)
        capture?.cancel()
        overview.cancelDrag()
        overview.pictures = [:]
    }
    /// The overview steps aside, as it would lie over the window, and comes back with the outcome.
    private func carry(_ window: Win, to desk: Desk) {
        guard !carrying else { return }
        carrying = true
        let place = desk.title(overview.displays)
        hideWindows()
        Task { @MainActor in
            let problem = await Carry.run(window,to:desk)
            carrying = false
            showWindows()
            if overview.windows.contains(where:{ $0.id == window.id }) { overview.selected = window.id }
            overview.note = problem.map { "‘\(window.name)’ 창을 옮기지 못했습니다 · " + $0 } ?? "‘\(window.name)’ 창을 \(place)\(Hangul.toward(place)) 옮겼습니다"
        }
    }
    /// To the other display. The window keeps its place there as far as it fits.
    private func move(_ window: Win, to desk: Desk) -> Bool {
        guard let from = Reach.area(CGPoint(x:window.bounds.midX,y:window.bounds.midY)), let to = Desks.area(desk) else { return false }
        return Reach.move(window,to:Reach.fit(window.bounds,from:from,to:to))
    }
    private func showSettings() {
        if settings == nil {
            let window = NSWindow(contentRect:CGRect(origin:.zero,size:SettingsView.size),styleMask:[.titled,.closable],backing:.buffered,defer:false)
            window.title = "DachsRun 설정"
            window.isReleasedWhenClosed = false
            settings = window
        }
        // Made again each time, so that the login item is current. So are the browsers that can be chosen.
        model.load(after:5)
        clips.access = Reach.control
        settings?.contentView = NSHostingView(rootView:SettingsView(model:model,updater:model.updater,clips:clips,held:clips.history.saved ? nil : Vault.holds(vault.folder),
                                                                    clear:{ [weak self] in self?.clearClips() }))
        if settings?.isVisible != true { settings?.center() }
        NSApp.activate()
        settings?.makeKeyAndOrderFront(nil)
    }
    private func toast(_ text: String) {
        toastPanel?.orderOut(nil)
        let label = Text(text).font(Theme.font(13)).lineLimit(2).multilineTextAlignment(.center).padding(.horizontal,16).padding(.vertical,10)
            .sheet(10)
        let size = NSHostingController(rootView:label).sizeThatFits(in:CGSize(width:492,height:200))
        let hud = NSPanel(contentRect:CGRect(x:0,y:0,width:size.width.rounded(.up),height:size.height.rounded(.up)),
                          styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        hud.backgroundColor = .clear
        hud.isOpaque = false
        hud.level = .popUpMenu
        hud.ignoresMouseEvents = true
        hud.hidesOnDeactivate = false
        hud.isReleasedWhenClosed = false
        hud.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.transient,.ignoresCycle]
        let view = NSHostingView(rootView:label)
        view.sizingOptions = []
        hud.contentView = view
        if let area = Screen.pointer?.visibleFrame { hud.setFrameOrigin(CGPoint(x:area.midX-hud.frame.width/2,y:area.maxY-100)) }
        hud.orderFrontRegardless()
        NSAccessibility.post(element:NSApp as Any,notification:.announcementRequested,userInfo:[.announcement:text,.priority:NSAccessibilityPriorityLevel.medium.rawValue])
        toastPanel = hud
        DispatchQueue.main.asyncAfter(deadline:.now()+2.2) { hud.orderOut(nil) }
    }

    // MARK: - Menu bar

    private func makeItem() {
        let item = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName:"dog",accessibilityDescription:"DachsRun")
        item.button?.target = self
        item.button?.action = #selector(pressItem(_:))
        item.button?.sendAction(on:[.leftMouseUp,.rightMouseUp])
        self.item = item
        markItem()
    }
    private func markItem() { item?.button?.toolTip = "DachsRun" + (model.prefs.key.isOff ? "" : " · \(model.prefs.key.label)") + " · 우클릭으로 메뉴 열기" }
    @objc private func pressItem(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        guard event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true else { toggle(); return }
        hide()
        item?.menu = makeMenu()
        sender.performClick(nil)
        item?.menu = nil
    }
    private func makeMenu() -> NSMenu {
        let menu = NSMenu(), help = NSMenu(title:"도움말")
        menu.autoenablesItems = false
        @discardableResult func add(_ title: String, _ action: Selector, _ url: URL? = nil, to target: NSMenu? = nil) -> NSMenuItem {
            let entry = (target ?? menu).addItem(withTitle:title,action:action,keyEquivalent:"")
            entry.target = self
            entry.representedObject = url
            return entry
        }
        if let version = model.updater.pendingVersion {
            let notice = add("새 버전 \(version) 설치 후 재시작",#selector(installUpdate))
            notice.isEnabled = !model.updater.installing
            notice.image = NSImage(systemSymbolName:"arrow.down.circle",accessibilityDescription:nil)
            menu.addItem(.separator())
        }
        add("검색 열기",#selector(openSearch))
        add("열린 창 보기",#selector(openWindows))
        add("클립보드 기록",#selector(openClips))
        menu.addItem(.separator())
        add("설정…",#selector(openSettings))
        menu.addItem(.separator())
        add("DachsRun 사용 설명서",#selector(openLink(_:)),ProjectLink.repository.appendingPathComponent("blob/main/README.md"),to:help)
        add("웹사이트",#selector(openLink(_:)),ProjectLink.website,to:help)
        add("GitHub",#selector(openLink(_:)),ProjectLink.repository,to:help)
        help.addItem(.separator())
        add("문제 신고 및 기능 제안",#selector(openLink(_:)),ProjectLink.issues,to:help)
        add("후원하기",#selector(openLink(_:)),ProjectLink.sponsor,to:help)
        menu.addItem(withTitle:"도움말",action:nil,keyEquivalent:"").submenu = help
        add("DachsRun에 관하여",#selector(about))
        add("업데이트 확인…",#selector(checkUpdates))
        menu.addItem(.separator())
        add("DachsRun 종료",#selector(quit))
        return menu
    }
    @objc private func openSearch() { show() }
    @objc private func openWindows() { showWindows() }
    @objc private func openClips() { showClips() }
    @objc private func openSettings() { showSettings() }
    @objc private func openLink(_ sender: NSMenuItem) { if let url = sender.representedObject as? URL { NSWorkspace.shared.open(url) } }
    @objc private func about() { AboutPanel.show() }
    @objc private func quit() { NSApp.terminate(nil) }

    // MARK: - Updates

    @objc private func checkUpdates() {
        model.pane = .update
        showSettings()
        model.updater.check()
    }
    /// The settings show the progress, and the reason when this copy cannot be replaced.
    @objc private func installUpdate() {
        model.pane = .update
        showSettings()
        model.updater.update()
    }
    private func markUpdate(_ known: Bool) {
        guard let button = item?.button, known != (updateDot != nil) else { return }
        if !known { updateDot?.removeFromSuperview(); updateDot = nil; return }
        let dot = UpdateDot()
        dot.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(dot)
        NSLayoutConstraint.activate([dot.widthAnchor.constraint(equalToConstant:6),dot.heightAnchor.constraint(equalToConstant:6),
                                     dot.topAnchor.constraint(equalTo:button.topAnchor,constant:3),dot.trailingAnchor.constraint(equalTo:button.trailingAnchor,constant:-2)])
        updateDot = dot
    }
    /// An update found by the automatic check is put in place when nobody is at the Mac, and nothing of DachsRun is open.
    private func waitForIdle(_ waiting: Bool) {
        guard waiting != (idle != nil) else { return }
        idle?.invalidate()
        idle = nil
        guard waiting else { return }
        let timer = Timer(timeInterval:30,repeats:true) { [weak self] _ in
            guard let self, self.model.updater.waitingForIdle, !self.panel.isVisible, !self.spread.isVisible, !self.clipPanel.isVisible, self.settings?.isVisible != true,
                  Self.idleTime() >= 300 else { return }
            self.model.updater.install()
        }
        timer.tolerance = 10
        RunLoop.main.add(timer,forMode:.common)
        idle = timer
    }
    static func idleTime() -> TimeInterval {
        guard let any = CGEventType(rawValue:~0) else { return 0 }
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState,eventType:any)
    }
}

/// On the menu bar icon while a newer version is known.
private final class UpdateDot: NSView {
    override init(frame: NSRect) { super.init(frame:frame); wantsLayer = true }
    required init?(coder: NSCoder) { nil }
    override var wantsUpdateLayer: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func updateLayer() {
        layer?.cornerRadius = 3
        effectiveAppearance.performAsCurrentDrawingAppearance { layer?.backgroundColor = (Theme.skin.system && Theme.tint == .system ? .controlAccentColor : Theme.color(\.accent)).cgColor }
    }
}
