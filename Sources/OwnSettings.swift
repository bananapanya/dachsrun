import SwiftUI

/// The page of the settings for names of one's own.
struct OwnSettings: View {
    @ObservedObject var model: RunModel
    @FocusState private var writing: String?
    private var key: String { let key = model.prefs.key(.menu); return key.isOff ? "동작 메뉴" : key.label }

    var body: some View {
        Section("별명") {
            ForEach(model.prefs.nicks) { nick in
                HStack(spacing:10) {
                    icon(nick).frame(width:20,height:20)
                    Text(entry(nick)?.title ?? nick.title).lineLimit(1).truncationMode(.middle).frame(width:130,alignment:.leading)
                        .foregroundStyle(entry(nick) == nil ? Color.secondary : .primary).help(entry(nick) == nil ? "이 Mac에 없습니다" : nick.title)
                    TextField("별명",text:text(\.nicks,nick.id,\.names),prompt:Text("업무, 회사")).labelsHidden().focused($writing,equals:nick.id)
                    remove("‘\(nick.title)’ 별명 지우기") { model.prefs.nicks.removeAll { $0.id == nick.id } }
                }
            }
            HStack(alignment:.top) {
                note("앱, 설정, 명령을 원하는 이름으로도 찾습니다. 여러 개는 쉼표로 나눕니다. 검색에서 항목을 고르고 \(key)를 눌러 추가해도 됩니다.")
                Spacer()
                Menu("추가") {
                    choices("앱",.app); choices("시스템 설정",.pane); choices("명령",.command)
                }.fixedSize()
            }
        }
        Section("내 바로가기") {
            ForEach(model.prefs.spots) { spot in
                VStack(alignment:.leading,spacing:6) {
                    HStack(spacing:10) {
                        TextField("이름",text:text(\.spots,spot.id,\.names),prompt:Text("이름")).labelsHidden().frame(width:120).focused($writing,equals:spot.id)
                        TextField("주소",text:text(\.spots,spot.id,\.address),prompt:Text("https://…")).labelsHidden()
                        remove("‘\(spot.titles.first ?? "바로가기")’ 지우기") { model.prefs.spots.removeAll { $0.id == spot.id } }
                    }
                    if let problem = spot.problem { Text(problem).font(.system(size:11)).foregroundStyle(Color.orange) }
                    else if spot.seeks, let name = spot.titles.first { note("‘\(name) 찾을 말’처럼 입력하면 바로 찾습니다.") }
                }
            }
            HStack(alignment:.top) {
                note("주소를 이름으로 엽니다. 주소에 \(Spot.slot)를 넣으면 이름 뒤에 쓴 말을 그 자리에 넣어 찾습니다. 이 Mac에만 저장하고, 고를 때만 엽니다.")
                Spacer()
                Menu("추가") {
                    Button("새 바로가기") { model.addSpot(Spot()) }
                    Divider()
                    ForEach(Spot.samples) { sample in Button("\(sample.titles[0]) 검색") { model.addSpot(sample) } }
                }.fixedSize()
            }
        }
        .onAppear(perform:write)
        .onChange(of:model.naming) { write() }
    }
    /// Puts the cursor into the line that was just added, once it is there.
    private func write() {
        guard let id = model.naming else { return }
        DispatchQueue.main.asyncAfter(deadline:.now()+0.15) { writing = id; model.naming = nil }
    }
    private func entry(_ nick: Nick) -> Entry? { model.installed.first { $0.id == nick.id } }
    @ViewBuilder private func icon(_ nick: Nick) -> some View {
        if let entry = entry(nick) { EntryIcon(entry:entry,factor:0.75) } else { Image(systemName:"questionmark.app").foregroundStyle(Color.secondary) }
    }
    private func choices(_ name: String, _ kind: Entry.Kind) -> some View {
        Menu(name) {
            ForEach(model.installed.filter { $0.kind == kind }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }) { entry in
                Button(entry.title) { model.addNick(entry) }
            }
        }
    }
    /// Found by its identifier each time, since a line may be gone while its field still writes.
    private func text<Item:Identifiable>(_ list: WritableKeyPath<Preferences,[Item]>, _ id: String, _ part: WritableKeyPath<Item,String>) -> Binding<String> where Item.ID == String {
        Binding(get:{ model.prefs[keyPath:list].first { $0.id == id }?[keyPath:part] ?? "" },
                set:{ value in if let index = model.prefs[keyPath:list].firstIndex(where:{ $0.id == id }) { model.prefs[keyPath:list][index][keyPath:part] = value } })
    }
    private func remove(_ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action:action) { Image(systemName:"minus.circle").foregroundStyle(Color.secondary) }.buttonStyle(.plain).help(label).accessibilityLabel(label)
    }
    private func note(_ text: String) -> some View {
        Text(text).font(.system(size:11)).foregroundStyle(Color.secondary).fixedSize(horizontal:false,vertical:true)
    }
}
