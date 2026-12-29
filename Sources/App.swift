import AppKit
import Combine
import Quartz
import SwiftUI

final class RunPanel: NSPanel {
    private let interactive: Bool
    private let model: RunModel
    private var watching: AnyCancellable?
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
        watching = model.resized.sink { [weak self] in self?.fit() }
    }
    /// As tall as what the model shows now.
    func fit() { fit(model.menu?.count ?? model.shown.count,menu:model.menu != nil) }
    /// The search field stays where it is while the list below it grows and shrinks. A menu is the acts of one row.
    /// A list that is longer than the settings allow scrolls.
    func fit(_ rows: Int, menu: Bool = false) {
        let height = RootView.height(menu ? rows : min(rows,model.prefs.rows),menu), width = RootView.width
        guard frame.height != height || frame.width != width else { return }
        // A window that changes its size stays centred where it was.
        setFrame(CGRect(x:round(frame.midX-width/2),y:frame.maxY-height,width:width,height:height),display:true)
        invalidateShadow()
    }
    /// High enough that a full list still fits below, and so do the acts, which can be taller. In the middle, a full list has as much room above as below.
    func place() {
        guard let area = Screen.pointer?.visibleFrame else { center(); return }
        let full = RootView.height(model.prefs.rows,false), wanted = model.prefs.place == .middle ? area.midY+full/2 : area.maxY-area.height*0.2
        let top = min(area.maxY-20,max(wanted,area.minY+max(full,RootView.height(Act.most,true))+20))
        setFrameTopLeftPoint(CGPoint(x:round(area.midX-frame.width/2),y:round(top)))
    }
    /// Marks what came back from the last time, so that typing begins anew and ↩ or → goes on with it.
    func focusSearch(marking: Bool = false) {
        func find(_ view: NSView) -> FindField? { view as? FindField ?? view.subviews.lazy.compactMap(find).first }
        guard let contentView, let field = find(contentView) else { return }
        // The field has the text once the view was laid out.
        if marking { contentView.layoutSubtreeIfNeeded() }
        if field.currentEditor() == nil { makeFirstResponder(field) }
        if marking { field.currentEditor()?.selectAll(nil) }
    }
    /// A right click on a row, or one with ⌃, shows its acts. Everywhere else it stays what it is, as in the search field.
    override func sendEvent(_ event: NSEvent) {
        guard event.type == .rightMouseDown || event.type == .leftMouseDown && event.modifierFlags.contains(.control),
              let contentView, let row = RightClick.Spot.under(event.locationInWindow,in:contentView) else { super.sendEvent(event); return }
        row.action()
    }
}

/// A list as tall as it needs to be, or previews over most of the display. Sized before it is shown, so that the windows can be laid out at once.
final class OverviewPanel: NSPanel {
    private let interactive: Bool
    private let model: OverviewModel
    private var watching: AnyCancellable?
    override var canBecomeKey: Bool { interactive }
    override var canBecomeMain: Bool { false }
    init(_ model: OverviewModel, interactive: Bool = true) {
        self.interactive = interactive
        self.model = model
        super.init(contentRect:CGRect(x:0,y:0,width:900,height:600),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        title = t("DachsRun 열린 창","DachsRun Open Windows")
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
        watching = model.resized.sink { [weak self] in self?.fit() }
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
        setFrame(area.insetBy(dx:round(area.width*0.05),dy:round(area.height*0.05)),display:false)
        return CGSize(width:frame.width,height:frame.height-Self.around)
    }
    /// The search field stays where it is while the list grows and shrinks.
    func fit() {
        let spread = model.spread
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
    /// The keys of single entries, in the order of the settings.
    private var itemKeys = [Hotkey]()
    private var sync: Sync!
    private var inputs: Inputs!
    private var welcome: NSWindow?
    private var alarms: Alarms!
    private var bell: BellPanel?
    private var counter: Timer?, ringer: Timer?
    private var watchingAlarms: AnyCancellable?, watchingBell: AnyCancellable?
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
    private var watchingUpdate: AnyCancellable?, watchingFailure: AnyCancellable?
    private var toastPanel: NSPanel?
    private let files = FileSearch()
    private let look = Glance()
    private var updateDot: UpdateDot?
    private var idle: Timer?
    private var carrying = false
    /// The app in front, when it was asked to quit from the open list, and when that was.
    private var leaving: (apps: [NSRunningApplication], at: Date)?
    /// Scripts and files that are still being worked on.
    private var jobs = 0
    /// Only one picture is taken at a time.
    private var capturing = false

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
        let menu = NSMenu(), edit = NSMenu(title:t("편집","Edit")), window = NSMenu(title:t("윈도우","Window"))
        for (title,action,key) in [(t("실행 취소","Undo"),Selector(("undo:")),"z"),(t("실행 복귀","Redo"),Selector(("redo:")),"Z"),(t("오려두기","Cut"),#selector(NSText.cut(_:)),"x"),
                                   (t("복사하기","Copy"),#selector(NSText.copy(_:)),"c"),(t("붙여넣기","Paste"),#selector(NSText.paste(_:)),"v"),(t("전체 선택","Select All"),#selector(NSText.selectAll(_:)),"a")] {
            edit.addItem(withTitle:title,action:action,keyEquivalent:key)
        }
        window.addItem(withTitle:t("닫기","Close"),action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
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
        model.find = { [files,weak model] in files.drives = model?.prefs.drives == true; files.find($0,$1) }
        model.define = Words.find
        alarms = Alarms(store)
        model.alarms = { [weak self] in self?.alarms.waiting ?? [] }
        model.openScripts = { [weak self] in self?.openScripts() }
        model.say = { Voice.say($0,after:$1) }
        sync = Sync(store)
        inputs = Inputs(store)
        sync.came = { [weak self] in self?.model.prefs = $0 }
        model.running = { Self.running($0).isEmpty == false }
        model.look = Outside.read
        model.readTabs = Tabs.read
        model.readOpen = OpenApps.read
        model.readWindows = OpenWindows.read
        Theme.use(model.prefs)
        model.changed = { [weak self] old in self?.apply(old) }
        model.choosingKey = { [weak self] choosing in
            guard let self else { return }
            if choosing { for key in [self.hotkey,self.windowsKey,self.clipsKey] + self.itemKeys { _ = key.install(.off) } } else { self.installKey(); self.installItemKeys() }
        }
        vault = (Vault.home(trial:trial),VaultKey.service + (trial ? ".trial" : ""))
        clips = ClipModel(history:ClipHistory(vault:nil),board:.general)
        clips.days = model.prefs.clipDays
        clipPanel = ClipPanel(clips)
        clipPanel.delegate = self
        watcher = ClipWatcher(.general)
        watcher.found = { [weak self] in self?.clips.take($0) }
        watcher.refused = { [weak self] in self?.toast(t("50MB보다 크거나 읽지 못한 항목이라 기록하지 않았습니다","Not kept: larger than 50 MB, or it could not be read")) }
        clips.say = { Voice.say($0) }
        overview.say = { Voice.say($0) }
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
        hotkey.pressed = { [weak self] in self?.toggle() }
        spread = OverviewPanel(overview)
        spread.delegate = self
        overview.close = { [weak self] in self?.hideWindows() }
        overview.focus = { [weak self] in self?.go($0) }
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
        NSWorkspace.shared.notificationCenter.addObserver(forName:NSWorkspace.didTerminateApplicationNotification,object:nil,queue:.main) { [weak self] _ in self?.reread() }
        NSApp.appearance = model.prefs.look.appearance
        // Other apps that change the same things come and go, and permissions and shortcuts are changed in System Settings meanwhile.
        for name in [NSWorkspace.didLaunchApplicationNotification,NSWorkspace.didTerminateApplicationNotification,NSWorkspace.didActivateApplicationNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName:name,object:nil,queue:.main) { [weak self] _ in self?.applyInputs() }
        }
        applyInputs()
        makeItem()
        installKey()
        installItemKeys()
        startAlarms()
        model.load()
        sync.look()
        if let problem = UserDefaults.standard.string(forKey:"lastUpdateError") {
            // Shown apart from the status, which the first automatic check replaces.
            model.updater.lastFailure = t("지난 업데이트 실패 · ","The last update failed · ") + problem
            UserDefaults.standard.removeObject(forKey:"lastUpdateError")
        }
        watchingUpdate = model.updater.$available.combineLatest(model.updater.$staged).receive(on:RunLoop.main).sink { [weak self] available,staged in
            self?.markUpdate(available != nil || staged)
            self?.waitForIdle(staged)
        }
        watchingFailure = model.updater.$lastFailure.sink { if $0 != nil { Log.note("update failed") } }
        model.updater.probe()
        model.updater.schedule(model.prefs.autoUpdate)
        // After an update the app comes back the way it was: in the menu bar, with no window in the way.
        if CommandLine.arguments.contains(UpdatePackage.relaunchFlag) {
            store.set(true,forKey:"launched")
            toast(t("DachsRun \(UpdatePackage.current) 업데이트 완료","Updated to DachsRun \(UpdatePackage.current)"))
        } else if !store.bool(forKey:"launched") || trial {
            store.set(true,forKey:"launched")
            _ = Log.fresh(store)
            showWelcome()
            return
        }
        if Log.fresh(store) { toast(t("지난번에 DachsRun이 갑자기 종료됐습니다. ‘문제 신고’를 검색하면 알릴 수 있습니다","DachsRun quit unexpectedly last time. Search for “Report a Problem” to tell us")) }
    }
    func applicationWillTerminate(_ notification: Notification) {
        guard model != nil else { return }
        // What was just copied is on disk before the app is gone.
        clips.history.settle()
        sync.settle()
        inputs.stop()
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
        if now.hots != old.hots { installItemKeys() }
        if now.scroll != old.scroll || now.hangul != old.hangul { applyInputs() }
        sync.changed(now)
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
            panel.fit()
            if panel.isVisible { panel.place() }
        }
        if now.countdown != old.countdown { countDown() }
        if model.prefs.autoUpdate != old.autoUpdate { model.updater.schedule(model.prefs.autoUpdate) }
    }
    private func applyInputs() {
        let state = inputs.apply(model.prefs)
        if model.inputs != state { model.inputs = state }
    }
    private func installKey() {
        let prefs = model.prefs
        /// A key that another one of these already has is not taken a second time.
        func other(_ key: Shortcut, _ hotkey: Hotkey, _ name: String, besides: [(String,Shortcut)]) -> String {
            guard !key.isOff, let same = besides.first(where:{ $0.1 == key }) else { return install(key,hotkey,name) }
            _ = hotkey.install(.off)
            return t("\(name): ‘\(same.0)’에 쓰는 키입니다. 다른 키를 고르세요.","\(name): “\(same.0)” uses this key. Choose another.")
        }
        let first = install(prefs.key,hotkey,t("검색","Search")), second = other(prefs.windows,windowsKey,t("열린 창 보기","Open Windows"),besides:[(t("검색","Search"),prefs.key)])
        // Only while copies are kept, so that the key stays with whatever else uses it.
        let third = other(prefs.clips ? prefs.clipKey : .off,clipsKey,t("클립보드 기록","Clipboard History"),besides:[(t("검색","Search"),prefs.key),(t("열린 창 보기","Open Windows"),prefs.windows)])
        if model.keyNote != first { model.keyNote = first }
        if model.windowsNote != second { model.windowsNote = second }
        if model.clipNote != third { model.clipNote = third }
    }
    /// One for each entry that has a key. They work without the search, so an entry that is gone says so when its key is pressed.
    private func installItemKeys() {
        itemKeys.forEach { _ = $0.install(.off) }
        var taken = [model.prefs.key,model.prefs.windows,model.prefs.clipKey].filter { !$0.isOff }, notes = [String]()
        itemKeys = model.prefs.hots.filter { !$0.key.isOff }.enumerated().compactMap { index,hot in
            // One that came from another Mac may already be in use here.
            guard !taken.contains(hot.key) else { notes.append(t("\(hot.title): 다른 항목과 같은 단축키입니다.","\(hot.title): another item has the same hotkey.")); return nil }
            taken.append(hot.key)
            let key = Hotkey(UInt32(100+index))
            let note = install(hot.key,key,hot.title)
            if !note.isEmpty { notes.append(note) }
            key.pressed = { [weak self] in self?.press(hot) }
            return key
        }
        let note = notes.joined(separator:"\n")
        if model.hotNote != note { model.hotNote = note }
    }
    private func press(_ hot: Hot) {
        guard !carrying else { return }
        guard let entry = model.entry(hot.id) else {
            toast(t("‘\(hot.title)’ 항목을 찾지 못했습니다. 설정 › 단축키에서 고치세요","“\(hot.title)” is no longer there. Change it in Settings › Hotkeys"))
            return
        }
        // Some of them go on in the search.
        if case .type(let start) = entry.action { show(); model.search(start); return }
        // Whatever is open here has the keys, and would be pasted into.
        hide(); hideClips(); hideWindows()
        act(entry,.open)
    }
    private func install(_ key: Shortcut, _ hotkey: Hotkey, _ name: String) -> String {
        !hotkey.install(key) ? t("\(name): \(key.label)를 쓸 수 없습니다. 다른 앱이 쓰고 있을 수 있습니다. 다른 키를 고르세요.","\(name): \(key.label) is not available. Another app may be using it. Choose another.")
            : key.system ? t("\(name): macOS가 \(key.label)를 쓰고 있습니다. 시스템 설정의 키보드 단축키에서 끄거나 다른 키를 고르세요.","\(name): macOS uses \(key.label). Turn it off under Keyboard Shortcuts in System Settings, or choose another.")
            : hotkey.contested ? t("\(name): 다른 앱도 \(key.label)를 쓰고 있습니다. 눌러도 열리지 않으면 그 앱에서 끄거나 다른 키를 고르세요.","\(name): another app also uses \(key.label). If pressing it does nothing, turn it off there or choose another.") : ""
    }

    // MARK: - Doing

    private func act(_ entry: Entry, _ how: Act) {
        if let errand = model.outside.errand(entry,how,model.prefs) { run(errand); return }
        if how == .nick { model.nickname(entry); return }
        if how == .hot { model.addHot(entry); model.pane = .keys; showSettings(); return }
        if case .window(let window) = entry.action, how != .open { arrange(window,how); return }
        if how != .open {
            switch (how,entry.file) {
            case (.reveal,let url?): NSWorkspace.shared.activateFileViewerSelecting([url])
            case (.look,let url?): look.show(url)
            case (.path,let url?): copy(url.path,t("경로를 복사했습니다","Path copied"))
            case (.with,let url?):
                guard let app = FileWork.askApp(url) else { return }
                NSWorkspace.shared.open([url],withApplicationAt:app,configuration:NSWorkspace.OpenConfiguration()) { [weak self] _,problem in
                    if let problem { DispatchQueue.main.async { self?.toast(t("열지 못했습니다 · ","Could not be opened · ") + problem.localizedDescription) } }
                }
            case (.rename,let url?): if let name = FileWork.askName(url) { work(t("이름을 바꾸는 중…","Renaming…")) { let new = try FileWork.rename(url,to:name).lastPathComponent; return t("이름을 ‘\(new)’\(Hangul.toward(new)) 바꿨습니다","Renamed to “\(new)”") } }
            case (.move,let url?): if let folder = FileWork.askFolder(url) { work(t("‘\(url.lastPathComponent)’ 옮기는 중…","Moving “\(url.lastPathComponent)”…")) { _ = try FileWork.move(url,to:folder); return t("‘\(folder.lastPathComponent)’ 폴더로 옮겼습니다","Moved to “\(folder.lastPathComponent)”") } }
            case (.trash,let url?): work(t("휴지통에 넣는 중…","Moving to the Trash…")) { try FileManager.default.trashItem(at:url,resultingItemURL:nil); return t("‘\(entry.title)’ 휴지통에 넣었습니다","“\(entry.title)” is in the Trash") }
            case (.quit,let url?):
                let open = Self.running(url)
                leaving = panel.isVisible && open.contains(where:\.isActive) ? (open,Date()) : nil
                // The app may still ask about what is not saved, and stay.
                toast(!open.isEmpty && !open.map({ $0.terminate() }).contains(false) ? t("‘\(entry.title)’에 종료를 요청했습니다","Asked “\(entry.title)” to quit") : t("‘\(entry.title)’ 종료하지 못했습니다","“\(entry.title)” could not be quit"))
            case (.copy,let url?):
                // As Finder copies it: the file for a folder, its name for a text.
                let item = NSPasteboardItem()
                item.setString(url.absoluteString,forType:.fileURL)
                item.setString(url.lastPathComponent,forType:.string)
                NSPasteboard.general.clearContents()
                toast(NSPasteboard.general.writeObjects([item]) ? t("‘\(entry.title)’ 복사했습니다","Copied “\(entry.title)”") : t("복사하지 못했습니다","Could not be copied"))
            case (.copy,nil): if let text = entry.text { copy(entry.kind == .snip ? Snip.filled(text,copied:NSPasteboard.general.string(forType:.string)) : text,[.snip,.emoji,.word].contains(entry.kind) ? t("복사했습니다","Copied") : t("주소를 복사했습니다","Address copied")) }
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
                DispatchQueue.main.async { self?.toast(t("‘\(entry.title)’ 앱을 열지 못했습니다 · ","“\(entry.title)” could not be opened · ") + problem.localizedDescription) }
            }
        case .pane(let id): open(URL(string:"x-apple.systempreferences:" + id)!)
        case .file(let url): open(url)
        // An address or a question is an errand, and was run above.
        case .open, .ask: break
        case .windows: showWindows()
        case .clips: showClips()
        case .copy(let text): copy(text,t("\(entry.title) 복사했습니다","Copied \(entry.title)"))
        case .power(let power): if let problem = power.run() { toast(problem) }
        case .settings: showSettings()
        case .update: checkUpdates()
        case .leave: NSApp.terminate(nil)
        case .tab(let tab): if !tab.show() { toast(t("그 탭으로 가지 못했습니다. 이미 닫혔을 수 있습니다","That tab could not be reached. It may have been closed")) }
        case .window(let window): go(window)
        case .snap(let snap): if let problem = Reach.lay(Reach.current(),snap) { toast(problem) }
        case .looks: model.pane = .look; showSettings()
        case .control(let control): let text = control.run(); if !text.isEmpty { toast(text) }
        case .capture(let one): capture(one)
        case .volume(let amount): toast(Control.set(amount))
        case .paste(let text): paste(entry.kind == .snip ? Snip.filled(text,copied:NSPasteboard.general.string(forType:.string)) : text)
        // The search goes on with it and never comes here.
        case .type: break
        case .script(let url,let rest): follow(t("‘\(entry.title)’ 실행 중…","“\(entry.title)” is running…")) { Scripts.run(url,rest,entry.title,$0) }
        case .shortcut(let id): follow(t("‘\(entry.title)’ 실행 중…","“\(entry.title)” is running…")) { Shortcuts.run(id,entry.title,$0) }
        case .scripts: openScripts()
        case .welcome: showWelcome()
        case .report: report()
        case .word(let word,_): if let page = Words.page(word) { open(page) }
        case .alarm(let wanted):
            guard let alarm = wanted.alarm(), alarm.due > Date() else { toast(t("이미 지난 시각입니다","That time has passed")); return }
            let clock = Alarm.clock(alarm.due)
            toast(alarms.add(alarm) ? t("‘\(alarm.title)’ \(clock)에 알립니다","“\(alarm.title)” rings at \(clock)") : t("타이머는 \(Alarms.most)개까지 맞출 수 있습니다","There can be \(Alarms.most) timers at most"))
        case .unset(let id): if let alarm = alarms.remove(id) { toast(t("‘\(alarm.title)’ 껐습니다","“\(alarm.title)” is off")) }
        case .skin(let skin): model.prefs.skin = skin; toast(t("‘\(skin.name)’ 테마로 바꿨습니다","Theme changed to “\(skin.name)”"))
        case .look(let look): model.prefs.look = look; toast(t("밝기를 ‘\(look.name)’\(Hangul.toward(look.name)) 바꿨습니다","Appearance changed to “\(look.name)”"))
        }
    }
    /// Starts something that answers when it is done, and says so when that takes a while.
    private func follow(_ waits: String, _ start: (@escaping (String) -> Void) -> Void) {
        var over = false
        jobs += 1
        start { [weak self] text in over = true; self?.jobs -= 1; self?.toast(text) }
        DispatchQueue.main.asyncAfter(deadline:.now()+1.5) { [weak self] in if !over { self?.toast(waits) } }
    }
    /// Takes a picture of the screen. The user may choose for as long as they like, so nothing is said until it is done.
    private func capture(_ one: Capture) {
        guard one != .tools else { open(Capture.app); return }
        guard !capturing else { return }
        guard Reach.pictures else {
            _ = CGRequestScreenCaptureAccess()
            toast(t("캡처하려면 시스템 설정의 ‘화면 기록’에서 DachsRun을 허용하세요","To capture the screen, allow DachsRun under “Screen Recording” in System Settings"))
            return
        }
        guard let screen = Screen.pointer, let first = NSScreen.screens.first else { return }
        let place = Capture.place(screen.frame,first.frame.maxY)
        // Nothing of DachsRun should be in the picture, and the search has only just been closed.
        toastPanel?.orderOut(nil)
        capturing = true
        jobs += 1
        DispatchQueue.main.asyncAfter(deadline:.now()+0.2) { [weak self] in
            guard let self else { return }
            one.run(self.model.prefs.pictures,place) { [weak self] text in
                self?.capturing = false
                self?.jobs -= 1
                if let text { self?.toast(text) }
            }
        }
    }
    /// Does something to a file and says how it went. One that goes to another disk is copied there, which may take minutes.
    private func work(_ waits: String, _ job: @escaping () throws -> String) {
        follow(waits) { done in
            DispatchQueue.global(qos:.userInitiated).async {
                let text: String
                do { text = try job() } catch { text = t("하지 못했습니다 · ","That did not work · ") + error.localizedDescription }
                DispatchQueue.main.async { done(text) }
            }
        }
    }
    /// Into the app that was in use, or onto the clipboard when that is not allowed.
    private func paste(_ text: String) {
        NSPasteboard.general.clearContents()
        guard NSPasteboard.general.setString(text,forType:.string) else { toast(t("복사하지 못했습니다","Could not be copied")); return }
        // It is one of the texts kept here already, so it is no new copy.
        watcher.skip(NSPasteboard.general.changeCount)
        guard Paster.able else { toast(t("복사했습니다 · ⌘V로 붙여넣으세요","Copied · paste it with ⌘V")); return }
        DispatchQueue.main.asyncAfter(deadline:.now()+0.06) { Paster.press() }
    }
    private func openScripts() {
        do { try FileManager.default.createDirectory(at:Scripts.folder,withIntermediateDirectories:true); open(Scripts.folder) }
        catch { toast(t("폴더를 만들지 못했습니다 · ","The folder could not be made · ") + error.localizedDescription) }
    }
    /// Puts what helps on the clipboard and opens the page for it. The user reads it and sends it, or not.
    private func report() {
        copy(Log.report(model.prefs),t("버전과 오류 정보를 복사했습니다. 확인한 뒤 신고 글에 붙여넣으세요","Version and error details are copied. Read them, then paste them into the report"))
        if let last = Log.crashes().first { NSWorkspace.shared.activateFileViewerSelecting([last]) }
        open(ProjectLink.issues.appendingPathComponent("new"))
    }
    private func showWelcome() {
        hide()
        if welcome == nil {
            let window = NSWindow(contentRect:CGRect(origin:.zero,size:WelcomeView.size),styleMask:[.titled,.closable],backing:.buffered,defer:false)
            window.title = t("처음 안내","Welcome")
            window.isReleasedWhenClosed = false
            welcome = window
        }
        welcome?.setContentSize(WelcomeView.size)
        welcome?.contentView = NSHostingView(rootView:WelcomeView(model:model,attempt:{ [weak self] in self?.show(); self?.model.search($0) },done:{ [weak self] in self?.welcome?.close(); self?.show() }))
        if welcome?.isVisible != true { welcome?.center() }
        NSApp.activate()
        welcome?.makeKeyAndOrderFront(nil)
    }
    private func copy(_ text: String, _ done: String) {
        NSPasteboard.general.clearContents()
        toast(NSPasteboard.general.setString(text,forType:.string) ? done : t("복사하지 못했습니다","Could not be copied"))
    }
    /// By its identifier, as the list knows it: Safari runs from another place than the one it is found at.
    private static func running(_ url: URL) -> [NSRunningApplication] {
        let bundle = Bundle(url:url)?.bundleIdentifier
        return NSWorkspace.shared.runningApplications.filter { app in bundle.map { $0 == app.bundleIdentifier } ?? (app.bundleURL?.standardizedFileURL.path == url.standardizedFileURL.path) }
    }
    private func open(_ url: URL) { if !NSWorkspace.shared.open(url) { toast(t("열지 못했습니다","Could not be opened")) } }
    /// Opens an address or a question where it was worked out to go. A private window is asked of the browser as it is started.
    private func run(_ errand: Errand) {
        if let problem = errand.problem { toast(problem); return }
        let place = errand.app.isEmpty ? nil : NSWorkspace.shared.urlForApplication(withBundleIdentifier:errand.app)
        if !errand.app.isEmpty, place == nil { toast(t("여는 앱을 찾지 못했습니다","No app was found to open it")); return }
        var note: String?
        if let text = errand.copies {
            NSPasteboard.general.clearContents()
            guard NSPasteboard.general.setString(text,forType:.string) else { toast(t("질문을 복사하지 못했습니다","The question could not be copied")); return }
            note = t("질문을 복사했습니다. ⌘V로 붙여넣으세요","The question is copied. Paste it with ⌘V")
        }
        let how = NSWorkspace.OpenConfiguration()
        how.activates = true
        let done: (NSRunningApplication?,Error?) -> Void = { [weak self] _,problem in
            DispatchQueue.main.async { if let text = problem.map({ t("열지 못했습니다 · ","Could not be opened · ") + $0.localizedDescription }) ?? note { self?.toast(text) } }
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

    // MARK: - Timers

    private func startAlarms() {
        alarms.rang = { [weak self] due in
            self?.sound()
            let text = due.map(\.title).joined(separator:", ")
            NSAccessibility.post(element:NSApp as Any,notification:.announcementRequested,userInfo:[.announcement:text,.priority:NSAccessibilityPriorityLevel.high.rawValue])
        }
        watchingAlarms = alarms.$waiting.receive(on:DispatchQueue.main).sink { [weak self] _ in self?.countDown() }
        watchingBell = alarms.$ringing.receive(on:DispatchQueue.main).sink { [weak self] _ in self?.ring() }
        alarms.start()
    }
    /// The time left of the next one, beside the icon in the menu bar.
    private func countDown() {
        counter?.invalidate()
        counter = nil
        let now = Date(), next = model.prefs.countdown ? alarms.waiting.first : nil, text = next?.count(now)
        if let item { Self.count(text,on:item) }
        guard let next else { return }
        // With the second that is shown, or now and then while there is nothing to show yet.
        let left = next.due.timeIntervalSince(now), part = left.truncatingRemainder(dividingBy:1)
        let timer = Timer(timeInterval:text == nil ? min(60,max(1,left-3599)) : max(0.05,part)+0.01,repeats:false) { [weak self] _ in self?.countDown() }
        RunLoop.main.add(timer,forMode:.common)
        counter = timer
    }
    static func count(_ text: String?, on item: NSStatusItem) {
        guard let button = item.button, button.title != text ?? "" else { return }
        button.font = .monospacedDigitSystemFont(ofSize:NSFont.systemFontSize(for:.small),weight:.medium)
        button.title = text ?? ""
        button.imagePosition = text == nil ? .imageOnly : .imageLeading
        item.length = text == nil ? NSStatusItem.squareLength : NSStatusItem.variableLength
    }
    /// Shows what rings until it was seen.
    private func ring() {
        guard !alarms.ringing.isEmpty else { ringer?.invalidate(); ringer = nil; bell?.orderOut(nil); return }
        let panel = bell ?? BellPanel(alarms)
        bell = panel
        panel.fit()
        panel.orderFrontRegardless()
    }
    /// For half a minute, or until nothing rings any more.
    private func sound() {
        ringer?.invalidate()
        var left = 12
        let timer = Timer(timeInterval:2.5,repeats:true) { timer in
            left -= 1
            if left > 0 { NSSound(named:"Glass")?.play() } else { timer.invalidate() }
        }
        NSSound(named:"Glass")?.play()
        RunLoop.main.add(timer,forMode:.common)
        ringer = timer
    }
    @objc private func stopAlarm(_ sender: NSMenuItem) { if let id = sender.representedObject as? String { alarms.remove(id) } }

    // MARK: - Windows

    private func go(_ window: Win) {
        if window.state == .docked, let problem = Reach.refusal(window.pid,t("최소화한 창을 꺼내려면 시스템 설정의 ‘\(Paster.permission)’에서 DachsRun을 허용하세요","To bring back a minimized window, allow DachsRun under “\(Paster.permission)” in System Settings")) { toast(problem); return }
        if !Reach.focus(window) { toast(t("‘\(window.name)’ 창은 이미 닫혔습니다","The window “\(window.name)” has been closed")) }
        else if let excuse = Reach.excuse(window.pid,t("고른 창을 맨 앞에 놓으려면 시스템 설정의 ‘\(Paster.permission)’에서 DachsRun을 허용하세요","To bring the chosen window to the front, allow DachsRun under “\(Paster.permission)” in System Settings")) { toast(excuse) }
    }
    /// Puts a window somewhere and goes to it, or closes it.
    private func arrange(_ window: Win, _ how: Act) {
        if let problem = Reach.refusal(window.pid,t("창을 옮기거나 닫으려면 시스템 설정의 ‘\(Paster.permission)’에서 DachsRun을 허용하세요","To move or close windows, allow DachsRun under “\(Paster.permission)” in System Settings")) { hide(); toast(problem); return }
        guard let snap = how.snap else {
            if how == .shut, !Reach.close(window) { toast(t("‘\(window.name)’ 창을 닫지 못했습니다","The window “\(window.name)” could not be closed")) }
            // One that asks whether to save is still there after that, and stays in the list.
            DispatchQueue.main.asyncAfter(deadline:.now()+0.4) { [weak self] in self?.reread() }
            return
        }
        guard Reach.focus(window) else { toast(t("‘\(window.name)’ 창은 이미 닫혔습니다","The window “\(window.name)” has been closed")); return }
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
        sync.look()
        model.show()
        panel.fit()
        panel.place()
        look.close()
        panel.makeKeyAndOrderFront(nil)
        DispatchQueue.main.async { [weak self] in guard let self else { return }; self.panel.focusSearch(marking:self.model.returned) }
    }
    private func reread() { if panel.isVisible { model.reread() } }
    private func hide() { if panel.isVisible { panel.orderOut(nil); model.forget() } }
    /// When the app in front quits, macOS gives the keys to the next one. If that was asked for here, the list takes them back.
    private func loseKeys() {
        guard let leaving, Date().timeIntervalSince(leaving.at) < 5 else { hide(); return }
        DispatchQueue.main.asyncAfter(deadline:.now()+0.15) { [weak self] in
            guard let self, self.panel.isVisible, !self.panel.isKeyWindow else { return }
            // One that is still there has something to ask, and any other change was made by the user.
            guard leaving.apps.allSatisfy(\.isTerminated) else { self.hide(); return }
            self.leaving = nil
            self.panel.makeKeyAndOrderFront(nil)
            self.panel.focusSearch()
        }
    }
    func windowDidResignKey(_ notification: Notification) { if notification.object as? NSWindow === panel { loseKeys() }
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
                history.failed = { [weak self] in self?.toast(t("복사한 것을 저장하지 못했습니다 · ","Your copies could not be saved · ") + $0.localizedDescription) }
                clips.use(history)
            } catch VaultKey.Failure.keychain(let status) {
                Log.note("keychain \(status)")
                clips.warning = t("키체인을 열지 못했습니다(오류 \(status)). 복사한 것은 앱을 끌 때까지만 남습니다","The keychain could not be opened (error \(status)). Copies are kept only until DachsRun quits")
            } catch { clips.warning = t("기록 폴더를 열지 못했습니다. 복사한 것은 앱을 끌 때까지만 남습니다","The history folder could not be opened. Copies are kept only until DachsRun quits") }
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
        let text = t("macOS가 클립보드 읽기를 막고 있습니다. 시스템 설정의 개인정보 보호 및 보안에서 DachsRun을 허용하세요","macOS keeps DachsRun from reading the clipboard. Allow it under Privacy & Security in System Settings")
        if NSPasteboard.general.accessBehavior == .alwaysDeny { if clips.warning == nil { clips.warning = text } }
        else if clips.warning == text { clips.warning = nil }
    }
    private func showClips() {
        guard !carrying else { return }
        hide()
        hideWindows()
        clips.access = Paster.able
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
        // The mouse and the keys that do it go to no app in particular.
        if let problem = Reach.refusal(t("창을 옮기려면 시스템 설정의 ‘\(Paster.permission)’에서 DachsRun을 허용하세요","To move windows, allow DachsRun under “\(Paster.permission)” in System Settings")) { hideWindows(); toast(problem); return }
        guard !carrying else { return }
        carrying = true
        let place = desk.title(overview.displays)
        hideWindows()
        Task { @MainActor in
            let problem = await Carry.run(window,to:desk)
            carrying = false
            showWindows()
            if overview.windows.contains(where:{ $0.id == window.id }) { overview.selected = window.id }
            overview.note = problem.map { t("‘\(window.name)’ 창을 옮기지 못했습니다 · ","The window “\(window.name)” could not be moved · ") + $0 } ?? t("‘\(window.name)’ 창을 \(place)\(Hangul.toward(place)) 옮겼습니다","Moved “\(window.name)” to \(place)")
        }
    }
    /// To the other display. The window keeps its place there as far as it fits.
    private func move(_ window: Win, to desk: Desk) -> Bool {
        if let problem = Reach.refusal(window.pid,t("창을 옮기려면 시스템 설정의 ‘\(Paster.permission)’에서 DachsRun을 허용하세요","To move windows, allow DachsRun under “\(Paster.permission)” in System Settings")) { toast(problem); return false }
        guard let from = Reach.area(CGPoint(x:window.bounds.midX,y:window.bounds.midY)), let to = Desks.area(desk) else { return false }
        return Reach.move(window,to:Reach.fit(window.bounds,from:from,to:to))
    }
    private func showSettings() {
        if settings == nil {
            let window = NSWindow(contentRect:CGRect(origin:.zero,size:SettingsView.size),styleMask:[.titled,.closable],backing:.buffered,defer:false)
            window.title = t("DachsRun 설정","DachsRun Settings")
            window.isReleasedWhenClosed = false
            settings = window
        }
        // Made again each time, so that the login item is current. So are the browsers that can be chosen.
        model.load(after:5)
        settings?.contentView = NSHostingView(rootView:SettingsView(model:model,updater:model.updater,clips:clips,held:clips.history.saved ? nil : Vault.holds(vault.folder),
                                                                    clear:{ [weak self] in self?.clearClips() },
                                                                    share:{ [weak self] in self?.share($0) },shared:sync.folder))
        if settings?.isVisible != true { settings?.center() }
        NSApp.activate()
        settings?.makeKeyAndOrderFront(nil)
    }
    /// Settings that are already in the folder are taken over. Otherwise the ones here go there.
    private func share(_ folder: URL?) {
        sync.folder = folder
        guard let folder else { return }
        if Sync.holds(folder) { sync.look() } else { sync.changed(model.prefs,after:0) }
    }
    /// Long enough to be read. Some of these say what to do.
    static func lasts(_ text: String) -> Double { min(8,max(2.2,1+Double(text.count)/(Hangul.has(text) ? 13 : 22))) }
    private func toast(_ text: String) {
        toastPanel?.orderOut(nil)
        let label = Text(text).font(Theme.font(13)).lineLimit(3).multilineTextAlignment(.center).padding(.horizontal,16).padding(.vertical,10)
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
        DispatchQueue.main.asyncAfter(deadline:.now()+Self.lasts(text)) { hud.orderOut(nil) }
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
    private func markItem() { item?.button?.toolTip = "DachsRun" + (model.prefs.key.isOff ? "" : " · \(model.prefs.key.label)") + t(" · 우클릭으로 메뉴 열기"," · right-click for the menu") }
    @objc private func pressItem(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        guard event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true else { toggle(); return }
        hide()
        item?.menu = makeMenu()
        sender.performClick(nil)
        item?.menu = nil
    }
    private func makeMenu() -> NSMenu {
        let menu = NSMenu(), help = NSMenu(title:t("도움말","Help"))
        menu.autoenablesItems = false
        @discardableResult func add(_ title: String, _ action: Selector, _ url: URL? = nil, to target: NSMenu? = nil) -> NSMenuItem {
            let entry = (target ?? menu).addItem(withTitle:title,action:action,keyEquivalent:"")
            entry.target = self
            entry.representedObject = url
            return entry
        }
        if let version = model.updater.pendingVersion {
            let notice = add(t("새 버전 \(version) 설치 후 재시작","Install \(version) and Restart"),#selector(installUpdate))
            notice.isEnabled = !model.updater.installing
            notice.image = NSImage(systemSymbolName:"arrow.down.circle",accessibilityDescription:nil)
            menu.addItem(.separator())
        }
        add(t("검색 열기","Open Search"),#selector(openSearch))
        add(t("열린 창 보기","Open Windows"),#selector(openWindows))
        add(t("클립보드 기록","Clipboard History"),#selector(openClips))
        if !alarms.waiting.isEmpty {
            let list = NSMenu(), now = Date()
            list.autoenablesItems = false
            list.addItem(withTitle:t("누르면 끕니다","Click one to turn it off"),action:nil,keyEquivalent:"").isEnabled = false
            for alarm in alarms.waiting {
                let entry = list.addItem(withTitle:[alarm.title,alarm.left(now),Alarm.clock(alarm.due,now:now)].joined(separator:" · "),action:#selector(stopAlarm(_:)),keyEquivalent:"")
                (entry.target,entry.representedObject) = (self,alarm.id)
            }
            menu.addItem(withTitle:t("타이머 \(alarms.waiting.count)개","Timers (\(alarms.waiting.count))"),action:nil,keyEquivalent:"").submenu = list
        }
        menu.addItem(.separator())
        add(t("설정…","Settings…"),#selector(openSettings))
        menu.addItem(.separator())
        add(t("DachsRun 사용 설명서","DachsRun User Guide"),#selector(openLink(_:)),ProjectLink.repository.appendingPathComponent("blob/main/README.md"),to:help)
        add(t("웹사이트","Website"),#selector(openLink(_:)),ProjectLink.website,to:help)
        add("GitHub",#selector(openLink(_:)),ProjectLink.repository,to:help)
        help.addItem(.separator())
        add(t("문제 신고 및 기능 제안","Report a Problem or Suggest a Feature"),#selector(openReport),to:help)
        add(t("후원하기","Sponsor"),#selector(openLink(_:)),ProjectLink.sponsor,to:help)
        add(t("처음 안내 보기","Show Welcome"),#selector(openWelcome),to:help)
        menu.addItem(withTitle:t("도움말","Help"),action:nil,keyEquivalent:"").submenu = help
        add(t("DachsRun에 관하여","About DachsRun"),#selector(about))
        add(t("업데이트 확인…","Check for Updates…"),#selector(checkUpdates))
        menu.addItem(.separator())
        add(t("DachsRun 종료","Quit DachsRun"),#selector(quit))
        return menu
    }
    @objc private func openSearch() { show() }
    @objc private func openWindows() { showWindows() }
    @objc private func openClips() { showClips() }
    @objc private func openSettings() { showSettings() }
    @objc private func openWelcome() { showWelcome() }
    @objc private func openReport() { report() }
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
            // A question that still waits for its answer, or a script at work, would be cut short.
            guard let self, self.model.updater.waitingForIdle, !self.panel.isVisible, !self.spread.isVisible, !self.clipPanel.isVisible, self.settings?.isVisible != true, self.welcome?.isVisible != true,
                  NSApp.modalWindow == nil, self.jobs == 0, !self.alarms.busy, !self.carrying, Self.idleTime() >= 300 else { return }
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
