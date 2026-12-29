import AppKit
import Carbon.HIToolbox
import Combine
import SwiftUI

/// How the open windows are shown.
enum Showing: String, Codable, CaseIterable {
    case list, previews
    var name: String { self == .list ? t("목록","List") : t("미리보기","Previews") }
    var symbol: String { self == .list ? "list.bullet" : "rectangle.grid.2x2" }
}

/// Where every card and window goes. Worked out apart from the views, so that keys and the mouse use the same places.
struct Spread: Equatable {
    struct Card: Equatable { let desk: Desk; let frame: CGRect }
    var cards = [Card]()
    /// A window with its name.
    var tiles = [CGWindowID:CGRect]()
    var showing = Showing.list
    /// What a list needs. It may be more than there is room for.
    var height: CGFloat = 0
    static let gap: CGFloat = 14, head: CGFloat = 38, label: CGFloat = 28
    static let row: CGFloat = 36, title: CGFloat = 30, edge: CGFloat = 8

    init() {}
    init(_ desks: [Desk], _ windows: [Win], in size: CGSize, _ showing: Showing) {
        self.showing = showing
        if showing == .list { list(desks,windows,size.width) } else { previews(desks,windows,size) }
    }
    /// One desktop below the other. One without windows keeps a line, so that something can be dropped there.
    private mutating func list(_ desks: [Desk], _ windows: [Win], _ width: CGFloat) {
        var y = Self.edge
        for desk in desks {
            let own = windows.filter { $0.desk == desk.id }, top = y
            y += Self.title
            for window in own { tiles[window.id] = CGRect(x:Self.edge,y:y,width:width-2*Self.edge,height:Self.row); y += Self.row }
            if own.isEmpty { y += Self.row }
            cards.append(Card(desk:desk,frame:CGRect(x:Self.edge,y:top,width:width-2*Self.edge,height:y-top)))
            y += Self.edge
        }
        height = y
    }
    private mutating func previews(_ desks: [Desk], _ windows: [Win], _ size: CGSize) {
        guard !desks.isEmpty, size.width > 100, size.height > 100 else { return }
        height = size.height
        let across = desks.count <= 3 ? desks.count : Int(ceil(Double(desks.count).squareRoot())), down = (desks.count+across-1)/across
        let width = (size.width-Self.gap*CGFloat(across+1))/CGFloat(across), height = (size.height-Self.gap*CGFloat(down+1))/CGFloat(down)
        for (index,desk) in desks.enumerated() {
            let frame = CGRect(x:Self.gap+CGFloat(index%across)*(width+Self.gap),y:Self.gap+CGFloat(index/across)*(height+Self.gap),width:width,height:height)
            cards.append(Card(desk:desk,frame:frame))
            let room = CGRect(x:frame.minX+Self.gap,y:frame.minY+Self.head,width:frame.width-2*Self.gap,height:frame.height-Self.head-Self.gap)
            lay(windows.filter { $0.desk == desk.id },room)
        }
    }
    /// Rows of windows in the middle of a card, as large as all of them fit. A larger window looks larger, but less so than it is, or small ones could not be read.
    private mutating func lay(_ own: [Win], _ room: CGRect) {
        guard !own.isEmpty else { return }
        let shapes = own.map { window -> CGSize in
            let long = max(window.bounds.width,window.bounds.height,1), part = (long/1000).squareRoot()/long
            return CGSize(width:max(1,window.bounds.width)*part,height:max(1,window.bounds.height)*part)
        }
        let narrow = min(112,room.width), between = CGSize(width:16,height:12)
        func rows(_ scale: CGFloat) -> (rows: [(from: Int, sizes: [CGSize])], height: CGFloat, fits: Bool) {
            var rows = [(from: Int, sizes: [CGSize])](), used: CGFloat = 0, fits = true
            for (index,shape) in shapes.enumerated() {
                let tile = CGSize(width:max(narrow,shape.width*scale),height:shape.height*scale+Self.label)
                if tile.width > room.width { fits = false }
                if rows.isEmpty || used+between.width+tile.width > room.width { rows.append((index,[tile])); used = tile.width }
                else { rows[rows.count-1].sizes.append(tile); used += between.width+tile.width }
            }
            let height = rows.reduce(0) { $0+($1.sizes.map(\.height).max() ?? 0) }+between.height*CGFloat(rows.count-1)
            return (rows,height,fits && height <= room.height)
        }
        var low: CGFloat = 1, high: CGFloat = 440
        for _ in 0..<14 { let middle = (low+high)/2; if rows(middle).fits { low = middle } else { high = middle } }
        let made = rows(low)
        var y = room.minY+max(0,(room.height-made.height)/2)
        for row in made.rows {
            let tall = row.sizes.map(\.height).max() ?? 0
            var x = room.minX+(room.width-row.sizes.reduce(0) { $0+$1.width }-between.width*CGFloat(row.sizes.count-1))/2
            for (place,tile) in row.sizes.enumerated() {
                // Names of one row stand on one line.
                tiles[own[row.from+place].id] = CGRect(x:x,y:y+tall-tile.height,width:tile.width,height:tile.height)
                x += tile.width+between.width
            }
            y += tall+between.height
        }
    }
    func desk(at point: CGPoint) -> Desk? { cards.first { $0.frame.contains(point) }?.desk }
    /// The nearest window that way, as the eye would find it.
    func next(from id: CGWindowID, _ dx: CGFloat, _ dy: CGFloat) -> CGWindowID? {
        guard let from = tiles[id] else { return nil }
        return tiles.filter { $0.key != id }.compactMap { other,frame -> (CGWindowID,CGFloat)? in
            let x = frame.midX-from.midX, y = frame.midY-from.midY, along = x*dx+y*dy, aside = abs(x*dy)+abs(y*dx)
            return along > 4 && aside <= along*3 ? (other,along+aside*2.5) : nil
        }.min { $0.1 != $1.1 ? $0.1 < $1.1 : $0.0 < $1.0 }?.0
    }
}

final class OverviewModel: ObservableObject {
    @Published private(set) var desks = [Desk]()
    @Published private(set) var windows = [Win]()
    @Published private(set) var spread = Spread() { didSet { resized.send() } }
    /// After the spread was set, as `$spread` tells before.
    let resized = PassthroughSubject<Void,Never>()
    @Published private(set) var text = ""
    @Published private(set) var showing = Showing.list
    @Published var selected: CGWindowID?
    @Published var pictures = [CGWindowID:NSImage]()
    @Published var note = ""
    @Published var control = true
    @Published var seeing = true
    /// The window under the mouse button, and how far it has been dragged.
    @Published private(set) var dragged: CGWindowID?
    @Published private(set) var offset = CGSize.zero
    @Published private(set) var target: UInt64?
    private var all = [Win]()
    private var size = CGSize.zero
    var close: () -> Void = {}
    var focus: (Win) -> Void = { _ in }
    /// Speaks the window that is chosen now.
    var say: (String) -> Void = { _ in }
    /// False when the window could not be moved.
    var move: (Win,Desk) -> Bool = { _,_ in false }
    /// To or from a desktop that is not shown. This has to leave the screen while it happens.
    var carry: (Win,Desk) -> Void = { _,_ in }
    var reload: () -> Void = {}
    /// The other way of showing them was picked. Room for it has to be made.
    var turned: () -> Void = {}
    var everyone: [CGWindowID] { all.map(\.id) }
    var displays: Int { Set(desks.map(\.display)).count }

    func show(_ desks: [Desk], _ windows: [Win], in size: CGSize, _ showing: Showing) {
        text = ""; note = ""; self.showing = showing
        update(desks,windows,in:size)
        selected = self.windows.first { window in desks.contains { $0.id == window.desk && $0.shown } }?.id ?? self.windows.first?.id
    }
    func update(_ desks: [Desk], _ windows: [Win], in size: CGSize) {
        self.desks = desks; all = windows; self.size = size
        arrange()
    }
    func fit(_ size: CGSize) { self.size = size; arrange() }
    func turn(_ other: Showing) {
        guard other != showing else { return }
        cancelDrag()
        showing = other
        turned()
    }
    func search(_ typed: String) { if typed != text { text = typed; arrange() } }
    private func arrange() {
        let query = Query(text)
        windows = query.isEmpty ? all : all.filter { Rank.score(query,[Field($0.app),Field($0.title)] + (names[$0.path] ?? [])) != nil }
        // A list is for reading down. While searching it leaves out desktops where nothing fits.
        let shown = showing == .list && !query.isEmpty ? desks.filter { desk in windows.contains { $0.desk == desk.id } } : desks
        spread = Spread(shown,windows,in:size,showing)
        if !windows.contains(where:{ $0.id == selected }) { selected = windows.first?.id }
    }
    /// Other names of an app by its place, so that 크롬 finds Chrome here as well.
    var names = [String:[Field]]()
    var chosen: Win? { windows.first { $0.id == selected } }

    func choose(_ window: Win? = nil) {
        guard let window = window ?? chosen else { return }
        close()
        focus(window)
    }
    func send(_ window: Win, to desk: Desk) {
        guard desk.id != window.desk, let from = desks.first(where:{ $0.id == window.desk }) else { return }
        guard window.state == .shown else { note = t("최소화하거나 가린 창은 연 다음에 옮길 수 있습니다","Minimized and hidden windows can be moved once they are open"); return }
        guard control else { note = t("창을 옮기려면 아래에서 권한을 허용하세요","To move windows, allow it below"); return }
        guard !desk.full, !from.full else { note = t("전체 화면은 옮길 수 없습니다","Full screen windows cannot be moved"); return }
        guard desk.shown, from.shown else { carry(window,desk); return }
        guard move(window,desk) else { note = t("‘\(window.name)’ 창을 옮기지 못했습니다","The window “\(window.name)” could not be moved"); return }
        let place = desk.title(displays)
        note = t("‘\(window.name)’ 창을 \(place)\(Hangul.toward(place)) 옮겼습니다","Moved “\(window.name)” to \(place)")
        if let place = all.firstIndex(where:{ $0.id == window.id }) { all[place].desk = desk.id }
        arrange()
        selected = window.id
        reload()
    }
    func takes(_ desk: Desk, _ window: Win) -> Bool { !desk.full && window.state == .shown && desk.id != window.desk && desks.contains { $0.id == window.desk && !$0.full } }
    /// The nearest desktop before or after its own that can take the chosen window.
    private func send(_ step: Int) {
        guard let window = chosen, let place = desks.firstIndex(where:{ $0.id == window.desk }) else { return }
        let others = step > 0 ? Array(desks[(place+1)...]) : desks[..<place].reversed()
        if let desk = others.first(where:{ takes($0,window) }) { send(window,to:desk) }
        else if window.state != .shown { note = t("최소화하거나 가린 창은 연 다음에 옮길 수 있습니다","Minimized and hidden windows can be moved once they are open") }
        else if desks[place].full { note = t("전체 화면은 옮길 수 없습니다","Full screen windows cannot be moved") }
    }
    func drag(_ window: Win, _ offset: CGSize, _ point: CGPoint) {
        if dragged != window.id { dragged = window.id; selected = window.id }
        self.offset = offset
        target = spread.desk(at:point).flatMap { takes($0,window) ? $0.id : nil }
    }
    func drop(_ window: Win, _ point: CGPoint) {
        dragged = nil; offset = .zero; target = nil
        if let desk = spread.desk(at:point) { send(window,to:desk) }
    }
    func cancelDrag() { dragged = nil; offset = .zero; target = nil }

    func key(_ code: Int, _ flags: NSEvent.ModifierFlags, composing: Bool = false, repeated: Bool = false) -> Bool {
        let held = flags.intersection([.command,.option,.control,.shift])
        if held == .command, code == kVK_LeftArrow || code == kVK_RightArrow { if !repeated { send(code == kVK_LeftArrow ? -1 : 1) }; return true }
        if held == .command, code == kVK_ANSI_1 || code == kVK_ANSI_2 { turn(code == kVK_ANSI_1 ? .list : .previews); return true }
        guard !composing, held.isEmpty || (code == kVK_Tab && held == .shift) else { return false }
        let before = selected
        defer { if selected != before, let window = chosen { say([window.name,window.name == window.app ? "" : window.app,window.note].filter { !$0.isEmpty }.joined(separator:", ")) } }
        func step(_ dx: CGFloat, _ dy: CGFloat) { if let id = selected, let next = spread.next(from:id,dx,dy) { selected = next } }
        switch code {
        // Beside a list there is nothing, so these move in the text.
        case kVK_LeftArrow where showing == .list, kVK_RightArrow where showing == .list: return false
        case kVK_LeftArrow: step(-1,0)
        case kVK_RightArrow: step(1,0)
        case kVK_UpArrow: step(0,-1)
        case kVK_DownArrow: step(0,1)
        case kVK_Tab:
            let order = desks.flatMap { desk in windows.filter { $0.desk == desk.id } }
            guard let place = order.firstIndex(where:{ $0.id == selected }) else { return true }
            selected = order[(place+(held == .shift ? -1 : 1)+order.count)%order.count].id
        case kVK_Return, kVK_ANSI_KeypadEnter: if !repeated { choose() }
        case kVK_Escape: if dragged != nil { cancelDrag() } else if text.isEmpty { close() } else { search("") }
        default: return false
        }
        return true
    }
}

struct OverviewView: View {
    static let bar: CGFloat = 52, foot: CGFloat = 36, list: CGFloat = 640
    @ObservedObject var model: OverviewModel
    var live = true
    private var listed: Bool { model.showing == .list }
    var body: some View {
        VStack(spacing:0) {
            HStack(spacing:10) {
                Image(systemName:"magnifyingglass").font(.system(size:15,weight:.medium)).foregroundStyle(Color.muted).accessibilityHidden(true)
                LiveField(text:Binding(get:{ model.text },set:{ model.search($0) }),prompt:t("열린 창 찾기","Find an open window"),label:t("열린 창 찾기","Find an open window"),size:17,focused:live,editable:live,
                          command:{ model.key(Int($0.keyCode),$0.modifierFlags,repeated:$0.isARepeat) })
                ClearButton(shown:!model.text.isEmpty,size:13) { model.search("") }
                HStack(spacing:2) { ForEach(Array(Showing.allCases.enumerated()),id:\.element) { index,one in choice(one,"⌘\(index+1)") } }
                    .padding(2).background(Theme.skin.edge(8).fill(Color.text.opacity(0.06)))
            }.padding(.leading,18).padding(.trailing,12).frame(height:Self.bar)
            Rule()
            if listed { list } else { previews }
            Rule()
            Foot(height:Self.foot) {
                if model.note.isEmpty { hint(listed ? "↑ ↓" : "← ↑ ↓ →",t("고르기","Choose")); hint("↩",t("이동","Go")); if model.desks.filter({ !$0.full }).count > 1 { hint("⌘← ⌘→",t("다른 데스크탑으로 보내기","Send to Another Desktop")) } }
                else { Text(model.note).font(Theme.font(12)).lineLimit(1).truncationMode(.middle) }
                Spacer(minLength:0)
                if !model.control { Button(t("창 옮기기 허용…","Allow Moving…")) { model.close(); Reach.askControl() }.controlSize(.small).fixedSize() }
                if !model.seeing { Button(listed ? t("창 제목 허용…","Allow Titles…") : t("창 미리보기 허용…","Allow Previews…")) { model.close(); _ = CGRequestScreenCaptureAccess() }.controlSize(.small).fixedSize() }
            }
        }
        .sheet()
        .id(Theme.stamp)
    }
    private func choice(_ one: Showing, _ key: String) -> some View {
        let on = model.showing == one
        return Button { model.turn(one) } label: {
            Image(systemName:one.symbol).font(.system(size:12,weight:.medium)).foregroundStyle(on ? Color.text : .muted).frame(width:30,height:22)
                .background(Theme.skin.edge(6).fill(on ? Color(nsColor:.controlColor) : .clear).shadow(color:.black.opacity(on ? 0.15 : 0),radius:1,y:0.5))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).focusable(false).help("\(one.name) \(key)").accessibilityLabel(one.name).accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: - List

    private var list: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(spacing:Spread.edge) {
                    ForEach(model.spread.cards,id:\.desk.id) { card in
                        let own = model.windows.filter { $0.desk == card.desk.id }, held = own.contains { $0.id == model.dragged }
                        VStack(spacing:0) {
                            heading(card.desk,own.count).padding(.horizontal,10).frame(height:Spread.title)
                            ForEach(own) { window in
                                let lifted = model.dragged == window.id
                                Line(window:window,model:model).frame(height:Spread.row)
                                    .background(Theme.skin.edge(Theme.row).fill(Color.paper).shadow(color:.black.opacity(0.25),radius:8,y:3).opacity(lifted ? 1 : 0))
                                    .offset(lifted ? model.offset : .zero).zIndex(lifted ? 1 : 0)
                                    .modifier(Drags(window:window,model:model)).id(window.id)
                            }
                            if own.isEmpty { nothing.padding(.horizontal,10).frame(maxWidth:.infinity,alignment:.leading).frame(height:Spread.row) }
                        }
                        .background(Theme.skin.edge(Theme.row).fill(Color.accent.opacity(model.target == card.desk.id ? 0.14 : 0)))
                        .overlay(Theme.skin.edge(Theme.row).strokeBorder(Color.accent,lineWidth:model.target == card.desk.id ? 2 : 0))
                        .zIndex(held ? 1 : 0)
                    }
                    if model.spread.cards.isEmpty { nothing.frame(maxWidth:.infinity).frame(height:Spread.row) }
                }.padding(Spread.edge).coordinateSpace(name:"spread")
            }.onChange(of:model.selected) { _,id in if let id, model.dragged == nil { reader.scrollTo(id) } }
        }
    }

    // MARK: - Previews

    private var previews: some View {
        ZStack(alignment:.topLeading) {
            Color.clear
            ForEach(model.spread.cards,id:\.desk.id) { card in
                let count = model.windows.filter { $0.desk == card.desk.id }.count, over = model.target == card.desk.id
                VStack(spacing:0) {
                    heading(card.desk,count).padding(.horizontal,14).frame(height:Spread.head)
                    if count == 0 { nothing.frame(maxWidth:.infinity,maxHeight:.infinity) }
                    Spacer(minLength:0)
                }
                .frame(width:card.frame.width,height:card.frame.height)
                .background(Theme.skin.edge(12).fill(over ? Color.accent.opacity(0.14) : Color.text.opacity(card.desk.shown ? 0.06 : 0.03)))
                .overlay(Theme.skin.edge(12).strokeBorder(Color.accent,lineWidth:over ? 2 : 0))
                .offset(x:card.frame.minX,y:card.frame.minY)
            }
            ForEach(model.windows) { window in
                if let frame = model.spread.tiles[window.id] {
                    let held = model.dragged == window.id
                    Tile(window:window,model:model).frame(width:frame.width,height:frame.height)
                        .scaleEffect(held ? 0.7 : 1).opacity(held ? 0.9 : 1)
                        .offset(x:frame.minX+(held ? model.offset.width : 0),y:frame.minY+(held ? model.offset.height : 0)).zIndex(held ? 1 : 0)
                        .modifier(Drags(window:window,model:model))
                }
            }
        }.coordinateSpace(name:"spread").frame(maxWidth:.infinity,maxHeight:.infinity)
    }

    private func heading(_ desk: Desk, _ count: Int) -> some View {
        HStack(spacing:6) {
            Text(desk.title(model.displays)).font(Theme.font(12,.semibold)).foregroundStyle(desk.shown ? Color.text : .muted)
            if desk.shown { Circle().fill(Color.accent).frame(width:6,height:6).help(t("지금 보이는 데스크탑","The desktop on show")).accessibilityLabel(t("지금 보이는 데스크탑","The desktop on show")) }
            Spacer(minLength:0)
            if count > 0 { Text("\(count)").font(Theme.font(11)).monospacedDigit().foregroundStyle(Color.muted).accessibilityLabel(t("창 \(count)개","\(count) \(count == 1 ? "window" : "windows")")) }
        }.lineLimit(1)
    }
    private var nothing: some View { Text(model.text.isEmpty ? t("열린 창이 없습니다","No open windows") : t("맞는 창이 없습니다","No window matches")).font(Theme.font(12)).foregroundStyle(Color.muted) }
    private func hint(_ key: String, _ text: String) -> some View { Hint(key:key,text:text) }
}

/// A click goes to the window, a drag takes it to another desktop.
private struct Drags: ViewModifier {
    let window: Win
    let model: OverviewModel
    func body(content: Content) -> some View {
        content.gesture(DragGesture(minimumDistance:6,coordinateSpace:.named("spread"))
            .onChanged { model.drag(window,$0.translation,$0.location) }.onEnded { if model.dragged == window.id { model.drop(window,$0.location) } })
            .onTapGesture { model.choose(window) }
    }
}

private struct Line: View {
    let window: Win
    @ObservedObject var model: OverviewModel
    @LocalState private var hovering = false
    private var chosen: Bool { model.selected == window.id }
    var body: some View {
        HStack(spacing:10) {
            Picture(path:window.path,size:22)
            Marked(text:window.name,query:Query(model.text),chosen:chosen).font(Theme.font(13)).lineLimit(1).truncationMode(.middle)
            Spacer(minLength:8)
            if window.state != .shown { Text(window.note).font(Theme.font(12)).foregroundStyle(chosen ? Color.onRowQuiet : .muted).lineLimit(1).fixedSize() }
            if !window.title.isEmpty { Text(window.app).font(Theme.font(12)).foregroundStyle(chosen ? Color.onRowQuiet : .muted).lineLimit(1).fixedSize() }
        }
        .padding(.horizontal,10).frame(maxHeight:.infinity)
        .ground(chosen,hovering)
        .contentShape(Rectangle()).onHover { hovering = $0 }
        .accessibilityElement(children:.ignore).accessibilityLabel("\(window.name), \(window.app)" + (window.state == .shown ? "" : ", " + window.note))
        .accessibilityAddTraits(chosen ? [.isButton,.isSelected] : .isButton).accessibilityAction { model.choose(window) }
    }
}

private struct Tile: View {
    let window: Win
    @ObservedObject var model: OverviewModel
    @LocalState private var hovering = false
    private var chosen: Bool { model.selected == window.id }
    var body: some View {
        let picture = model.pictures[window.id], shape = Theme.skin.edge(7)
        VStack(spacing:0) {
            Group {
                if let picture { Image(nsImage:picture).resizable().interpolation(.high) }
                else {
                    // The window's own shape, so that it is known by its size.
                    Color(nsColor:.controlBackgroundColor).overlay(Color.white.opacity(0.07))
                        .overlay(alignment:.top) { Color.text.opacity(0.05).frame(height:12) }
                        .overlay(Image(nsImage:Icons.file(window.path)).resizable().aspectRatio(contentMode:.fit).frame(maxWidth:44,maxHeight:44).padding(6))
                }
            }
            .aspectRatio(window.bounds.width/max(1,window.bounds.height),contentMode:.fit)
            .clipShape(shape).overlay(shape.strokeBorder(Color.text.opacity(0.14),lineWidth:0.5))
            .shadow(color:.black.opacity(0.18),radius:5,y:2)
            .overlay(Theme.skin.edge(10).strokeBorder(chosen ? Color.accent : Color.text.opacity(hovering ? 0.25 : 0),lineWidth:3).padding(-4))
            .frame(maxWidth:.infinity,maxHeight:.infinity)
            HStack(spacing:5) {
                // Without a picture the icon is already there, only larger.
                if picture != nil { Picture(path:window.path,size:14) }
                Text(window.name + (window.state == .shown ? "" : " · " + window.note)).font(Theme.font(11,chosen ? .semibold : .regular)).lineLimit(1).truncationMode(.middle)
            }
            .foregroundStyle(chosen ? Color.badge : .text)
            .padding(.horizontal,7).frame(height:18).background(Theme.skin.edge(9).fill(chosen ? Color.accent : .clear))
            .frame(height:Spread.label,alignment:.bottom)
        }
        .contentShape(Rectangle()).onHover { hovering = $0 }
        .accessibilityElement(children:.ignore).accessibilityLabel("\(window.name), \(window.app)")
        .accessibilityAddTraits(chosen ? [.isButton,.isSelected] : .isButton).accessibilityAction { model.choose(window) }
    }
}
