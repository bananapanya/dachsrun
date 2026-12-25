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
    /// On the chosen row the letters keep one colour.
    var chosen = false
    var body: some View { Text(Self.styled(text,query,chosen ? nil : .mark)) }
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
    private var local: Bool { [.app,.pane,.command,.file,.spot,.tab,.window].contains(entry.kind) }
    private var quiet: Color { chosen ? Color.ink.opacity(0.85) : .muted }
    /// How many windows the app has, and whether they are listed below. A click opens and closes that list.
    @ViewBuilder private var fold: some View {
        if model.folds(entry) {
            let open = model.unfolded(entry), count = model.windows(entry).count
            Button { model.fold(entry) } label: {
                HStack(spacing:4) {
                    Text("창 \(count)개").font(Theme.font(Theme.sized(11),.medium)).monospacedDigit()
                    Image(systemName:open ? "chevron.down" : "chevron.right").font(.system(size:Theme.sized(9),weight:.semibold)).frame(width:Theme.sized(9))
                }
                .foregroundStyle(quiet).padding(.horizontal,Theme.sized(7)).frame(height:Theme.sized(20))
                .background(Theme.skin.edge(6).fill(chosen ? Color.ink.opacity(0.18) : Color.text.opacity(0.07))).contentShape(Rectangle())
            }.buttonStyle(.plain).focusable(false).fixedSize().help(open ? "창 접기 ←" : "창 펼치기 →").accessibilityLabel("창 \(count)개 " + (open ? "접기" : "펼치기"))
        }
    }
    var body: some View {
        HStack(spacing:12) {
            // The windows of an app stand a step to the right of it.
            if entry.under != nil { Color.clear.frame(width:Theme.sized(16),height:1) }
            EntryIcon(entry:entry,chosen:chosen,factor:Theme.scale.factor).frame(width:Theme.sized(28),height:Theme.sized(28))
            Group {
                if local { Marked(text:entry.title,query:model.query,chosen:chosen) } else { Text(entry.title) }
            }.font(Theme.font(Theme.sized(entry.kind == .sum ? 18 : 14),entry.kind == .sum ? .semibold : .regular)).lineLimit(1).truncationMode(.middle).layoutPriority(1)
            fold
            Spacer(minLength:8)
            // A folder may be long. Its end says the most.
            HStack(spacing:6) {
                if model.isOpen(entry) { Circle().fill(chosen ? Color.ink : .accent).frame(width:Theme.sized(6),height:Theme.sized(6)).accessibilityHidden(true) }
                Text(entry.detail + (model.isOpen(entry) ? " · 열려 있음" : "")).font(Theme.font(Theme.sized(12))).foregroundStyle(quiet).lineLimit(1).truncationMode(.head)
            }
            Text(index < 9 ? "⌘\(index+1)" : "").font(Theme.font(Theme.sized(11))).monospacedDigit().foregroundStyle(quiet)
                .frame(width:Theme.sized(26),alignment:.trailing).accessibilityHidden(true)
        }
        .padding(.horizontal,10).frame(height:Self.height)
        .ground(chosen,hovering)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture { model.run(index) }
        .accessibilityElement(children:.combine)
        .accessibilityAddTraits(chosen ? [.isButton,.isSelected] : .isButton)
        .accessibilityAction { model.run(index) }
        .accessibilityActions { if model.folds(entry) { Button(model.unfolded(entry) ? "창 접기" : "창 펼치기") { model.fold(entry) } } }
    }
}

struct EntryIcon: View {
    let entry: Entry
    var chosen = false
    var factor: CGFloat = 1
    var body: some View {
        switch entry.icon {
        case .file(let path): GeometryReader { Picture(path:path,size:min($0.size.width,$0.size.height)) }
        case .symbol(let name): Symbol(name:name,chosen:chosen,factor:factor)
        }
    }
}
struct Symbol: View {
    let name: String
    var chosen = false
    /// Larger or smaller in the search window. The other windows keep their size.
    var factor: CGFloat = 1
    var body: some View {
        Image(systemName:name).font(.system(size:(13*factor).rounded(),weight:.medium)).foregroundStyle(chosen ? Color.ink : .muted)
            .frame(width:(26*factor).rounded(),height:(26*factor).rounded())
            .background(Theme.skin.edge(6).fill(chosen ? Color.ink.opacity(0.18) : Color.text.opacity(0.07)))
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
            Symbol(name:act.symbol,chosen:chosen,factor:Theme.scale.factor).frame(width:Theme.sized(28),height:Theme.sized(28))
            Text(model.name(act,entry)).font(Theme.font(Theme.sized(14))).lineLimit(1)
            Spacer(minLength:8)
            Text(key).font(Theme.font(Theme.sized(12),.medium)).foregroundStyle(chosen ? Color.ink.opacity(0.85) : .muted)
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
            .help("DachsRun \(version) · 눌러서 업데이트 화면 열기").accessibilityLabel(text)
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
                LiveField(text:Binding(get:{ model.text },set:{ model.search($0) }),prompt:"앱, 창, 탭, 파일, 설정, 계산, 웹 검색, AI에 묻기",label:"검색",size:Theme.sized(21),focused:live,editable:live,
                          command:{ model.key(Int($0.keyCode),$0.modifierFlags,repeated:$0.isARepeat) })
                ClearButton(shown:!model.text.isEmpty,size:Theme.sized(15)) { model.search("") }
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
            HStack(spacing:14) {
                if model.menu != nil {
                    hint("↩","실행")
                    hint("esc","목록으로")
                } else if let entry = model.chosen {
                    hint("↩",model.name(.open,entry))
                    if model.folds(entry) { hint(model.unfolded(entry) ? "←" : "→",model.name(.fold,entry)) } else if entry.file != nil { hint(.reveal) }
                    if model.acts(entry).count > 1 { Button { model.toggleMenu() } label: { hint(.menu,"동작") }.buttonStyle(.plain) }
                } else {
                    Text("초성으로도, 한/영을 잘못 두고 쳐도 찾습니다").font(Theme.font(Theme.sized(11))).foregroundStyle(Color.muted)
                }
                Spacer()
                // Without a bar beside the rows this is what tells that there are more.
                if model.menu == nil, model.shown.count > model.prefs.rows, model.selected < model.prefs.rows { hint("↓","\(model.shown.count-model.prefs.rows)개 더") }
                UpdateBadge(updater:model.updater) { model.close(); model.pane = .update; model.openSettings() }
                Button { model.close(); model.openSettings() } label: { hint(.settings) }.buttonStyle(.plain)
            }.padding(.horizontal,18).frame(height:Self.foot)
        }
        .frame(width:Self.width)
        .frame(maxHeight:.infinity,alignment:.top)
        .sheet()
        .id(Theme.stamp)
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

struct SettingsView: View {
    static let size = CGSize(width:500,height:600)
    @ObservedObject var model: RunModel
    @ObservedObject var updater: RunUpdater
    @ObservedObject var clips: ClipModel
    /// Whether clips lie on disk that this run has not opened. Nil when it has opened them.
    var held: Bool?
    var clear: () -> Void = {}
    @LocalState private var asking = false
    @LocalState private var cleared = false
    @LocalState private var login = LoginItem.on
    @LocalState private var loginNote = LoginItem.note
    @LocalState private var keyRefusal = ""
    @LocalState private var listRefusal = ""
    var body: some View {
        VStack(spacing:0) {
            Picker("설정 화면",selection:$model.pane) { ForEach(Pane.allCases,id:\.self) { Text($0.name).tag($0) } }
                .pickerStyle(.segmented).labelsHidden().frame(width:460).padding(.top,14).padding(.bottom,2)
            Form {
                switch model.pane {
                case .general: general
                case .look: looks
                case .own: OwnSettings(model:model)
                case .web: web
                case .keys: keys
                case .clips: clipboard
                case .update: update
                }
            }.formStyle(.grouped)
        }
        .frame(width:Self.size.width,height:Self.size.height)
        .tint(Theme.skin.system && Theme.tint == .system ? nil : Color.accent)
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in login = LoginItem.on; loginNote = LoginItem.note; clips.access = Reach.control }
    }

    @ViewBuilder private var general: some View {
        Section("열기") {
            Toggle("로그인 시 자동 실행",isOn:Binding(get:{ login },set:{ loginNote = LoginItem.set($0); login = LoginItem.on }))
            if !loginNote.isEmpty { note(loginNote) }
        }
        Section("검색") {
            Toggle("파일과 폴더도 찾기",isOn:$model.prefs.files)
            note("홈 폴더에서 이름으로 찾습니다. Spotlight가 이 Mac에 만들어 둔 색인을 쓰며, 찾은 파일은 저장하지 않습니다.")
            Toggle("열린 앱의 창 펼쳐 보기",isOn:$model.prefs.unfolds)
            if !Reach.pictures { LabeledContent("창 제목을 읽는 권한") { Button("권한 허용…") { _ = CGRequestScreenCaptureAccess() } } }
            note("창이 여러 개인 앱은 아래에 창마다 한 줄씩 나옵니다. 입력했을 때는 맨 위 앱만 펼칩니다. 끄면 →로 펼치고 ←로 접습니다. 창 제목은 저장하지 않습니다.")
            Toggle("브라우저 탭도 찾기",isOn:$model.prefs.tabs)
            if model.prefs.tabs, !clips.access { LabeledContent("탭을 읽는 권한") { Button("권한 허용…") { Reach.askControl() } } }
            note("열려 있는 브라우저의 탭을 제목으로 찾습니다. 창을 옮길 때와 같은 권한을 쓰고, 탭 제목은 저장하지 않습니다.")
            Toggle("자주 여는 항목을 위로",isOn:$model.prefs.learns)
            HStack {
                note("연 앱, 설정, 바로가기와 그때 입력한 글을 이 Mac에만 저장합니다. 계산, 파일, 탭, 웹 검색은 저장하지 않습니다.")
                Spacer()
                Button("기록 지우기") { model.forgetHabits() }.disabled(model.habits.isEmpty)
            }
        }
    }

    @ViewBuilder private var looks: some View {
        Section("밝기") { LookPicker(prefs:$model.prefs) }
        Section("테마") {
            SkinPicker(prefs:$model.prefs)
            note(model.prefs.skin.note + " 검색에서 ‘\(model.prefs.skin.name) 테마’처럼 입력해도 바뀝니다.")
            if model.prefs.skin == .liquid {
                Picker("유리",selection:$model.prefs.haze) { ForEach(Haze.allCases,id:\.self) { Text($0.name).tag($0) } }.pickerStyle(.segmented)
            }
        }
        Section("강조 색") {
            TintPicker(prefs:$model.prefs)
            note("고른 줄, 찾은 글자, 테두리, 새 버전 표시의 색입니다.")
        }
        Section("검색 창") {
            Picker("크기",selection:$model.prefs.scale) { ForEach(Scale.allCases,id:\.self) { Text($0.name).tag($0) } }
            Picker("위치",selection:$model.prefs.place) { ForEach(Place.allCases,id:\.self) { Text($0.name).tag($0) } }
            Picker("결과 수",selection:$model.prefs.rows) { ForEach(Array(Preferences.rows),id:\.self) { Text("\($0)줄").tag($0) } }
            note("크기는 검색 창의 너비와 글자에 씁니다. 창은 포인터가 있는 모니터에 열립니다.")
        }
        Section("열린 창 보기") {
            Picker("처음 보기",selection:$model.prefs.showing) { ForEach(Showing.allCases,id:\.self) { Text($0.name).tag($0) } }
        }
    }

    /// The chosen browser, by its name here.
    private var browserNote: String {
        let outside = model.outside, name = outside.name(outside.browser(model.prefs))
        if outside.hides(model.prefs) {
            let key = model.prefs.key(.secret)
            return "주소, 웹 검색, AI 웹사이트를 여기서 엽니다." + (key.isOff ? "" : " \(key.label)로 그때만 \(model.prefs.secret ? "일반 창" : "시크릿 창")으로 엽니다.")
        }
        return "\(name)에서는 시크릿 창을 바로 열 수 없습니다. Chrome, Edge, Firefox, Brave, Whale, Vivaldi, Opera에서 됩니다."
            + (model.prefs.secret ? " 지금은 일반 창으로도 열지 않고 알려 주기만 합니다." : "")
    }
    @ViewBuilder private var web: some View {
        let outside = model.outside
        Section("브라우저") {
            Picker("브라우저",selection:$model.prefs.browser) {
                Text(outside.usual.isEmpty || !outside.browsers.contains { $0.id == outside.usual } ? "기본 브라우저" : "기본 브라우저 (\(outside.name(outside.usual)))").tag("")
                ForEach(outside.browsers,id:\.id) { Text($0.name).tag($0.id) }
                if !model.prefs.browser.isEmpty, !outside.browsers.contains(where:{ $0.id == model.prefs.browser }) { Text("설치되어 있지 않음").tag(model.prefs.browser) }
            }
            Toggle("시크릿 창으로 열기",isOn:$model.prefs.secret)
            note(browserNote)
        }
        Section("웹 검색") {
            Picker("웹 검색",selection:$model.prefs.engine) { ForEach(Engine.allCases,id:\.self) { Text($0.name).tag($0) } }
            note("입력한 글은 웹 검색을 골랐을 때만 보냅니다.")
        }
        Section("AI에 묻기") {
            Toggle("검색 목록에 ‘물어보기’ 넣기",isOn:$model.prefs.asks)
            Picker("AI",selection:$model.prefs.assistant) { ForEach(Assistant.allCases,id:\.self) { Text($0.name).tag($0) } }.disabled(!model.prefs.asks)
            Picker("여는 곳",selection:$model.prefs.via) { ForEach(Via.allCases,id:\.self) { Text($0.name).tag($0) } }.disabled(!model.prefs.asks)
            note(helperNote)
            note("입력한 글은 ‘물어보기’를 골랐을 때만 그 서비스로 갑니다. 앱은 새 대화의 입력란에 질문을 넣어 두고, 보내는 것은 직접 합니다. Gemini는 질문을 주소로 받지 않아 클립보드에 복사한 뒤 엽니다.")
        }
    }
    /// Which assistants have an app here, and what the other key does.
    private var helperNote: String {
        let here = Assistant.allCases.filter { model.outside.helpers[$0] != nil }.map(\.name), key = model.prefs.key(.other)
        if here.isEmpty { return "이 Mac에는 AI 앱이 없어 웹으로 엽니다." }
        return "이 Mac에 앱이 있는 것: " + here.joined(separator:", ") + "." + (key.isOff ? "" : " \(key.label)로 그때만 \(model.prefs.via == .app ? "웹" : "앱")으로 엽니다.")
    }

    /// A key that opens DachsRun from anywhere would never reach the list.
    private func anywhere(_ key: Shortcut) -> String? {
        key.refusal ?? (key.isOff ? nil : Act.editable.first { model.prefs.key($0) == key }.map { "목록에서 ‘\($0.name)’에 쓰는 키입니다. 다른 키를 고르세요." })
    }
    private var usual: Bool { model.prefs.keys.isEmpty && model.prefs.key == .standard && model.prefs.windows == .windows && model.prefs.clipKey == .clips }
    @ViewBuilder private var keys: some View {
        Section("어디서나") {
            LabeledContent("검색") {
                KeyField(key:$model.prefs.key,refused:{ keyRefusal = $0 },waits:{ keyRefusal = ""; model.choosingKey($0) },rule:anywhere).frame(width:130,height:24)
            }
            LabeledContent("열린 창 보기") {
                KeyField(key:$model.prefs.windows,refused:{ keyRefusal = $0 },waits:{ keyRefusal = ""; model.choosingKey($0) },rule:anywhere,name:"열린 창 보기 단축키")
                    .frame(width:130,height:24)
            }
            LabeledContent("클립보드 기록") {
                KeyField(key:$model.prefs.clipKey,refused:{ keyRefusal = $0 },waits:{ keyRefusal = ""; model.choosingKey($0) },rule:anywhere,name:"클립보드 기록 단축키")
                    .frame(width:130,height:24)
            }
            if !keyRefusal.isEmpty { note(keyRefusal) }
            ForEach([model.keyNote,model.windowsNote,model.clipNote].filter { !$0.isEmpty },id:\.self) { note($0) }
            if !model.prefs.clips { note("클립보드 기록의 단축키는 기록을 켠 동안에만 씁니다.") }
        }
        Section("검색 목록에서") {
            ForEach(Act.editable,id:\.self) { act in
                LabeledContent(act.name) {
                    KeyField(key:Binding(get:{ model.prefs.key(act) },set:{ model.prefs.set(act,$0) }),refused:{ listRefusal = $0 },
                             waits:{ listRefusal = ""; model.choosingKey($0) },rule:{ $0.listRefusal(model.prefs.taken(besides:act)) },name:act.name + " 단축키")
                        .frame(width:130,height:24)
                }
            }
            if !listRefusal.isEmpty { note(listRefusal) }
        }
        Section {
            HStack(alignment:.top) {
                note("키를 눌러서 바꿉니다. ⌫로 끄고 esc로 취소합니다. ↑ ↓ Tab ⌃N ⌃P로 고르고, ↩로 열고, ⌘1–9로 번호를 여는 키는 바꿀 수 없습니다.")
                Spacer()
                Button("기본값 복원") {
                    keyRefusal = ""; listRefusal = ""
                    model.prefs.keys = [:]; model.prefs.key = .standard; model.prefs.windows = .windows; model.prefs.clipKey = .clips
                }.disabled(usual)
            }
        }
    }

    /// The clips this run knows of, or that some lie on disk unopened.
    private var kept: String {
        if clips.count > 0 { return "\(clips.count.formatted())개 · " + Int64(clips.bytes).formatted(.byteCount(style:.file)) }
        return held == true && !cleared ? "지난 기록이 남아 있습니다" : "기록 없음"
    }
    @ViewBuilder private var clipboard: some View {
        Section("기록") {
            Toggle("복사한 것 기록하기",isOn:$model.prefs.clips)
            note("복사한 글, 링크, 이미지, 파일을 이 Mac에 암호화해 모아 둡니다. 암호 앱에서 복사한 것과 50MB가 넘는 것은 남기지 않습니다. 아무것도 밖으로 보내지 않습니다.")
            if let warning = clips.warning, model.prefs.clips { Text(warning).font(.system(size:11)).foregroundStyle(Color.orange).fixedSize(horizontal:false,vertical:true) }
            if model.prefs.clips, Self.twin { note("DachsClip도 켜져 있어 같은 것을 두 곳에 기록합니다. 한쪽만 쓰는 편이 좋습니다.") }
        }
        Section("보관") {
            Picker("보관 기간",selection:$model.prefs.clipDays) {
                ForEach([7,30,90,0],id:\.self) { Text($0 == 0 ? "계속" : "\($0)일").tag($0) }
            }
            HStack {
                note("고정한 것은 기간이 지나도 남습니다. \(ClipHistory.most.formatted())개나 \(ClipHistory.megabytes)MB가 넘으면 오래된 것부터 지웁니다.")
                Spacer()
            }
            LabeledContent(kept) {
                Button("기록 모두 지우기") { asking = true }.disabled(clips.count == 0 && (held != true || cleared))
            }
        }
        .confirmationDialog("클립보드 기록을 모두 지울까요?",isPresented:$asking) {
            Button("모두 지우기",role:.destructive) { clear(); cleared = true }
            Button("취소",role:.cancel) {}
        } message: { Text("고정한 것도 지웁니다. 되돌릴 수 없습니다.") }
        Section("붙여넣기") {
            LabeledContent("쓰던 앱에 바로 붙여넣기") {
                if clips.access { Text("허용됨").foregroundStyle(Color.secondary) } else { Button("권한 허용…") { Reach.askControl() } }
            }
            note("시스템 설정의 개인정보 보호 및 보안에서 ‘\(Paster.permission)’에 DachsRun을 허용하면 ↩로 바로 붙여넣습니다. ⌘V를 대신 누르는 데 씁니다. 허용하지 않으면 복사까지만 하고 ⌘V는 직접 누릅니다.")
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
                    Text("버전 " + UpdatePackage.current).foregroundStyle(Color.secondary)
                }
            }.padding(.vertical,4)
        }
        Section("업데이트") {
            Toggle("업데이트 자동 확인",isOn:$model.prefs.autoUpdate).disabled(updater.blocked != nil)
            note("하루 한 번 GitHub에서 확인합니다. 새 버전은 Mac을 5분 넘게 쓰지 않을 때 설치하고 DachsRun을 다시 엽니다.")
            HStack {
                Button("지금 확인") { updater.check() }.disabled(updater.checking || updater.staged || updater.installing)
                if let version = updater.available {
                    Button("\(version) 설치 후 재시작",action:updater.update).disabled(updater.checking || updater.blocked != nil)
                }
                if updater.staged {
                    Button("설치 후 재시작",action:updater.update).disabled(updater.installing)
                    Button("취소",action:updater.cancel).disabled(updater.installing)
                }
            }
            Text("현재 버전 " + UpdatePackage.current + (updater.summary.isEmpty ? "" : " · " + updater.summary)).lineLimit(3).foregroundStyle(Color.secondary)
            if let reason = updater.blocked { note(reason) }
            if let failure = updater.lastFailure { Text(failure).lineLimit(3).foregroundStyle(Color.orange) }
        }
    }
    private func note(_ text: String) -> some View {
        Text(text).font(.system(size:11)).foregroundStyle(Color.secondary).fixedSize(horizontal:false,vertical:true)
    }
}
