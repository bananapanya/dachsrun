import SwiftUI

/// The first thing seen: how to open the search, what to try, and what each permission is for. Nothing here has to be done.
struct WelcomeView: View {
    /// Taller where it has to say how to allow DachsRun.
    static var size: CGSize { CGSize(width:560,height:Reach.grant.steps == nil ? 735 : 800) }
    private let size = Self.size
    @ObservedObject var model: RunModel
    var attempt: (String) -> Void = { _ in }
    var done: () -> Void = {}
    @LocalState private var grant = Reach.grant
    @LocalState private var pictures = Reach.pictures
    @LocalState private var login = LoginItem.on
    private static var tries: [(String,String)] {
        Tongue.english ? [("safrai","finds Safari, typo and all"),("10km mi","converts units"),("emoji heart","pastes an emoji"),("left half","moves the window you were using")]
            : [("ㅅㅈ","초성으로 설정을 찾습니다"),("rPtksrl","한/영을 잘못 두고 쳐도 계산기를 찾습니다"),("3만 5천 * 12","한글 단위로 계산합니다"),("이모지 하트","이모지를 찾아 붙여넣습니다")]
    }
    var body: some View {
        VStack(spacing:0) {
            Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:72,height:72).accessibilityHidden(true).padding(.top,22)
            Text(t("DachsRun을 시작합니다","Welcome to DachsRun")).font(.system(size:20,weight:.semibold)).padding(.top,6).accessibilityAddTraits(.isHeader)
            HStack(spacing:6) {
                if model.prefs.key.isOff { Text(t("메뉴 막대의 아이콘을 눌러 엽니다.","Click the icon in the menu bar to open it.")) }
                else {
                    Text(t("어디서나","Press")); Text(model.prefs.key.label).fontWeight(.semibold).padding(.horizontal,7).padding(.vertical,2).background(.quaternary,in:RoundedRectangle(cornerRadius:5))
                    Text(t("키로 엽니다.","anywhere to open it."))
                }
            }.foregroundStyle(.secondary).padding(.top,4)
            if !model.keyNote.isEmpty { Text(model.keyNote).font(.system(size:11)).foregroundStyle(Color.orange).padding(.top,4) }
            Form {
                Section(t("눌러서 해 보기","Try one")) {
                    ForEach(Self.tries,id:\.0) { typed,what in
                        Button { attempt(typed) } label: {
                            HStack { Text(typed).fontWeight(.medium); Spacer(); Text(what).foregroundStyle(.secondary); Image(systemName:"chevron.right").font(.system(size:10)).foregroundStyle(.tertiary) }.contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
                Section(t("권한","Permissions")) {
                    line(Paster.permission,t("창 옮기기, 붙여넣기, 브라우저 탭 찾기에 씁니다","To move windows, paste and find browser tabs"),grant == .all,partly:grant == .some) { Reach.askControl() }
                    if let steps = grant.steps { Text(steps).font(.system(size:11)).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true) }
                    line(t("화면 기록","Screen Recording"),t("창 제목, 미리보기, 화면 캡처에 씁니다. 캡처를 고를 때만 화면을 남깁니다","For window titles, previews and captures. A picture is kept only when you capture"),pictures) { _ = CGRequestScreenCaptureAccess() }
                    Text(t("없어도 앱, 파일, 설정, 계산은 됩니다. 나중에 필요할 때 다시 묻습니다.","Apps, files, settings and sums work without them. You are asked again when one is needed.")).font(.system(size:11)).foregroundStyle(.secondary)
                }
                Section {
                    Toggle(t("로그인 시 자동 실행","Open at login"),isOn:Binding(get:{ login },set:{ _ = LoginItem.set($0); login = LoginItem.on }))
                    Toggle(t("클립보드 기록","Clipboard history"),isOn:$model.prefs.clips)
                    Toggle(t("업데이트 자동 확인","Check for updates automatically"),isOn:$model.prefs.autoUpdate).disabled(model.updater.blocked != nil)
                }
            }.formStyle(.grouped)
            HStack {
                Text(t("메뉴 막대 아이콘 우클릭 › 도움말에서 다시 볼 수 있습니다.","You can see this again under Help in the menu of the menu bar icon.")).font(.system(size:11)).foregroundStyle(.secondary)
                Spacer()
                Button(t("시작하기","Start"),action:done).keyboardShortcut(.defaultAction)
            }.padding(.horizontal,20).padding(.vertical,14)
        }
        .frame(width:size.width,height:size.height)
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in grant = Reach.grant; pictures = Reach.pictures; login = LoginItem.on }
    }
    private func line(_ name: String, _ what: String, _ given: Bool, partly: Bool = false, _ ask: @escaping () -> Void) -> some View {
        HStack {
            VStack(alignment:.leading,spacing:2) { Text(name); Text(what).font(.system(size:11)).foregroundStyle(.secondary) }
            Spacer()
            if given { Label(t("허용됨","Allowed"),systemImage:"checkmark.circle.fill").foregroundStyle(.green) } else { if partly { Text(t("일부 앱만 허용됨","Some apps only")).foregroundStyle(.orange) }; Button(partly ? t("모두 허용…","Allow All…") : t("허용…","Allow…"),action:ask) }
        }.accessibilityElement(children:.combine)
    }
}
