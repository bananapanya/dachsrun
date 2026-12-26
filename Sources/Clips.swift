import AppKit
import Carbon.HIToolbox
import SwiftUI

/// The list of what was copied. Nothing is recorded until it is switched on.
final class ClipModel: ObservableObject {
    @Published private(set) var text = ""
    @Published private(set) var shown = [Clip]()
    @Published private(set) var query = Query("")
    @Published var selected: UUID? { didSet { if selected != oldValue { look() } } }
    /// Whether copies are recorded. The settings decide.
    @Published var on = false
    /// Whether ⌘V may be pressed in other apps.
    @Published var access = false
    @Published var warning: String?
    /// The chosen image, read from disk only when it is shown.
    @Published private(set) var picture: (id: UUID, image: NSImage)?
    @Published private(set) var count = 0
    @Published private(set) var bytes = 0
    private(set) var history: ClipHistory
    let board: NSPasteboard
    var days = 30 { didSet { if days != oldValue { prune() } } }
    /// Each clip as the search reads it, kept while the list is open.
    private var fields = [UUID:[[UInt16]]]()
    /// When the list was opened, while it is.
    private var opened: Date?

    var close: () -> Void = {}
    var toast: (String) -> Void = { _ in }
    /// Presses ⌘V in the app underneath.
    var press: () -> Void = {}
    /// Tells the watcher of a change this app made itself.
    var wrote: (Int) -> Void = { _ in }
    var openSettings: () -> Void = {}
    var say: (String) -> Void = { _ in }
    var enable: () -> Void = {}

    init(history: ClipHistory, board: NSPasteboard) {
        self.history = history
        self.board = board
        refresh()
    }
    func use(_ history: ClipHistory) {
        self.history = history
        fields = [:]
        prune()
    }

    // MARK: - The list

    func show() {
        opened = Date()
        text = ""
        let before = selected
        refresh()
        selected = shown.first?.id
        // The picture was let go of when the list closed, and choosing the same row again would not bring it back.
        if selected == before { look() }
    }
    /// Lets go of what only an open list needs.
    func rest() {
        opened = nil
        // With a search left in it, every copy that comes in later would be looked for in all of the history.
        if !text.isEmpty { text = ""; refresh() }
        fields = [:]
        picture = nil
    }
    func search(_ typed: String) {
        guard typed != text else { return }
        text = typed
        refresh()
        selected = shown.first?.id
    }
    private func read(_ clip: Clip) -> [[UInt16]] {
        if let known = fields[clip.id] { return known }
        let made = clip.fields
        fields[clip.id] = made
        return made
    }
    /// Newest first. The other input source is tried only when the words as typed find nothing.
    private func find() -> [Clip] {
        guard !query.isEmpty else { return history.clips }
        func fits(_ clip: Clip, other: Bool) -> Bool {
            let texts = read(clip)
            return zip(query.terms,query.other).allSatisfy { term,second in
                texts.contains { term.find(in:$0) != nil } || (other && second.map { word in texts.contains { word.find(in:$0) != nil } } == true)
            }
        }
        let direct = history.clips.filter { fits($0,other:false) }
        return direct.isEmpty ? history.clips.filter { fits($0,other:true) } : direct
    }
    private func refresh() {
        query = Query(text)
        shown = find()
        count = history.clips.count
        bytes = history.bytes
        if !shown.contains(where:{ $0.id == selected }) { selected = shown.first?.id }
    }
    var chosen: Clip? { shown.first { $0.id == selected } }
    private func look() {
        guard let clip = chosen, clip.kind == .image else { picture = nil; return }
        guard picture?.id != clip.id else { return }
        picture = nil
        let history = history
        DispatchQueue.global(qos:.userInitiated).async { [weak self] in
            guard let data = history.payload(clip)?.first?.values.first, let image = NSImage(data:data) else { return }
            DispatchQueue.main.async { if self?.selected == clip.id { self?.picture = (clip.id,image) } }
        }
    }

    // MARK: - Taking and keeping

    func take(_ captured: Captured) {
        let untouched = selected == shown.first?.id, clip = history.add(captured)
        fields[clip.id] = nil
        prune()
        // Copied just before the list opened and taken in just after, it is what ↩ is meant for. A row chosen by hand stays, and so does the first one when copies come in later.
        if untouched, let opened, captured.clip.used <= opened { selected = shown.first?.id }
    }
    func prune() {
        history.prune(days:days)
        refresh()
    }
    func clear() {
        history.clear()
        rest()
        refresh()
    }
    func step(_ delta: Int) {
        guard let index = shown.firstIndex(where:{ $0.id == selected }) else { selected = shown.first?.id; return }
        selected = shown[min(shown.count-1,max(0,index+delta))].id
        if let clip = chosen { say(clip.brief + (clip.pinned ? t(", 고정",", pinned") : "") + ", " + t("\(shown.count)개 중 \((shown.firstIndex(of:clip) ?? 0)+1)번째","\((shown.firstIndex(of:clip) ?? 0)+1) of \(shown.count)")) }
    }
    func pin() {
        guard let clip = chosen else { return }
        history.update(clip.id) { $0.pinned.toggle() }
        refresh()
    }
    func remove() {
        guard let clip = chosen, let index = shown.firstIndex(of:clip) else { return }
        let next = index+1 < shown.count ? shown[index+1].id : index > 0 ? shown[index-1].id : nil
        history.drop([clip.id])
        fields[clip.id] = nil
        refresh()
        selected = next
    }

    // MARK: - Pasting

    private func put(_ clip: Clip, plain: Bool) -> Bool {
        // Without formatting an image is still an image.
        guard let payload = history.payload(clip), let change = Board.write(clip,payload,plain:plain && clip.kind != .image,to:board) else {
            toast(clip.kind == .file ? t("파일이 옮겨졌거나 지워졌습니다","The file was moved or deleted") : t("이 기록을 읽지 못했습니다","This copy could not be read"))
            return false
        }
        wrote(change)
        history.touch(clip.id)
        refresh()
        return true
    }
    /// Puts the clip on the clipboard, closes the list and presses ⌘V, or says how to go on when that is not allowed.
    func paste(_ index: Int? = nil, plain: Bool = false) {
        guard let clip = index.map({ shown.indices.contains($0) ? shown[$0] : nil }) ?? chosen, put(clip,plain:plain) else { return }
        close()
        if access { press() } else { toast(t("복사했습니다 · ⌘V로 붙여넣으세요","Copied · paste it with ⌘V")) }
    }
    func copy() {
        guard let clip = chosen, put(clip,plain:false) else { return }
        close()
        toast(t("복사했습니다","Copied"))
    }

    /// True when the key was used. Marked says that letters are selected in the field.
    func key(_ code: Int, _ flags: NSEvent.ModifierFlags, composing: Bool = false, repeated: Bool = false, marked: Bool = false) -> Bool {
        let held = flags.intersection([.command,.option,.control,.shift])
        if held == .command, code == kVK_ANSI_Comma { close(); openSettings(); return true }
        guard on else {
            guard !composing, held.isEmpty else { return false }
            switch code {
            case kVK_Return, kVK_ANSI_KeypadEnter: if !repeated { enable() }
            case kVK_Escape: close()
            default: return false
            }
            return true
        }
        if held == .command {
            let numbers = [kVK_ANSI_1,kVK_ANSI_2,kVK_ANSI_3,kVK_ANSI_4,kVK_ANSI_5,kVK_ANSI_6,kVK_ANSI_7,kVK_ANSI_8,kVK_ANSI_9]
            if let index = numbers.firstIndex(of:code) { if !repeated { paste(index) }; return true }
            switch code {
            // With letters marked in the field, ⌘C copies those.
            case kVK_ANSI_C: guard !marked, chosen != nil else { return false }; if !repeated { copy() }
            case kVK_ANSI_P: if !repeated { pin() }
            // Nothing brings a clip back, so a held key removes only one.
            case kVK_Delete, kVK_ForwardDelete: if !repeated { remove() }
            case kVK_UpArrow: selected = shown.first?.id
            case kVK_DownArrow: selected = shown.last?.id
            default: return false
            }
            return true
        }
        guard !composing else { return false }
        if held == .control {
            switch code {
            case kVK_ANSI_N: step(1); return true
            case kVK_ANSI_P: step(-1); return true
            default: return false
            }
        }
        switch (code,held) {
        case (kVK_DownArrow,[]), (kVK_Tab,[]): step(1)
        case (kVK_UpArrow,[]), (kVK_Tab,.shift): step(-1)
        case (kVK_PageDown,[]): step(ClipView.page)
        case (kVK_PageUp,[]): step(-ClipView.page)
        // A held ↩ must not paste the same thing over and over.
        case (kVK_Return,[]), (kVK_ANSI_KeypadEnter,[]): if !repeated { paste() }
        case (kVK_Return,.shift), (kVK_ANSI_KeypadEnter,.shift): if !repeated { paste(plain:true) }
        case (kVK_Escape,[]): if text.isEmpty { close() } else { search("") }
        default: return false
        }
        return true
    }
}

final class ClipPanel: NSPanel {
    private let interactive: Bool
    override var canBecomeKey: Bool { interactive }
    override var canBecomeMain: Bool { false }
    init(_ model: ClipModel, interactive: Bool = true) {
        self.interactive = interactive
        super.init(contentRect:CGRect(origin:.zero,size:ClipView.size),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        title = t("DachsRun 클립보드 기록","DachsRun Clipboard History")
        isFloatingPanel = true
        isOpaque = false
        isReleasedWhenClosed = false
        backgroundColor = .clear
        hidesOnDeactivate = false
        hasShadow = true
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.transient,.ignoresCycle]
        animationBehavior = .none
        let view = NSHostingView(rootView:ClipView(model:model,live:interactive))
        view.sizingOptions = []
        contentView = view
    }
    func place() {
        guard let area = Screen.pointer?.visibleFrame else { center(); return }
        let top = min(area.maxY-20,max(area.maxY-area.height*0.2,area.minY+frame.height+20))
        setFrameTopLeftPoint(CGPoint(x:round(area.midX-frame.width/2),y:round(top)))
    }
    func focusSearch() {
        func find(_ view: NSView) -> FindField? { view as? FindField ?? view.subviews.lazy.compactMap(find).first }
        if let contentView, let field = find(contentView), field.currentEditor() == nil { makeFirstResponder(field) }
    }
}

struct ClipRow: View {
    static let height: CGFloat = 40
    let clip: Clip
    let index: Int
    @ObservedObject var model: ClipModel
    @LocalState private var hovering = false
    private var chosen: Bool { model.selected == clip.id }
    var body: some View {
        HStack(spacing:10) {
            Group {
                if clip.kind == .file, let path = clip.files.first { Picture(path:path,size:22) }
                else { Symbol(name:clip.kind.symbol,chosen:chosen,hue:clip.kind == .link ? .blue : clip.kind == .image ? .teal : .plain) }
            }.frame(width:26,height:26)
            Marked(text:clip.brief,query:model.query,chosen:chosen).font(Theme.font(13)).lineLimit(1).truncationMode(.tail)
            Spacer(minLength:4)
            if clip.pinned { Image(systemName:"pin.fill").font(.system(size:10)).foregroundStyle(chosen ? Color.onRowQuiet : .accent).accessibilityLabel(t("고정","Pinned")) }
            if index < 9 {
                Text("⌘\(index+1)").font(Theme.font(11)).monospacedDigit().foregroundStyle(chosen ? Color.onRowQuiet : .muted).accessibilityHidden(true)
            }
        }
        .padding(.horizontal,8).frame(height:Self.height)
        .ground(chosen,hovering)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture(count:2) { model.selected = clip.id; model.paste() }
        .onTapGesture { model.selected = clip.id }
        .accessibilityElement(children:.combine)
        .accessibilityAddTraits(chosen ? [.isButton,.isSelected] : .isButton)
        .accessibilityAction { model.selected = clip.id; model.paste() }
    }
}

struct ClipView: View {
    static let size = CGSize(width:720,height:bar+body+foot+2)
    private static let bar: CGFloat = 60, body: CGFloat = 8*ClipRow.height+16, foot: CGFloat = 34, list: CGFloat = 300
    /// The rows that fit, for Page Up and Page Down.
    static let page = 8
    @ObservedObject var model: ClipModel
    var live = true

    var body: some View {
        VStack(spacing:0) {
            HStack(spacing:12) {
                Image(systemName:"doc.on.clipboard").font(.system(size:18,weight:.medium)).foregroundStyle(Color.muted).accessibilityHidden(true)
                LiveField(text:Binding(get:{ model.text },set:{ model.search($0) }),prompt:t("복사한 것 찾기","Search what you copied"),label:t("클립보드 기록 검색","Search the clipboard history"),size:21,focused:live,editable:live,
                          command:{ model.key(Int($0.keyCode),$0.modifierFlags,repeated:$0.isARepeat) })
                ClearButton(shown:!model.text.isEmpty) { model.search("") }
            }.padding(.horizontal,18).frame(height:Self.bar)
            Rule()
            Group {
                if !model.on { off }
                else if let clip = model.chosen {
                    HStack(spacing:0) {
                        rows.frame(width:Self.list)
                        Rule(upright:true)
                        preview(clip).frame(maxWidth:.infinity,maxHeight:.infinity)
                    }
                } else {
                    words(model.count == 0 ? t("아직 복사한 것이 없습니다","Nothing copied yet") : t("찾은 것이 없습니다","Nothing found"),model.count == 0 ? t("지금부터 복사하는 글, 링크, 이미지, 파일이 여기에 모입니다.","Text, links, images and files you copy from now on are kept here.") : t("초성으로도, 한/영을 잘못 두고 쳐도 찾습니다.","Try fewer letters or another word."))
                }
            }.frame(height:Self.body)
            Rule()
            Foot(height:Self.foot) {
                if !model.on { hint("↩",t("기록 켜기","Turn On History")) }
                else if let warning = model.warning { Text(warning).font(Theme.font(11)).foregroundStyle(Color.orange).lineLimit(1) }
                else if model.chosen != nil {
                    hint("↩",model.access ? t("붙여넣기","Paste") : t("복사","Copy"))
                    if model.access { hint("⇧↩",t("서식 없이","Without formatting")) }
                    hint("⌘C",t("복사만","Copy only"))
                    hint("⌘P",t("고정","Pin"))
                    hint("⌘⌫",t("지우기","Delete"))
                }
                Spacer()
                if model.on, model.count > 0 { Text(t("\(model.count.formatted())개","\(model.count.formatted()) \(model.count == 1 ? "item" : "items")")).font(Theme.font(11)).foregroundStyle(Color.muted) }
                Button { model.close(); model.openSettings() } label: { hint("⌘,",t("설정","Settings")) }.buttonStyle(.plain)
            }
        }
        .frame(width:Self.size.width,height:Self.size.height)
        .sheet()
        .id(Theme.stamp)
    }
    private var rows: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing:0) {
                    ForEach(Array(model.shown.enumerated()),id:\.element.id) { index,clip in ClipRow(clip:clip,index:index,model:model).id(clip.id) }
                }.padding(8)
            }
            .onChange(of:model.selected) { _,chosen in if let chosen { proxy.scrollTo(chosen) } }
        }
    }
    @ViewBuilder private func preview(_ clip: Clip) -> some View {
        VStack(alignment:.leading,spacing:0) {
            Group {
                switch clip.kind {
                case .text, .link:
                    // The start of a long text is enough to know it by.
                    ScrollView { Text(String(clip.text.prefix(4000))).font(Theme.font(12.5)).lineSpacing(3).frame(maxWidth:.infinity,alignment:.leading).padding(14) }
                case .image:
                    if let picture = model.picture, picture.id == clip.id { Image(nsImage:picture.image).resizable().scaledToFit().clipShape(Theme.skin.edge(6)).overlay(Theme.skin.edge(6).strokeBorder(Color.text.opacity(0.12))).padding(14) }
                    else { Color.clear }
                case .file:
                    ScrollView {
                        VStack(alignment:.leading,spacing:8) {
                            ForEach(clip.files.prefix(30),id:\.self) { path in
                                HStack(spacing:8) {
                                    Picture(path:path,size:20)
                                    Text((path as NSString).lastPathComponent).font(Theme.font(12.5)).lineLimit(1).truncationMode(.middle)
                                    Spacer(minLength:6)
                                    Text(Files.place(path,home:NSHomeDirectory())).font(Theme.font(11)).foregroundStyle(Color.muted).lineLimit(1).truncationMode(.head)
                                }
                            }
                        }.padding(14)
                    }
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
            Rule()
            Text(Self.about(clip)).font(Theme.font(11)).foregroundStyle(Color.muted).lineLimit(1).padding(.horizontal,14).frame(height:28)
        }
    }
    /// Where it came from, when, and how much it is.
    static func about(_ clip: Clip, now: Date = Date()) -> String {
        let passed = now.timeIntervalSince(clip.used), ago: String
        if passed < 60 { ago = t("방금","Just now") }
        else if passed < 3600 { ago = t("\(Int(passed/60))분 전","\(Int(passed/60)) min ago") }
        else if passed < 86400 { ago = t("\(Int(passed/3600))시간 전","\(Int(passed/3600)) h ago") }
        else { ago = t("\(Int(passed/86400))일 전","\(Int(passed/86400)) d ago") }
        return ([clip.kind.name,clip.app,ago,clip.size].compactMap { $0 } + (clip.pinned ? [t("고정","Pinned")] : [])).joined(separator:" · ")
    }
    private var off: some View {
        VStack(spacing:10) {
            Image(systemName:"doc.on.clipboard").font(.system(size:30)).foregroundStyle(Color.muted).accessibilityHidden(true)
            Text(t("클립보드 기록이 꺼져 있습니다","Clipboard history is off")).font(Theme.font(15,.semibold))
            Text(t("켜면 복사한 글, 링크, 이미지, 파일을 이 Mac에 암호화해 모아 둡니다.\n암호 앱에서 복사한 것은 남기지 않고, 아무것도 밖으로 보내지 않습니다.","When it is on, the text, links, images and files you copy are kept on this Mac, encrypted.\nWhat you copy from a password app is not kept, and nothing is sent anywhere."))
                .font(Theme.font(12)).foregroundStyle(Color.muted).multilineTextAlignment(.center)
            Button(t("기록 켜기","Turn On History")) { model.enable() }.padding(.top,4)
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
    }
    private func words(_ title: String, _ more: String) -> some View {
        VStack(spacing:8) {
            Text(title).font(Theme.font(15,.semibold))
            Text(more).font(Theme.font(12)).foregroundStyle(Color.muted)
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
    }
    private func hint(_ key: String, _ text: String) -> some View { Hint(key:key,text:text) }
}
