import SwiftUI

/// The page of the settings for names of one's own.
struct OwnSettings: View {
    @ObservedObject var model: RunModel
    @FocusState private var writing: String?
    private var key: String { let key = model.prefs.key(.menu); return key.isOff ? t("동작 메뉴","the actions menu") : key.label }

    var body: some View {
        Section(t("별명","Aliases")) {
            ForEach(model.prefs.nicks) { nick in
                HStack(spacing:10) {
                    icon(nick).frame(width:20,height:20)
                    Text(entry(nick)?.title ?? nick.title).lineLimit(1).truncationMode(.middle).frame(width:130,alignment:.leading)
                        .foregroundStyle(entry(nick) == nil ? Color.secondary : .primary).help(entry(nick) == nil ? t("이 Mac에 없습니다","Not on this Mac") : nick.title)
                    TextField(t("별명","Aliases"),text:text(\.nicks,nick.id,\.names),prompt:Text(t("업무, 회사","work, office"))).labelsHidden().focused($writing,equals:nick.id)
                    remove(t("‘\(nick.title)’ 별명 지우기","Remove the alias for “\(nick.title)”")) { model.prefs.nicks.removeAll { $0.id == nick.id } }
                }
            }
            HStack(alignment:.top) {
                note(t("앱, 설정, 명령을 원하는 이름으로도 찾습니다. 여러 개는 쉼표로 나눕니다. 검색에서 항목을 고르고 \(key)를 눌러 추가해도 됩니다.","Find apps, settings and commands by names of your own. Separate several with commas. You can also choose a result in the search and press \(key)."))
                Spacer()
                Menu(t("추가","Add")) {
                    choices(t("앱","Apps"),.app); choices(t("시스템 설정","System Settings"),.pane); choices(t("명령","Commands"),.command)
                }.fixedSize()
            }
        }
        Section(t("내 바로가기","My Shortcuts")) {
            ForEach(model.prefs.spots) { spot in
                VStack(alignment:.leading,spacing:6) {
                    HStack(spacing:10) {
                        TextField(t("이름","Name"),text:text(\.spots,spot.id,\.names),prompt:Text(t("이름","Name"))).labelsHidden().frame(width:120).focused($writing,equals:spot.id)
                        TextField(t("주소","Address"),text:text(\.spots,spot.id,\.address),prompt:Text("https://…")).labelsHidden()
                        remove(t("‘\(spot.titles.first ?? "바로가기")’ 지우기","Remove “\(spot.titles.first ?? "shortcut")”")) { model.prefs.spots.removeAll { $0.id == spot.id } }
                    }
                    if let problem = spot.problem { Text(problem).font(.system(size:11)).foregroundStyle(Color.orange) }
                    else if spot.seeks, let name = spot.titles.first { note(t("‘\(name) 찾을 말’처럼 입력하면 바로 찾습니다.","Type “\(name)” and what to look for.")) }
                }
            }
            HStack(alignment:.top) {
                note(t("주소를 이름으로 엽니다. 주소에 \(Spot.slot)를 넣으면 이름 뒤에 쓴 말을 그 자리에 넣어 찾습니다. 이 Mac에만 저장하고, 고를 때만 엽니다.","Opens an address by its name. With \(Spot.slot) in the address, what you type after the name goes there. Kept on this Mac only, and opened only when you choose it."))
                Spacer()
                Menu(t("추가","Add")) {
                    Button(t("새 바로가기","New Shortcut")) { model.addSpot(Spot()) }
                    Divider()
                    ForEach(Spot.samples) { sample in Button(t("\(sample.titles[0]) 검색","Search \(sample.titles[0])")) { model.addSpot(sample) } }
                }.fixedSize()
            }
        }
        Section(t("스니펫","Snippets")) {
            ForEach(model.prefs.snips) { snip in
                VStack(alignment:.leading,spacing:6) {
                    HStack(spacing:10) {
                        TextField(t("이름","Name"),text:text(\.snips,snip.id,\.names),prompt:Text(t("이름","Name"))).labelsHidden().focused($writing,equals:snip.id)
                        remove(t("‘\(snip.titles.first ?? "스니펫")’ 지우기","Remove “\(snip.titles.first ?? "snippet")”")) { model.prefs.snips.removeAll { $0.id == snip.id } }
                    }
                    TextEditor(text:text(\.snips,snip.id,\.text)).font(.system(size:12)).frame(height:56).scrollContentBackground(.hidden).padding(4)
                        .background(.background,in:RoundedRectangle(cornerRadius:5)).overlay(RoundedRectangle(cornerRadius:5).strokeBorder(Color.primary.opacity(0.12)))
                        .accessibilityLabel(t("붙여넣을 글","Text to paste"))
                    if let problem = snip.problem { Text(problem).font(.system(size:11)).foregroundStyle(Color.orange) }
                }
            }
            HStack(alignment:.top) {
                note(t("자주 쓰는 글을 이름으로 붙여넣습니다. \(slots)는 붙여넣을 때 채웁니다. 이 Mac에 암호화하지 않고 저장하므로 비밀번호는 적지 마세요.","Pastes a text you use often by its name. \(slots) are filled in when it is pasted. Snippets are kept on this Mac without encryption, so do not put passwords here."))
                Spacer()
                Button(t("추가","Add")) { model.addSnip() }.fixedSize()
            }
        }
        Section(t("스크립트와 단축어","Scripts and Apple Shortcuts")) {
            HStack(alignment:.top) {
                note(t("폴더에 넣은 스크립트를 이름으로 실행합니다. 이름 뒤에 쓴 말은 스크립트에 넘깁니다. macOS 단축어 앱에서 만든 단축어도 이름으로 실행합니다. 스크립트는 이 Mac에서 할 수 있는 일을 모두 할 수 있으니 내용을 확인한 스크립트만 넣으세요.","Runs the scripts in this folder by their names and hands them what you type after the name. Shortcuts from the Shortcuts app run by their names as well. A script can do anything you can do on this Mac, so only add ones you know."))
                Spacer()
                Button(t("폴더 열기","Open Folder"),action:model.openScripts).fixedSize()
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
    private var slots: String { Snip.slots.map { Tongue.english ? $0.1 : $0.0 }.joined(separator:" ") }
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
