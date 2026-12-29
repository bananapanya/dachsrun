import AppKit
import SwiftUI

enum Icons {
    private static let kept: NSCache<NSString,NSImage> = { let cache = NSCache<NSString,NSImage>(); cache.countLimit = 200; return cache }()
    static func file(_ path: String) -> NSImage {
        if let known = kept.object(forKey:path as NSString) { return known }
        let icon = NSWorkspace.shared.icon(forFile:path)
        kept.setObject(icon,forKey:path as NSString)
        return icon
    }
    /// The icon in so many dots each way, to be drawn large without smoothing.
    static func dots(_ path: String, _ side: Int) -> NSImage {
        let key = "\(side) \(path)" as NSString
        if let known = kept.object(forKey:key) { return known }
        let made = coarse(file(path),side)
        kept.setObject(made,forKey:key)
        return made
    }
    private static func coarse(_ image: NSImage, _ side: Int) -> NSImage {
        guard side > 0, let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:side,pixelsHigh:side,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,
                                                  colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0), let context = NSGraphicsContext(bitmapImageRep:rep) else { return image }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.imageInterpolation = .high
        image.draw(in:CGRect(x:0,y:0,width:side,height:side),from:.zero,operation:.copy,fraction:1)
        NSGraphicsContext.restoreGraphicsState()
        let made = NSImage(size:CGSize(width:side,height:side))
        made.addRepresentation(rep)
        return made
    }
    /// An app may have a new icon by the next time.
    static func forget() { kept.removeAllObjects() }
}

struct Marked: View {
    let text: String
    let query: Query
    var chosen = false
    var body: some View { Text(Self.styled(text,query,chosen ? .rowMark : .mark)) }
    static func styled(_ text: String, _ query: Query, _ color: Color? = nil) -> AttributedString {
        var styled = AttributedString(text)
        for range in Search.marks(query,in:text) {
            let from = styled.index(styled.startIndex,offsetByCharacters:range.lowerBound)
            let to = styled.index(styled.startIndex,offsetByCharacters:range.upperBound)
            styled[from..<to].inlinePresentationIntent = .stronglyEmphasized
            if let color { styled[from..<to].foregroundColor = color }
        }
        return styled
    }
}

struct Row: View {
    static var height: CGFloat { Theme.sized(44) }
    let entry: Entry
    let index: Int
    @ObservedObject var model: RunModel
    @LocalState private var hovering = false
    private var chosen: Bool { model.selected == index }
    private var local: Bool { [.app,.pane,.command,.file,.spot,.tab,.window,.snip,.script].contains(entry.kind) }
    private var quiet: Color { chosen ? .onRowQuiet : .muted }
    /// The last of the windows under one app, where the branch ends.
    private var last: Bool { !model.shown.indices.contains(index+1) || model.shown[index+1].under != entry.under }
    /// The icon, with a dot below it for an app that is open, as in the Dock.
    private var icon: some View {
        EntryIcon(entry:entry,chosen:chosen,factor:Theme.scale.factor).frame(width:Theme.sized(28),height:Theme.sized(28))
            .overlay(alignment:.bottom) {
                if model.isOpen(entry) { Theme.skin.edge(2).fill(chosen && Theme.solid ? Color.ink : .accent).frame(width:Theme.sized(4),height:Theme.sized(4)).offset(y:Theme.sized(5)) }
            }
    }
    /// How many windows the app has, and whether they are listed below. A click opens and closes that list.
    @ViewBuilder private var fold: some View {
        if model.folds(entry) {
            let open = model.unfolded(entry), count = model.windows(entry).count
            Button { model.fold(entry) } label: {
                HStack(spacing:4) {
                    Text(t("창 \(count)개","\(count) \(count == 1 ? "window" : "windows")")).font(Theme.font(Theme.sized(11),.medium)).monospacedDigit()
                    Image(systemName:open ? "chevron.down" : "chevron.right").font(.system(size:Theme.sized(9),weight:.semibold)).frame(width:Theme.sized(9))
                }
                .foregroundStyle(quiet).padding(.horizontal,Theme.sized(7)).frame(height:Theme.sized(20))
                .background(Theme.skin.edge(6).fill((chosen ? Color.onRow : .text).opacity(chosen && Theme.solid ? 0.18 : 0.07))).contentShape(Rectangle())
            }.buttonStyle(.plain).focusable(false).fixedSize().help(open ? t("창 접기 ←","Hide Windows ←") : t("창 펼치기 →","Show Windows →")).accessibilityLabel(t("창 \(count)개 ","\(count) windows, ") + (open ? t("접기","Hide") : t("펼치기","Show")))
        }
    }
    /// A word over what it means, as that is longer than fits beside it.
    private var word: some View {
        VStack(alignment:.leading,spacing:Theme.sized(1)) {
            HStack(spacing:6) {
                Text(entry.title).font(Theme.font(Theme.sized(13),.semibold)).layoutPriority(1)
                if !entry.note.isEmpty { Text(entry.note).font(Theme.font(Theme.sized(11))).foregroundStyle(quiet) }
            }.lineLimit(1)
            Text(entry.detail).font(Theme.font(Theme.sized(12))).foregroundStyle(chosen ? Color.onRow : .text.opacity(0.85)).lineLimit(1).truncationMode(.tail)
        }
    }
    var body: some View {
        HStack(spacing:12) {
            // The windows of an app hang on a branch below its icon.
            if entry.under != nil {
                HStack(spacing:Theme.sized(6)) {
                    Branch(ends:last,bend:Theme.skin == .pixel ? 0 : Theme.sized(6)).stroke(chosen && Theme.solid ? Color.ink.opacity(0.5) : Color.text.opacity(0.2),lineWidth:1).frame(width:Theme.sized(28),height:Self.height)
                    if case .symbol(let name) = entry.icon { Image(systemName:name).font(.system(size:Theme.sized(13))).foregroundStyle(quiet) }
                }.accessibilityHidden(true)
            } else { icon }
            if entry.kind == .word { word } else {
                Group {
                    if local { Marked(text:entry.title,query:model.query,chosen:chosen) } else { Text(entry.title) }
                }.font(Theme.font(Theme.sized(entry.kind == .sum ? 18 : 14),entry.kind == .sum ? .semibold : .regular)).lineLimit(1).truncationMode(.middle).layoutPriority(1)
            }
            fold
            Spacer(minLength:8)
            // A folder may be long. Its end says the most.
            if entry.kind != .word {
                Text(entry.detail).font(Theme.font(Theme.sized(12))).foregroundStyle(quiet).lineLimit(1).truncationMode(.head)
                    .accessibilityLabel(entry.detail + (model.isOpen(entry) ? t(" · 열려 있음"," · open") : ""))
            }
            Text(index < 9 ? "⌘\(index+1)" : "").font(Theme.font(Theme.sized(11))).monospacedDigit().foregroundStyle(quiet)
                .frame(width:Theme.sized(26),alignment:.trailing).accessibilityHidden(true)
        }
        .padding(.horizontal,10).frame(height:Self.height)
        .ground(chosen,hovering)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture { model.run(index) }
        .background(RightClick { model.showMenu(index) })
        .accessibilityElement(children:.combine)
        .accessibilityAddTraits(chosen ? [.isButton,.isSelected] : .isButton)
        .accessibilityAction { model.run(index) }
        .accessibilityAction(.showMenu) { model.showMenu(index) }
        .accessibilityActions { if model.folds(entry) { Button(model.unfolded(entry) ? t("창 접기","Hide Windows") : t("창 펼치기","Show Windows")) { model.fold(entry) } } }
    }
}

/// Marks the place of a row for the panel, which asks for it at a right click. SwiftUI tells of none, only of its own menus.
struct RightClick: NSViewRepresentable {
    let action: () -> Void
    final class Spot: NSView {
        var action: () -> Void = {}
        /// Only what can be seen counts, as rows also lie above and below a list that scrolls.
        static func under(_ point: NSPoint, in view: NSView) -> Spot? {
            // What can be seen of a view may reach beyond the view itself, as it does not clip.
            if let spot = view as? Spot { return spot.bounds.intersection(spot.visibleRect).contains(spot.convert(point,from:nil)) ? spot : nil }
            return view.subviews.lazy.compactMap { under(point,in:$0) }.first
        }
    }
    func makeNSView(context: Context) -> Spot { let spot = Spot(); spot.action = action; return spot }
    func updateNSView(_ spot: Spot, context: Context) { spot.action = action }
}

/// From the icon of an app down to one of its windows. It runs on to the next one unless this is the last.
private struct Branch: Shape {
    let ends: Bool
    let bend: CGFloat
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to:CGPoint(x:rect.midX,y:rect.minY))
        if !ends { path.addLine(to:CGPoint(x:rect.midX,y:rect.maxY)); path.move(to:CGPoint(x:rect.midX,y:rect.midY-bend)) }
        else { path.addLine(to:CGPoint(x:rect.midX,y:rect.midY-bend)) }
        path.addQuadCurve(to:CGPoint(x:rect.midX+bend,y:rect.midY),control:CGPoint(x:rect.midX,y:rect.midY))
        path.addLine(to:CGPoint(x:rect.maxX,y:rect.midY))
        return path
    }
}

extension Entry {
    /// What a row stands for, told by colour.
    var hue: Hue {
        switch kind {
        case .sum, .alarm: return .orange
        case .web, .link, .spot, .tab: return .blue
        case .ask: return .indigo
        case .word: return .brown
        case .snip: return .green
        case .script: return .green
        case .command: if case .snap = action { return .teal }; return .plain
        default: return .plain
        }
    }
}

struct EntryIcon: View {
    let entry: Entry
    var chosen = false
    var factor: CGFloat = 1
    var body: some View {
        switch entry.icon {
        case .file(let path): GeometryReader { Picture(path:path,size:min($0.size.width,$0.size.height)) }
        case .symbol(let name):
            // A theme shows itself in its own colours.
            if case .skin(let skin) = entry.action { Swatch(skin:skin,factor:factor) } else { Symbol(name:name,chosen:chosen,factor:factor,hue:entry.hue) }
        case .text(let text): Text(text).font(.system(size:(20*factor).rounded())).fixedSize().accessibilityHidden(true)
        // With a line around it, or white would be nothing on a white row.
        case .color(let color): Theme.skin.edge(6).fill(Color(nsColor:color)).overlay { Theme.skin.edge(6).stroke((chosen ? Color.onRow : .text).opacity(0.3),lineWidth:1) }
            .frame(width:(24*factor).rounded(),height:(24*factor).rounded()).accessibilityHidden(true)
        }
    }
}
struct Symbol: View {
    let name: String
    var chosen = false
    /// Larger or smaller in the search window. The other windows keep their size.
    var factor: CGFloat = 1
    var hue = Hue.plain
    var body: some View {
        let filled = chosen && Theme.solid, hue = hue, edge = Theme.skin.edge(7)
        Image(systemName:name).font(.system(size:(13*factor).rounded(),weight:.medium))
            .foregroundStyle(filled ? Color.ink : hue == .plain ? (chosen ? .onRowQuiet : .muted) : Color(nsColor:Theme.color { $0.glyph(hue) }))
            .frame(width:(26*factor).rounded(),height:(26*factor).rounded())
            .background(edge.fill(filled ? Color.ink.opacity(0.18) : hue == .plain ? Color.text.opacity(0.07) : Color(nsColor:Theme.color { ($0.base(hue) ?? $0.text).withAlphaComponent(Hue.tile($0.dark)) })))
    }
}
/// The ground and the accent of a theme, on a small tile.
private struct Swatch: View {
    let skin: Skin
    let factor: CGFloat
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let own = skin.palette(scheme == .dark), edge = skin.edge(7)
        Image(systemName:skin.symbol).font(.system(size:(13*factor).rounded(),weight:.medium)).foregroundStyle(Color(nsColor:own.accent))
            .frame(width:(26*factor).rounded(),height:(26*factor).rounded())
            .background(edge.fill(LinearGradient(colors:[Color(nsColor:own.paper),Color(nsColor:own.far)],startPoint:.topLeading,endPoint:.bottomTrailing)))
            .overlay(edge.strokeBorder(Color(nsColor:own.line)))
    }
}

/// One thing that can be done with the chosen row, with the key that does it.
struct ActRow: View {
    static var height: CGFloat { Theme.sized(38) }
    let act: Act
    let entry: Entry
    let index: Int
    @ObservedObject var model: RunModel
    @LocalState private var hovering = false
    private var chosen: Bool { model.picked == index }
    private var key: String { act == .open ? "↩" : act == .fold ? (model.unfolded(entry) ? "←" : "→") : model.prefs.key(act).isOff ? "" : model.prefs.key(act).label }
    var body: some View {
        HStack(spacing:12) {
            Symbol(name:act.symbol,chosen:chosen,factor:Theme.scale.factor,hue:[.trash,.quit].contains(act) ? .red : .plain).frame(width:Theme.sized(28),height:Theme.sized(28))
            Text(model.name(act,entry)).font(Theme.font(Theme.sized(14))).lineLimit(1)
            Spacer(minLength:8)
            if !key.isEmpty { Keycap(key:key,size:Theme.sized(11),chosen:chosen) }
        }
        .padding(.horizontal,10).frame(height:Self.height)
        .ground(chosen,hovering)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture { model.run(as:act) }
        .accessibilityElement(children:.combine)
        .accessibilityAddTraits(chosen ? [.isButton,.isSelected] : .isButton)
        .accessibilityAction { model.run(as:act) }
    }
}

/// Shown only while a newer version is known, never for a plain check or its failure.
struct UpdateBadge: View {
    @ObservedObject var updater: RunUpdater
    var action: () -> Void
    var body: some View {
        if let text = updater.badge, let version = updater.pendingVersion {
            Button(action:action) {
                Label(text,systemImage:"arrow.down.circle").font(Theme.font(11.5,.semibold)).foregroundStyle(Color.badge)
                    .padding(.horizontal,9).frame(height:22).background(Color.accent,in:Theme.skin.edge(11))
            }
            .buttonStyle(.plain).focusable(false)
            .help(t("DachsRun \(version) · 눌러서 업데이트 화면 열기","DachsRun \(version) · click for the update settings")).accessibilityLabel(text)
        }
    }
}

struct RootView: View {
    static var width: CGFloat { Theme.sized(640) }
    private static var bar: CGFloat { Theme.sized(60) }
    private static var foot: CGFloat { Theme.sized(34) }
    private static var head: CGFloat { Theme.sized(30) }
    private static let gap: CGFloat = 8
    /// The panel is only as tall as what it shows: the rows found, or the acts of one row under its name.
    /// The lines between the parts count too. If the window is lower than its content, the round corners are cut off.
    static func height(_ rows: Int, _ menu: Bool) -> CGFloat {
        let parts = menu ? head + CGFloat(rows)*ActRow.height + 2*gap : rows == 0 ? 0 : CGFloat(rows)*Row.height + 2*gap
        return bar + foot + Rule.room + (parts > 0 ? parts + Rule.room : 0)
    }
    @ObservedObject var model: RunModel
    var live = true

    var body: some View {
        VStack(spacing:0) {
            HStack(spacing:12) {
                Image(systemName:"magnifyingglass").font(.system(size:Theme.sized(18),weight:.medium)).foregroundStyle(Color.muted).accessibilityHidden(true)
                LiveField(text:Binding(get:{ model.typed },set:{ model.type($0) }),prompt:model.menu == nil ? t("앱, 창, 탭, 파일, 설정, 계산, 웹 검색, AI에 묻기","Apps, windows, tabs, files, settings, sums, web, AI") : t("동작 찾기","Find an action"),label:model.menu == nil ? t("검색","Search") : t("동작 찾기","Find an action"),size:Theme.sized(21),focused:live,editable:live,
                          command:{ model.key(Int($0.keyCode),$0.modifierFlags,repeated:$0.isARepeat) })
                ClearButton(shown:!model.typed.isEmpty,size:Theme.sized(15)) { model.type("") }
            }.padding(.horizontal,18).frame(height:Self.bar)
            if let menu = model.menu, let entry = model.chosen {
                Rule()
                VStack(spacing:0) {
                    HStack(spacing:8) {
                        EntryIcon(entry:entry,factor:Theme.scale.factor*0.7).frame(width:Theme.sized(18),height:Theme.sized(18))
                        Text(entry.title).font(Theme.font(Theme.sized(12),.medium)).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength:8)
                        Text(entry.detail).font(Theme.font(Theme.sized(11))).foregroundStyle(Color.muted).lineLimit(1).truncationMode(.head)
                    }.padding(.horizontal,10).frame(height:Self.head).accessibilityElement(children:.combine)
                    ForEach(Array(menu.enumerated()),id:\.element) { index,act in ActRow(act:act,entry:entry,index:index,model:model) }
                }.padding(.horizontal,8).padding(.vertical,Self.gap)
            } else if !model.shown.isEmpty {
                Rule()
                rows.padding(.vertical,Self.gap)
            }
            Rule()
            strip
        }
        .frame(width:Self.width)
        // Never taller than the window. Whatever may be too much is cut off at the foot, and the search field stays whole.
        .frame(minHeight:0,maxHeight:.infinity,alignment:.top)
        .sheet()
        .id(Theme.stamp)
    }
    /// The keys at the foot. By itself, so that its width can be measured.
    var strip: some View {
        Foot(height:Self.foot) {
            if let menu = model.menu {
                if menu.isEmpty { Text(t("맞는 동작이 없습니다","No such action")).font(Theme.font(Theme.sized(11))).foregroundStyle(Color.muted) } else { hint("↩",t("실행","Run")) }
                hint("esc",model.sift.isEmpty ? t("목록으로","Back") : t("지우기","Clear"))
            } else if let entry = model.chosen {
                hint("↩",model.name(.open,entry))
                if model.folds(entry) { hint(model.unfolded(entry) ? "←" : "→",model.name(.fold,entry)) } else if entry.file != nil { hint(.reveal) }
                if model.acts(entry).count > 1 { Button { model.toggleMenu() } label: { hint(.menu,t("동작","Actions")) }.buttonStyle(.plain) }
            } else {
                Text(t("초성으로도, 한/영을 잘못 두고 쳐도 찾습니다","A few letters are enough")).font(Theme.font(Theme.sized(11))).foregroundStyle(Color.muted)
            }
            Spacer()
            // Without a bar beside the rows this is what tells that there are more.
            if model.menu == nil, model.shown.count > model.prefs.rows, model.selected < model.prefs.rows { hint("↓",t("\(model.shown.count-model.prefs.rows)개 더","\(model.shown.count-model.prefs.rows) more")) }
            UpdateBadge(updater:model.updater) { model.close(); model.pane = .update; model.openSettings() }
            Button { model.close(); model.openSettings() } label: { hint(.settings) }.buttonStyle(.plain)
        }
    }
    /// As many as the settings allow, and the rest below. That is only needed once windows are listed under their apps.
    private var rows: some View {
        let shown = model.shown, most = model.prefs.rows
        return ScrollViewReader { reader in
            ScrollView {
                VStack(spacing:0) {
                    ForEach(Array(shown.enumerated()),id:\.element.id) { index,entry in Row(entry:entry,index:index,model:model) }
                }.padding(.horizontal,8)
            }
            .scrollDisabled(shown.count <= most).scrollIndicators(.never).frame(height:CGFloat(min(shown.count,most))*Row.height)
            // Back from the acts the list is made anew, and begins at its first row.
            .onAppear { if model.selected >= most, shown.indices.contains(model.selected) { reader.scrollTo(shown[model.selected].id) } }
            .onChange(of:model.selected) { _,index in if shown.indices.contains(index) { reader.scrollTo(shown[index].id) } }
            .onChange(of:model.text) { if let first = model.shown.first { reader.scrollTo(first.id,anchor:.top) } }
        }
    }
    /// With the key as it is set now. Without a key the name stands alone.
    private func hint(_ act: Act, _ name: String? = nil) -> some View {
        hint(model.prefs.key(act).isOff ? "" : model.prefs.key(act).label,name ?? act.name)
    }
    private func hint(_ key: String, _ text: String) -> some View { Hint(key:key,text:text,size:Theme.sized(11)) }
}

/// One page of the settings, by its picture and its name.
private struct PaneTab: View {
    let pane: Pane
    let on: Bool
    let action: () -> Void
    @LocalState private var hovering = false
    var body: some View {
        let edge = RoundedRectangle(cornerRadius:9,style:.continuous)
        Button(action:action) {
            VStack(spacing:3) {
                Image(systemName:pane.symbol).font(.system(size:16,weight:on ? .medium : .regular)).frame(height:20)
                Text(pane.name).font(.system(size:11,weight:on ? .semibold : .regular)).lineLimit(1)
            }
            .foregroundStyle(on ? Color(nsColor:Theme.color(\.mark)) : .secondary).frame(maxWidth:.infinity).frame(height:46)
            .background(edge.fill(on ? Color(nsColor:Theme.color(\.accent)).opacity(0.12) : .primary.opacity(hovering ? 0.05 : 0))).contentShape(edge)
        }.buttonStyle(.plain).onHover { hovering = $0 }.accessibilityLabel(pane.name).accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct SettingsView: View {
    /// The names of the pages are longer in English.
    static var size: CGSize { CGSize(width:Tongue.english ? 620 : 500,height:620) }
    /// Taller only for a picture of a whole page.
    var height = size.height
    @ObservedObject var model: RunModel
    @ObservedObject var updater: RunUpdater
    @ObservedObject var clips: ClipModel
    /// Whether clips lie on disk that this run has not opened. Nil when it has opened them.
    var held: Bool?
    var clear: () -> Void = {}
    /// The folder that is shared with other Macs, and what chooses it.
    var share: (URL?) -> Void = { _ in }
    @LocalState var shared: URL?
    @LocalState private var moved = ""
    @LocalState private var asking = false
    @LocalState private var cleared = false
    @LocalState private var login = LoginItem.on
    @LocalState private var loginNote = LoginItem.note
    @LocalState private var grant = Reach.grant
    @LocalState private var keyRefusal = ""
    @LocalState private var listRefusal = ""
    @LocalState private var hotRefusal = ""
    var body: some View {
        VStack(spacing:0) {
            HStack(spacing:2) { ForEach(Pane.allCases,id:\.self) { one in PaneTab(pane:one,on:model.pane == one) { model.pane = one } } }
                .padding(.horizontal,16).padding(.top,8).padding(.bottom,4)
                .accessibilityElement(children:.contain).accessibilityLabel(t("설정 화면","Settings pane"))
            Form {
                switch model.pane {
                case .general: general
                case .look: looks
                case .own: OwnSettings(model:model)
                case .web: web
                case .keys: keys
                case .input: InputSettings(model:model)
                case .clips: clipboard
                case .update: update
                }
            }.formStyle(.grouped)
        }
        .frame(width:Self.size.width,height:height)
        .tint(Theme.skin.system && Theme.tint == .system ? nil : Color.accent)
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in login = LoginItem.on; loginNote = LoginItem.note; grant = Reach.grant }
    }

    @ViewBuilder private var general: some View {
        Section(t("열기","Opening")) {
            Toggle(t("로그인 시 자동 실행","Open at login"),isOn:Binding(get:{ login },set:{ loginNote = LoginItem.set($0); login = LoginItem.on }))
            if !loginNote.isEmpty { note(loginNote) }
        }
        Section(t("검색","Search")) {
            pair {
                Toggle(t("파일과 폴더도 찾기","Also find files and folders"),isOn:$model.prefs.files)
                note(t("홈 폴더에서 이름으로 찾습니다. ‘내용 계약금’처럼 앞에 ‘내용’을 쓰면 파일 안의 글을 찾습니다. Spotlight가 이 Mac에 만들어 둔 색인을 쓰며, 찾은 파일은 저장하지 않습니다.","Looks for names in your home folder. Begin with “inside”, as in “inside invoice”, to find what is written in files. It uses the index Spotlight keeps on this Mac. What is found is not kept."))
            }
            pair {
                Toggle(t("열린 앱의 창 펼쳐 보기","List the windows of open apps"),isOn:$model.prefs.unfolds)
                note(t("창이 여러 개인 앱은 아래에 창마다 한 줄씩 나옵니다. 입력했을 때는 맨 위 앱만 펼칩니다. 끄면 →로 펼치고 ←로 접습니다. 창 제목은 저장하지 않습니다.","An app with several windows gets a row for each. While you type, only the first app does. When this is off, → shows them and ← hides them. Window titles are not kept."))
            }
            if !Reach.pictures { LabeledContent(t("창 제목을 읽는 권한","Permission to read window titles")) { Button(t("권한 허용…","Allow…")) { _ = CGRequestScreenCaptureAccess() } } }
            Toggle(t("다른 디스크의 파일도 찾기","Also find files on other disks"),isOn:$model.prefs.drives).disabled(!model.prefs.files)
            pair {
                Toggle(t("브라우저 탭도 찾기","Also find browser tabs"),isOn:$model.prefs.tabs)
                note(t("열려 있는 브라우저의 탭을 제목으로 찾습니다. ‘\(Paster.permission)’ 권한을 쓰고, 탭 제목은 저장하지 않습니다.","Finds the tabs of open browsers by title. It takes the same permission as moving windows. Tab titles are not kept."))
            }
            if model.prefs.tabs, grant != .all { LabeledContent(t("탭을 읽는 권한","Permission to read tabs")) { GrantState(grant:grant) } }
            pair {
                Toggle(t("자주 여는 항목을 위로","Put what you open often first"),isOn:$model.prefs.learns)
                HStack {
                    note(t("연 앱, 설정, 명령, 바로가기, 스니펫의 이름과 그때 입력한 글을 이 Mac에만 저장합니다. 계산, 파일, 탭, 웹 검색은 저장하지 않습니다.","Keeps which apps, settings, commands, shortcuts and snippets you open and what you typed for them, on this Mac only. Sums, files, tabs and web searches are not kept."))
                    Spacer()
                    Button(t("기록 지우기","Clear")) { model.forgetHabits() }.disabled(model.habits.isEmpty)
                }
            }
        }
        Section(t("화면 캡처","Screen Capture")) {
            pair {
                Picker(t("캡처한 그림","Captured pictures"),selection:$model.prefs.pictures) { ForEach(Keeping.allCases,id:\.self) { Text($0.name).tag($0) } }.pickerStyle(.segmented)
                note(t("‘영역 캡처’, ‘창 캡처’, ‘전체 화면 캡처’를 입력해 찍습니다. 단축키는 설정 › 단축키에서 정합니다. 파일은 macOS에서 정한 스크린샷 폴더에 저장하고, 정한 곳이 없으면 데스크탑에 저장합니다.","Type “capture area”, “capture window” or “capture screen”. Give them hotkeys under Hotkeys. Files go to the folder macOS keeps screenshots in, or to the desktop."))
            }
            if !Reach.pictures { LabeledContent(t("화면을 캡처하는 권한","Permission to capture the screen")) { Button(t("권한 허용…","Allow…")) { _ = CGRequestScreenCaptureAccess() } } }
        }
        Section(t("타이머","Timers")) {
            pair {
                Toggle(t("메뉴 막대에 남은 시간 보기","Show the time left in the menu bar"),isOn:$model.prefs.countdown)
                note(t("‘타이머 10분’이나 ‘알람 오후 3시 회의’를 입력해 맞춥니다. 한 시간 안에 울릴 것이 있을 때만 나옵니다.","Type “timer 10 min” or “alarm 3pm meeting” to set one. It shows only when one rings within the hour."))
            }
        }
        Section(t("설정 옮기기","Move Settings")) {
            LabeledContent(t("파일로","As a file")) {
                Button(t("내보내기…","Export…"),action:export)
                Button(t("가져오기…","Import…"),action:bring)
            }
            pair {
                LabeledContent(t("다른 Mac과 맞추기","Keep Macs in step")) {
                    if let shared { Text(shared.lastPathComponent).foregroundStyle(Color.secondary).help(shared.path); Button(t("끄기","Turn Off")) { share(nil); self.shared = nil } }
                    else { Button(t("폴더 고르기…","Choose Folder…"),action:chooseShared) }
                }
                note(t("설정, 별명, 바로가기, 스니펫, 단축키를 옮깁니다. 연 기록과 클립보드는 옮기지 않습니다. iCloud Drive에 있는 폴더를 Mac마다 고르면 바꾼 설정이 서로 옮겨 가고, 마지막에 바꾼 쪽을 씁니다. 스니펫에 비밀번호를 적었다면 그 파일에도 그대로 들어갑니다.",
                       "Settings, aliases, shortcuts, snippets and keys are moved. What you opened or copied is not. Choose the same iCloud Drive folder on each Mac and changes travel between them, the last one winning. A password kept in a snippet is in that file as well."))
            }
            if !moved.isEmpty { note(moved) }
        }
    }

    @ViewBuilder private var looks: some View {
        Section(t("밝기","Appearance")) { LookPicker(prefs:$model.prefs) }
        Section(t("테마","Theme")) {
            SkinPicker(prefs:$model.prefs)
            note(model.prefs.skin.note + t(" 검색에서 ‘\(model.prefs.skin.name) 테마’처럼 입력해도 바뀝니다."," You can also type “\(model.prefs.skin.name) theme” in the search."))
            if model.prefs.skin == .liquid {
                Picker(t("유리","Glass"),selection:$model.prefs.haze) { ForEach(Haze.allCases,id:\.self) { Text($0.name).tag($0) } }.pickerStyle(.segmented)
            }
        }
        Section(t("강조 색","Accent Color")) {
            pair {
                TintPicker(prefs:$model.prefs)
                note(t("고른 줄, 찾은 글자, 테두리, 새 버전 표시의 색입니다.","The color of the chosen row, the letters found, borders and the update badge."))
            }
            if !model.prefs.skin.solid {
                Picker(t("고른 줄","Chosen Row"),selection:$model.prefs.fill) { ForEach(Fill.allCases,id:\.self) { Text($0.name).tag($0) } }.pickerStyle(.segmented)
            }
        }
        Section(t("검색 창","Search Window")) {
            Picker(t("크기","Size"),selection:$model.prefs.scale) { ForEach(Scale.allCases,id:\.self) { Text($0.name).tag($0) } }
            Picker(t("위치","Position"),selection:$model.prefs.place) { ForEach(Place.allCases,id:\.self) { Text($0.name).tag($0) } }
            Picker(t("결과 수","Results"),selection:$model.prefs.rows) { ForEach(Array(Preferences.rows),id:\.self) { Text(t("\($0)줄","\($0) rows")).tag($0) } }
            note(t("크기는 검색 창의 너비와 글자에 씁니다. 창은 포인터가 있는 모니터에 열립니다.","The size sets the width and the letters of the search. It opens on the display with the pointer."))
        }
        Section(t("열린 창 보기","Open Windows")) {
            Picker(t("처음 보기","Opens as"),selection:$model.prefs.showing) { ForEach(Showing.allCases,id:\.self) { Text($0.name).tag($0) } }
        }
    }

    /// The chosen browser, by its name here.
    private var browserNote: String {
        let outside = model.outside, name = outside.name(outside.browser(model.prefs))
        if outside.hides(model.prefs) {
            let key = model.prefs.key(.secret)
            return t("주소, 웹 검색, AI 웹사이트를 여기서 엽니다.","Addresses, web searches and AI websites open here.") + (key.isOff ? "" : t(" \(key.label)로 그때만 \(model.prefs.secret ? "일반 창" : "시크릿 창")으로 엽니다."," \(key.label) opens one in \(model.prefs.secret ? "a normal" : "a private") window instead."))
        }
        return t("\(name)에서는 시크릿 창을 바로 열 수 없습니다. Chrome, Edge, Firefox, Brave, Whale, Vivaldi, Opera에서 됩니다.","\(name) cannot open a private window directly. Chrome, Edge, Firefox, Brave, Whale, Vivaldi and Opera can.")
            + (model.prefs.secret ? t(" 지금은 일반 창으로도 열지 않고 알려 주기만 합니다."," For now nothing is opened in a normal window either; you are only told.") : "")
    }
    @ViewBuilder private var web: some View {
        let outside = model.outside
        Section(t("브라우저","Browser")) {
            Picker(t("브라우저","Browser"),selection:$model.prefs.browser) {
                Text(outside.usual.isEmpty || !outside.browsers.contains { $0.id == outside.usual } ? t("기본 브라우저","Default Browser") : t("기본 브라우저 (\(outside.name(outside.usual)))","Default Browser (\(outside.name(outside.usual)))")).tag("")
                ForEach(outside.browsers,id:\.id) { Text($0.name).tag($0.id) }
                if !model.prefs.browser.isEmpty, !outside.browsers.contains(where:{ $0.id == model.prefs.browser }) { Text(t("설치되어 있지 않음","Not installed")).tag(model.prefs.browser) }
            }
            pair {
                Toggle(t("시크릿 창으로 열기","Open in a private window"),isOn:$model.prefs.secret)
                note(browserNote)
            }
        }
        Section(t("웹 검색","Web Search")) {
            pair {
                Picker(t("웹 검색","Web Search"),selection:$model.prefs.engine) { ForEach(Engine.allCases,id:\.self) { Text($0.name).tag($0) } }
                note(t("입력한 글은 웹 검색을 골랐을 때만 보냅니다.","What you type is sent only when you choose the web search."))
            }
        }
        Section(t("AI에 묻기","Ask an AI")) {
            Toggle(t("검색 목록에 ‘물어보기’ 넣기","Show “Ask” among the results"),isOn:$model.prefs.asks)
            Picker("AI",selection:$model.prefs.assistant) { ForEach(Assistant.allCases,id:\.self) { Text($0.name).tag($0) } }.disabled(!model.prefs.asks)
            pair {
                Picker(t("여는 곳","Opens in"),selection:$model.prefs.via) { ForEach(Via.allCases,id:\.self) { Text($0.name).tag($0) } }.disabled(!model.prefs.asks)
                note(helperNote)
            }
            note(t("입력한 글은 ‘물어보기’를 골랐을 때만 그 서비스로 전송합니다. 앱은 새 대화의 입력란에 질문을 넣어 두고, 전송은 직접 눌러야 합니다. Gemini는 질문을 주소로 받지 않아 클립보드에 복사한 뒤 엽니다.","What you type goes to that service only when you choose “Ask”. An app gets the question in a new chat, and you send it yourself. Gemini takes no question in its address, so it is copied to the clipboard first."))
        }
    }
    /// Which assistants have an app here, and what the other key does.
    private var helperNote: String {
        let here = Assistant.allCases.filter { model.outside.helpers[$0] != nil }.map(\.name), key = model.prefs.key(.other)
        if here.isEmpty { return t("이 Mac에는 AI 앱이 없어 웹으로 엽니다.","There is no AI app on this Mac, so the web is used.") }
        return t("이 Mac에 앱이 있는 것: ","Apps on this Mac: ") + here.joined(separator:", ") + "." + (key.isOff ? "" : t(" \(key.label)로 그때만 \(model.prefs.via == .app ? "웹" : "앱")으로 엽니다."," \(key.label) opens one in \(model.prefs.via == .app ? "the web" : "the app") instead."))
    }

    /// A key that opens DachsRun from anywhere would never reach the list.
    private func anywhere(_ key: Shortcut) -> String? {
        if !key.isOff, let same = model.prefs.hots.first(where:{ $0.key == key }) { return Self.used(same.title) }
        return free(key)
    }
    private func free(_ key: Shortcut) -> String? {
        key.refusal ?? (key.isOff ? nil : Act.editable.first { model.prefs.key($0) == key }.map { Self.used($0.name) })
    }
    private static func used(_ name: String) -> String { t("‘\(name)’에 쓰는 키입니다. 다른 키를 고르세요.","“\(name)” uses this key. Choose another.") }
    /// A key for one entry must not be one of the others, in the list or anywhere.
    private func single(_ key: Shortcut, _ id: String) -> String? {
        if let same = model.prefs.global(besides:id).first(where:{ !key.isOff && $0.1 == key }) { return Self.used(same.0) }
        return free(key)
    }
    private func export() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = Backup.name
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try Backup.write(model.prefs).write(to:url,options:.atomic); moved = t("‘\(url.lastPathComponent)’에 저장했습니다.","Saved to “\(url.lastPathComponent)”.") }
        catch { moved = t("저장하지 못했습니다 · ","Could not be saved · ") + error.localizedDescription }
    }
    private func bring() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let prefs = (try? Data(contentsOf:url)).flatMap(Backup.read) else { moved = t("DachsRun 설정 파일이 아닙니다.","This is not a DachsRun settings file."); return }
        guard agreed(url.lastPathComponent) else { return }
        model.prefs = prefs
        moved = t("설정을 가져왔습니다.","Settings imported.")
    }
    /// What is here now is gone after it, so it is asked first.
    private func agreed(_ name: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = t("지금 설정을 ‘\(name)’의 설정으로 바꿀까요?","Replace the current settings with those in “\(name)”?")
        alert.informativeText = t("지금의 별명, 바로가기, 스니펫, 단축키가 없어집니다.","The aliases, shortcuts, snippets and keys of this Mac are replaced.")
        alert.offer(t("바꾸기","Replace"))
        return alert.runModal() == .alertFirstButtonReturn
    }
    private func chooseShared() {
        let panel = NSOpenPanel()
        (panel.canChooseFiles,panel.canChooseDirectories,panel.canCreateDirectories) = (false,true,true)
        panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs",isDirectory:true)
        panel.prompt = t("고르기","Choose")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        // Another Mac was here first, so its settings are the ones to take.
        if Sync.holds(url), !agreed(Backup.name) { return }
        share(url)
        shared = url
    }
    private var usual: Bool { model.prefs.keys.isEmpty && model.prefs.key == .standard && model.prefs.windows == .windows && model.prefs.clipKey == .clips }
    @ViewBuilder private var keys: some View {
        Section(t("어디서나","Anywhere")) {
            LabeledContent(t("검색","Search")) {
                KeyField(key:$model.prefs.key,refused:{ keyRefusal = $0 },waits:{ keyRefusal = ""; model.choosingKey($0) },rule:anywhere).frame(width:130,height:24)
            }
            LabeledContent(t("열린 창 보기","Open Windows")) {
                KeyField(key:$model.prefs.windows,refused:{ keyRefusal = $0 },waits:{ keyRefusal = ""; model.choosingKey($0) },rule:anywhere,name:t("열린 창 보기 단축키","Open Windows hotkey"))
                    .frame(width:130,height:24)
            }
            LabeledContent(t("클립보드 기록","Clipboard History")) {
                KeyField(key:$model.prefs.clipKey,refused:{ keyRefusal = $0 },waits:{ keyRefusal = ""; model.choosingKey($0) },rule:anywhere,name:t("클립보드 기록 단축키","Clipboard History hotkey"))
                    .frame(width:130,height:24)
            }
            if !keyRefusal.isEmpty { note(keyRefusal) }
            if grant != .all { note(t("⇧⌘Space나 ⌥⌘Space처럼 macOS가 쓰는 키를 누르려면 ‘\(Paster.permission)’ 권한이 필요합니다. 권한이 없으면 macOS가 먼저 가져갑니다.","Keys that macOS uses, such as ⇧⌘Space or ⌥⌘Space, can be pressed here only with DachsRun allowed under “\(Paster.permission)”. Without it macOS takes them first.")) }
            ForEach([model.keyNote,model.windowsNote,model.clipNote].filter { !$0.isEmpty },id:\.self) { note($0) }
            if !model.prefs.clips { note(t("클립보드 기록의 단축키는 기록을 켠 동안에만 씁니다.","The hotkey for the clipboard history works only while the history is on.")) }
        }
        Section(t("항목마다","For Single Items")) {
            ForEach(model.prefs.hots) { hot in
                HStack {
                    Text(model.entry(hot.id)?.title ?? hot.title).lineLimit(1).foregroundStyle(model.entry(hot.id) == nil ? Color.secondary : .primary)
                    Spacer()
                    KeyField(key:Binding(get:{ model.prefs.hots.first { $0.id == hot.id }?.key ?? .off },set:{ key in if let index = model.prefs.hots.firstIndex(where:{ $0.id == hot.id }) { model.prefs.hots[index].key = key } }),
                             refused:{ hotRefusal = $0 },waits:{ if $0 { hotRefusal = ""; model.keying = nil }; model.choosingKey($0) },rule:{ single($0,hot.id) },name:hot.title + t(" 단축키"," hotkey"),begins:model.keying == hot.id)
                        .frame(width:130,height:24)
                    Button { model.prefs.hots.removeAll { $0.id == hot.id } } label: { Image(systemName:"minus.circle").foregroundStyle(Color.secondary) }.buttonStyle(.plain)
                        .help(t("‘\(hot.title)’ 단축키 지우기","Remove the hotkey for “\(hot.title)”")).accessibilityLabel(t("‘\(hot.title)’ 단축키 지우기","Remove the hotkey for “\(hot.title)”"))
                }
            }
            if !hotRefusal.isEmpty { note(hotRefusal) }
            if !model.hotNote.isEmpty { note(model.hotNote) }
            HStack(alignment:.top) {
                note(t("검색을 열지 않고 앱, 창 배치, 스니펫, 명령을 바로 실행합니다. 검색에서 항목을 고르고 동작 메뉴의 ‘전역 단축키 정하기’로도 추가합니다.","Opens an app, places a window, pastes a snippet or runs a command without the search. You can also add one from the actions of any result."))
                Spacer()
                Menu(t("추가","Add")) {
                    Menu(t("창 배치","Window Placement")) { ForEach(Catalog.snaps) { one in Button(one.title) { model.addHot(one) } } }
                    Menu(t("화면 캡처","Screen Capture")) { ForEach(Catalog.captures) { one in Button(one.title) { model.addHot(one) } } }
                    Menu(t("시스템 조작","System Control")) { ForEach(Catalog.controls) { one in Button(one.title) { model.addHot(one) } } }
                    Menu(t("앱","Apps")) { ForEach(model.installed.filter { $0.kind == .app }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }) { one in Button(one.title) { model.addHot(one) } } }
                    Menu(t("스니펫과 스크립트","Snippets and Scripts")) { ForEach(model.catalog.filter { [.snip,.script,.spot].contains($0.kind) }) { one in Button(one.title) { model.addHot(one) } } }
                }.fixedSize()
            }
        }
        Section(t("검색 목록에서","In the Search")) {
            ForEach(Act.editable,id:\.self) { act in
                LabeledContent(act.name) {
                    KeyField(key:Binding(get:{ model.prefs.key(act) },set:{ model.prefs.set(act,$0) }),refused:{ listRefusal = $0 },
                             waits:{ listRefusal = ""; model.choosingKey($0) },rule:{ $0.listRefusal(model.prefs.taken(besides:act)) },name:act.name + t(" 단축키"," hotkey"))
                        .frame(width:130,height:24)
                }
            }
            if !listRefusal.isEmpty { note(listRefusal) }
        }
        Section {
            HStack(alignment:.top) {
                note(t("키를 눌러서 바꿉니다. ⌫로 끄고 esc로 취소합니다. 고르는 키(↑ ↓ ⌘↑ ⌘↓ Tab ⌃N ⌃P), 여는 키(↩), 번호로 여는 키(⌘1–9)는 바꿀 수 없습니다.","Click a key to change it. ⌫ turns it off and esc cancels. The keys that move (↑ ↓ ⌘↑ ⌘↓ Tab ⌃N ⌃P), open (↩) and open by number (⌘1–9) stay as they are."))
                Spacer()
                Button(t("기본값 복원","Restore Defaults")) {
                    keyRefusal = ""; listRefusal = ""
                    model.prefs.keys = [:]; model.prefs.key = .standard; model.prefs.windows = .windows; model.prefs.clipKey = .clips
                }.disabled(usual)
            }
        }
    }

    /// The clips this run knows of, or that some lie on disk unopened.
    private var kept: String {
        if clips.count > 0 { return t("\(clips.count.formatted())개 · ","\(clips.count.formatted()) \(clips.count == 1 ? "item" : "items") · ") + Int64(clips.bytes).formatted(.byteCount(style:.file)) }
        return held == true && !cleared ? t("지난 기록이 남아 있습니다","There is an earlier history") : t("기록 없음","No history")
    }
    @ViewBuilder private var clipboard: some View {
        Section(t("기록","History")) {
            pair {
                Toggle(t("복사한 것 기록하기","Keep what you copy"),isOn:$model.prefs.clips)
                note(t("복사한 글, 링크, 이미지, 파일을 이 Mac에 암호화해 모아 둡니다. 암호 앱에서 복사한 것과 50MB가 넘는 것은 남기지 않습니다. 아무것도 밖으로 보내지 않습니다.","The text, links, images and files you copy are kept on this Mac, encrypted. What you copy from a password app and anything over 50 MB is not kept. Nothing is sent anywhere."))
            }
            if let warning = clips.warning, model.prefs.clips { Text(warning).font(.system(size:11)).foregroundStyle(Color.orange).fixedSize(horizontal:false,vertical:true) }
            if model.prefs.clips, Self.twin { note(t("DachsClip도 켜져 있어 같은 것을 두 곳에 기록합니다. 한쪽만 쓰는 편이 좋습니다.","DachsClip is running as well, so both keep the same copies. One of them is enough.")) }
        }
        Section(t("보관","Storage")) {
            Picker(t("보관 기간","Keep for"),selection:$model.prefs.clipDays) {
                ForEach([7,30,90,0],id:\.self) { Text($0 == 0 ? t("계속","Always") : t("\($0)일","\($0) days")).tag($0) }
            }
            HStack {
                note(t("고정한 것은 기간이 지나도 남습니다. \(ClipHistory.most.formatted())개나 \(ClipHistory.megabytes)MB가 넘으면 오래된 것부터 지웁니다.","Pinned items stay. Over \(ClipHistory.most.formatted()) items or \(ClipHistory.megabytes) MB, the oldest are deleted first."))
                Spacer()
            }
            LabeledContent(kept) {
                Button(t("기록 모두 지우기","Delete All")) { asking = true }.disabled(clips.count == 0 && (held != true || cleared))
            }
        }
        .confirmationDialog(t("클립보드 기록을 모두 지울까요?","Delete the whole clipboard history?"),isPresented:$asking) {
            Button(t("모두 지우기","Delete All"),role:.destructive) { clear(); cleared = true }
            Button(t("취소","Cancel"),role:.cancel) {}
        } message: { Text(t("고정한 것도 지웁니다. 되돌릴 수 없습니다.","Pinned items are deleted too. This cannot be undone.")) }
        Section(t("붙여넣기","Pasting")) {
            pair {
                LabeledContent(t("쓰던 앱에 바로 붙여넣기","Paste into the app you were using")) {
                    GrantState(grant:grant)
                }
                note(t("시스템 설정의 개인정보 보호 및 보안에서 ‘\(Paster.permission)’에 DachsRun을 허용하면 ↩로 바로 붙여넣습니다. ⌘V를 대신 누르는 데 씁니다. 허용하지 않으면 복사까지만 하고 ⌘V는 직접 누릅니다.","With DachsRun allowed under “\(Paster.permission)” in Privacy & Security, ↩ pastes right away. It is used to press ⌘V for you. Without it the item is copied and you press ⌘V yourself."))
                if let steps = grant.steps { note(steps) }
            }
        }
    }
    /// The clipboard app of the same family, which keeps its own history.
    private static var twin: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier:"com.bananapanya.dachsclip").isEmpty }

    @ViewBuilder private var update: some View {
        Section {
            HStack(spacing:14) {
                Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:56,height:56).accessibilityHidden(true)
                VStack(alignment:.leading,spacing:3) {
                    Text("DachsRun").font(.system(size:18,weight:.semibold))
                    Text(t("버전 ","Version ") + UpdatePackage.current).foregroundStyle(Color.secondary)
                }
            }.padding(.vertical,4)
        }
        Section(t("업데이트","Updates")) {
            pair {
                Toggle(t("업데이트 자동 확인","Check for updates automatically"),isOn:$model.prefs.autoUpdate).disabled(updater.blocked != nil)
                note(t("하루 한 번 GitHub에서 확인합니다. 새 버전은 Mac을 5분 넘게 쓰지 않을 때 설치하고 DachsRun을 다시 엽니다.","Looks at GitHub once a day. A new version is installed, and DachsRun opened again, when the Mac has not been used for five minutes."))
            }
            HStack {
                Button(t("지금 확인","Check Now")) { updater.check() }.disabled(updater.checking || updater.staged || updater.installing)
                if let version = updater.available {
                    Button(t("\(version) 설치 후 재시작","Install \(version) and Restart"),action:updater.update).disabled(updater.checking || updater.blocked != nil)
                }
                if updater.staged {
                    Button(t("설치 후 재시작","Install and Restart"),action:updater.update).disabled(updater.installing)
                    Button(t("취소","Cancel"),action:updater.cancel).disabled(updater.installing)
                }
            }
            Text(t("현재 버전 ","Current version ") + UpdatePackage.current + (updater.summary.isEmpty ? "" : " · " + updater.summary)).lineLimit(3).foregroundStyle(Color.secondary)
            if let reason = updater.blocked { note(reason) }
            if let failure = updater.lastFailure { Text(failure).lineLimit(3).foregroundStyle(Color.orange) }
        }
    }
    private func note(_ text: String) -> some View {
        Text(text).font(.system(size:11)).foregroundStyle(Color.secondary).fixedSize(horizontal:false,vertical:true)
    }
    /// A setting and what it means, without a line between them.
    private func pair(@ViewBuilder _ content: () -> some View) -> some View { VStack(alignment:.leading,spacing:5,content:content) }
}
