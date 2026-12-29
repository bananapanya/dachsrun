import AppKit
import Carbon.HIToolbox
import Combine

final class RunModel: ObservableObject {
    /// As many rows as are shown unless the settings say otherwise.
    static let most = 8
    private var most: Int { prefs.rows }
    @Published private(set) var text = ""
    @Published private(set) var shown = [Entry]() { didSet { resize() } }
    @Published private(set) var query = Query("")
    @Published var selected = 0
    /// The acts of the chosen row, while they are shown in its place.
    @Published private(set) var menu: [Act]? { didSet { if menu == nil, !sift.isEmpty { sift = "" }; resize() } }
    /// There are more or fewer rows or acts now. Told after they are set: `$shown` and `$menu` tell before, and a window that is sized then
    /// draws the old rows once more, cut off, and keeps them.
    let resized = PassthroughSubject<Void,Never>()
    /// Several values often change together. The window waits for the last of them, or the field would be given a text that is no longer meant.
    private var changing = 0
    private func resize() { if changing == 0 { resized.send() } }
    private func together(_ change: () -> Void) { changing += 1; change(); changing -= 1; resize() }
    /// What was typed to find one of them.
    @Published private(set) var sift = ""
    @Published var picked = 0
    /// The page the settings show.
    @Published var pane = Pane.general
    /// Whether scrolling and the Hangul key are changed as the settings say.
    @Published var inputs = InputState()
    @Published var keyNote = ""
    @Published var windowsNote = ""
    @Published var clipNote = ""
    @Published var hotNote = ""
    @Published private(set) var habits: Habits
    @Published var prefs: Preferences { didSet {
        guard prefs != oldValue else { return }
        prefs.save(store)
        if prefs.nicks != oldValue.nicks || prefs.spots != oldValue.spots || prefs.snips != oldValue.snips { gather() }
        changed(oldValue)
        refresh()
    } }
    /// What is on this Mac, and the same with the names and places of the user.
    private(set) var installed = [Entry]()
    private(set) var catalog = [Entry]()
    /// The name or place that was just added, to write in it at once.
    @Published var naming: String?
    /// The entry that waits for a key of its own in the settings.
    @Published var keying: String?
    /// The browsers and assistants of this Mac, as they were last read.
    @Published var outside = Outside()
    let updater = RunUpdater()
    private let store: UserDefaults
    private var scanned = Date.distantPast, scanning = false
    /// Files found for what was typed last. They come in a moment after the rest.
    private var filed = [Entry]()
    /// What the dictionaries say to the word that was asked last. Nil until they have answered.
    private var meant: [Entry]?, meantFor: Words.Asked?
    /// The tabs of the open browsers, read once each time the search opens and something is typed.
    private var tabs = [Entry]()
    private var tabsRead = false, tabsTurn = 0
    /// The apps that were open when the search was.
    @Published private(set) var open = [OpenApp]()
    /// Their windows, the front one first. Read when the search opens, and forgotten when it closes.
    @Published private(set) var windows = [Win]()
    private var windowsTurn = 0
    /// The apps that were folded or unfolded by hand since the search opened.
    private var turned = [String:Bool]()
    /// What was typed when the search closed before anything was opened, and when that was. Kept in memory only.
    private var left: (text: String, at: Date)?
    /// Whether the text came back by itself, so that the next letter takes its place.
    private(set) var returned = false
    /// How long it comes back.
    static let returns = 60.0

    var close: () -> Void = {}
    var openSettings: () -> Void = {}
    var openScripts: () -> Void = {}
    /// Speaks for those who do not see the list, after a moment.
    var say: (String,Double) -> Void = { _,_ in }
    var changed: (Preferences) -> Void = { _ in }
    var choosingKey: (Bool) -> Void = { _ in }
    /// Does to an entry what was asked.
    var act: (Entry,Act) -> Void = { _,_ in }
    var scan: () -> [Entry] = Catalog.scan
    /// Reads which browsers and assistants are installed.
    var look: () -> Outside = { Outside() }
    /// Looks for files and answers later, on the main thread.
    var find: (String,@escaping ([Entry]) -> Void) -> Void = { _,_ in }
    /// Looks a word up and answers later, on the main thread.
    var define: (Words.Asked,@escaping ([Words.Sense]) -> Void) -> Void = { _,_ in }
    /// The timers and alarms that wait, the next one first.
    var alarms: () -> [Alarm] = { [] }
    /// Reads the tabs and answers later, on the main thread, with whether all of them are in.
    var readTabs: (@escaping ([Tab],Bool) -> Void) -> Void = { _ in }
    var readOpen: () -> [OpenApp] = { [] }
    /// Reads the windows and answers on the main thread, more than once when their names come later.
    var readWindows: (@escaping ([Win]) -> Void) -> Void = { _ in }
    /// Whether the app at this place is open, and so can be quit.
    var running: (URL) -> Bool = { _ in false }

    init(store: UserDefaults) {
        self.store = store
        prefs = .load(store)
        habits = .load(store)
    }

    // MARK: - The list

    func show(_ now: Date = Date()) {
        let back = left.flatMap { (0..<Self.returns).contains(now.timeIntervalSince($0.at)) ? $0.text : nil } ?? ""
        text = ""
        forget()
        turned = [:]
        open = readOpen()
        gather()
        text = back
        returned = !back.isEmpty
        readRooms()
        refresh()
        if returned { seek(); seekTabs(); seekWord() }
        load()
    }
    private func readRooms(near: Bool = false) {
        let turn = windowsTurn
        readWindows { [weak self] found in
            guard let self, self.windowsTurn == turn, found != self.windows else { return }
            self.windows = found
            self.relist(near:near)
        }
    }
    /// Reads again what is open, after something was closed from the list. The choice stays where it was, for the next one.
    func reread() {
        open = readOpen()
        gather()
        relist(near:true)
        readRooms(near:true)
    }
    /// What the field shows: the search, or what is looked for among the acts while they are shown.
    var typed: String { menu == nil ? text : sift }
    func type(_ typed: String) {
        guard menu != nil, let entry = chosen else { search(typed); return }
        guard typed != sift else { return }
        let query = Query(typed)
        var found = [(act: Act, score: Double, place: Int)]()
        for (place,act) in acts(entry).enumerated() {
            let fields = ([name(act,entry)] + act.others).map { Field($0) }
            if let score = query.isEmpty ? 0 : Rank.score(query,fields) { found.append((act,score,place)) }
        }
        together {
            menu = found.sorted { $0.score != $1.score ? $0.score > $1.score : $0.place < $1.place }.map(\.act)
            sift = typed
            picked = 0
        }
        say(spoken,0.8)
    }
    func search(_ typed: String) {
        returned = false
        guard typed != text else { return }
        text = typed
        refresh()
        seek()
        seekTabs()
        seekWord()
        // Once the typing has stopped, and the letters themselves were spoken.
        say(text.isEmpty ? "" : spoken,0.8)
    }
    /// The chosen row as it is read aloud: what it is, and which one of how many.
    var spoken: String {
        if let menu, let entry = chosen {
            guard menu.indices.contains(picked) else { return t("결과 없음","No results") }
            return name(menu[picked],entry) + ", " + t("\(menu.count)개 중 \(picked+1)번째","\(picked+1) of \(menu.count)")
        }
        guard let entry = chosen else { return text.isEmpty ? "" : t("결과 없음","No results") }
        return [entry.title,entry.detail,isOpen(entry) ? t("열려 있음","Open") : "",t("\(shown.count)개 중 \(selected+1)번째","\(selected+1) of \(shown.count)")].filter { !$0.isEmpty }.joined(separator:", ")
    }
    /// A sum is no name of a file. An address may be one: report.pdf has the form of both.
    private var seeks: Bool {
        let typed = text.trimmingCharacters(in:.whitespacesAndNewlines)
        return prefs.files && !told && Files.predicate(typed) != nil && !worked(typed)
    }
    /// What says itself what it looks for: nothing else is mixed in.
    private var told: Bool { Emoji.asked(text) != nil || Bell.opens(text) || wanted != nil }
    /// The word whose meaning is asked for. 내용 계약 의미 looks inside files.
    private var wanted: Words.Asked? { prefs.files && Files.inside(text.trimmingCharacters(in:.whitespacesAndNewlines)) != nil ? nil : Words.asked(text) }
    /// A sum, an amount or a colour, which is no name of anything. #1234 may also be the number of something.
    private func worked(_ typed: String) -> Bool { Calc.value(typed) != nil || Units.read(typed) != nil || Shade.read(typed) != nil && !(typed.hasPrefix("#") && (typed.count <= 5 || typed.dropFirst().allSatisfy(\.isNumber))) }
    private func seekWord() {
        guard let asked = wanted else { (meant,meantFor) = (nil,nil); return }
        let typed = text
        define(asked) { [weak self] found in
            guard let self, self.text == typed else { return }
            self.meantFor = asked
            self.meant = found.isEmpty ? [Words.missing(asked)] : Words.entries(found)
            self.relist()
        }
    }
    private func seek() {
        guard seeks else { return }
        let asked = text
        find(asked.trimmingCharacters(in:.whitespacesAndNewlines)) { [weak self] found in
            guard let self, self.text == asked else { return }
            self.filed = found
            self.relist()
        }
    }
    /// One letter names too many tabs and windows, and a sum none.
    private var names: Bool {
        let typed = text.trimmingCharacters(in:.whitespacesAndNewlines)
        return Search.normalize(typed).count >= 2 && !told && Files.inside(typed) == nil && !worked(typed)
    }
    /// Windows to be found by their own name. Those of an app that is found itself are under that, and a browser's are known by their tabs.
    private func rooms(_ apps: [String]) -> [Entry] {
        let apps = Set(apps), read = prefs.tabs ? Set(tabs.compactMap { entry -> pid_t? in if case .tab(let tab) = entry.action { return tab.pid } else { return nil } }) : []
        return windows.filter { !$0.title.isEmpty && !apps.contains("app:" + $0.bundle) && !read.contains($0.pid) }.map { $0.entry() }
    }
    private func seekTabs() {
        guard prefs.tabs, names, !tabsRead else { return }
        tabsRead = true
        let turn = tabsTurn
        readTabs { [weak self] found,complete in
            guard let self, self.tabsTurn == turn else { return }
            // A busy browser may answer only in part. It is asked again with the next letter.
            if !complete { self.tabsRead = false }
            guard complete || found.count > self.tabs.count else { return }
            self.tabs = found.enumerated().map { $1.entry($0) }
            self.relist()
        }
    }
    /// The names of tabs and windows are not kept once the search is closed.
    func forget() {
        left = text.isEmpty ? nil : (text,Date())
        tabsTurn += 1
        tabsRead = false
        tabs = []
        windowsTurn += 1
        windows = []
        (meant,meantFor) = (nil,nil)
        // The rows of the last search name them too.
        if shown.contains(where:{ [.tab,.window].contains($0.kind) }) { shown.removeAll { [.tab,.window].contains($0.kind) } }
    }
    private func bundle(_ entry: Entry) -> String? { entry.kind == .app ? String(entry.id.dropFirst("app:".count)) : nil }
    func isOpen(_ entry: Entry) -> Bool { bundle(entry).map { bundle in open.contains { $0.bundle == bundle } } ?? false }

    // MARK: - The windows of an app

    /// The windows of the app in this row.
    func windows(_ entry: Entry) -> [Win] { bundle(entry).map { bundle in windows.filter { $0.bundle == bundle } } ?? [] }
    /// One window is what the app itself opens, so only several are worth a row each.
    func folds(_ entry: Entry) -> Bool { windows(entry).count > 1 }
    /// Whether they are listed under it now.
    func unfolded(_ entry: Entry) -> Bool { shown.contains { $0.under == entry.id } }
    /// The app the chosen row belongs to: the row itself, or the one a window is listed under.
    private var head: Entry? { chosen.flatMap { row in row.under.map { id in shown.first { $0.id == id } } ?? (row.kind == .app ? row : nil) } }
    func fold(_ entry: Entry) {
        guard folds(entry) else { return }
        turned[entry.id] = !unfolded(entry)
        refresh()
        selected = shown.firstIndex { $0.id == entry.id } ?? 0
    }
    /// Puts the windows of an app under its row. With something typed only the first row opens by itself, so that the others stay in reach.
    private func unfold(_ list: [Entry]) -> [Entry] {
        let wide = Set(list.enumerated().filter { index,entry in folds(entry) && turned[entry.id] ?? (prefs.unfolds && (query.isEmpty || index == 0)) }.map(\.element.id))
        guard !wide.isEmpty else { return list }
        return list.flatMap { entry -> [Entry] in
            // A window that was found by its name is not listed twice.
            if case .window(let window) = entry.action, wide.contains("app:" + window.bundle) { return [] }
            guard wide.contains(entry.id) else { return [entry] }
            return [entry] + windows(entry).enumerated().map { $1.entry(under:entry,$0+1) }
        }
    }
    /// Reads the installed apps again now and then, away from the main thread. The search uses the last list until then.
    func load(after age: Double = 60) {
        guard !scanning, Date().timeIntervalSince(scanned) > age else { return }
        scanning = true
        let scan = scan, look = look
        DispatchQueue.global(qos:.userInitiated).async { [weak self] in
            let found = scan(), seen = look()
            DispatchQueue.main.async {
                guard let self else { return }
                self.scanning = false
                self.scanned = Date()
                if self.outside != seen { self.outside = seen }
                self.use(found)
            }
        }
    }
    func use(_ found: [Entry]) {
        installed = found
        gather()
        relist()
    }
    /// What is installed, and the open apps that lie elsewhere: one that was just built, or one inside another app.
    private func gather() {
        let known = Set(installed.map(\.id))
        catalog = prefs.own(installed + open.filter { !known.contains("app:" + $0.bundle) }.compactMap(\.entry))
    }
    /// A row that was chosen by hand stays chosen when the list is made again under it, and so do the acts on show.
    /// The first row was chosen by nobody, so whatever comes first takes its place.
    /// Near keeps the place when the row itself is gone.
    private func relist(near: Bool = false) {
        changing += 1
        defer { changing -= 1; resize() }
        let kept = selected > 0 || menu != nil ? chosen : nil, acts = menu, act = picked, typed = sift, last = selected
        refresh()
        if near { selected = max(0,min(last,shown.count-1)) }
        // A tab is numbered anew each time they are read, so it is known by what it opens.
        guard let kept, let place = shown.firstIndex(where:{ kept.kind == .tab ? $0.action == kept.action : $0.id == kept.id }) else { return }
        selected = place
        if let acts { menu = acts; sift = typed; picked = act }
    }
    private func refresh() {
        query = Query(text)
        // Files that still fit stay until the new ones are in, so that the list does not blink at every letter.
        // What is inside of them cannot be told here, so those stay too.
        filed = !seeks ? [] : Files.inside(text) != nil ? filed : filed.filter { Rank.score(query,$0.fields) != nil }
        together {
            shown = unfold(query.isEmpty ? usual() : found())
            selected = 0
            menu = nil
        }
    }
    private func usual(_ now: Date = Date()) -> [Entry] {
        let often = !prefs.learns ? [] : catalog.map { ($0,habits.weight($0.id,now:now)) }.filter { $0.1 > 0.05 }.sorted { $0.1 > $1.1 }.prefix(5).map(\.0)
        // All that is open follows. What does not fit is further down.
        let known = Set(often.map(\.id)), apps = Dictionary(catalog.filter { $0.kind == .app }.map { ($0.id,$0) },uniquingKeysWith:{ first,_ in first })
        var rest = open.compactMap { app in apps["app:" + app.bundle].map { ($0,app.front) } }.filter { !known.contains($0.0.id) }
        // The app in use comes last, as nobody goes where they are. With several windows there is somewhere to go, so it is next to the first.
        if let place = rest.firstIndex(where:{ $0.1 && folds($0.0) }) { let one = rest.remove(at:place); rest.insert(one,at:min(1,rest.count)) }
        return often + rest.map(\.0)
    }
    private func found(_ now: Date = Date()) -> [Entry] {
        let typed = text.trimmingCharacters(in:.whitespacesAndNewlines)
        // These say what they look for, so nothing else is mixed in.
        if let word = Emoji.asked(text) { return Emoji.find(word) }
        if let asked = wanted {
            // The rows of the last word stay until the new ones are in, but ↩ already opens the new one.
            var rows = meant ?? [Words.waiting(asked)]
            if meantFor != asked { rows = rows.map { Entry(id:$0.id,kind:$0.kind,title:$0.title,detail:$0.detail,icon:$0.icon,action:.word(asked.word,""),note:$0.note) } }
            // 네이버 산책 뜻 is still a search in a place of one's own.
            let own = prefs.spots.compactMap { $0.entry(typed) } + Scripts.asked(typed,catalog)
            return Array(own.prefix(3)) + rows + [prefs.engine.entry(typed)] + (prefs.asks ? [prefs.assistant.entry(typed)] : [])
        }
        let running = alarms().map { Bell.entry($0,now:now) }
        // Those that run come last, or a second ↩ would turn one off.
        if Bell.opens(text) { return Bell.offers(now:now) + running }
        if prefs.files, let inside = Files.inside(typed) { return filed + [prefs.engine.entry(inside)] }
        // By that word alone they come after the command, or ↩ would turn one off instead of setting another.
        let forms = Names.forms(typed), named = Bell.names(typed)
        func ranked(_ score: (Entry) -> Double?) -> [(Entry,Double)] {
            (catalog + (named ? [] : running)).compactMap { entry -> (Entry,Double)? in
                guard var value = score(entry) else { return nil }
                if entry.own.contains(where:forms.contains) { value += 200 }
                // Of two that fit alike, an app is wanted more often than a setting.
                if entry.kind == .app { value += 3 }
                if prefs.learns { value += habits.bonus(entry.id,text,now:now) }
                return (entry,value)
            }.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.title.localizedStandardCompare($1.0.title) == .orderedAscending }
        }
        var near = ranked { Rank.score(query,$0.fields) }
        // With nothing by that name, what it may have been meant to be. An address or a sum was meant as it is.
        if near.isEmpty, Address.url(typed) == nil, !worked(typed) { near = Array(ranked { Rank.near(query,$0.fields) }.prefix(3)) }
        // The name of a place that is searched, and what to look for there.
        var list = prefs.spots.compactMap { $0.entry(typed) } + Scripts.asked(typed,catalog) + [Control.volume(typed)].compactMap { $0 }
        if let day = Dates.entry(typed,now:now) { list.append(day) }
        else if let hour = Zones.entry(typed,now:now) { list.append(hour) }
        else if let bell = Bell.read(typed,now:now).flatMap({ Bell.entry($0,now:now) }) { list.append(bell) }
        else if let amount = Units.entry(typed) { list.append(amount) }
        else if let value = Calc.value(typed) {
            let korean = Calc.korean(value)
            list.append(Entry(id:"sum",kind:.sum,title:Calc.show(value),detail:t(korean ?? "계산 결과","Result"),icon:.symbol("equal"),action:.copy(Calc.show(value,grouped:false))))
        }
        list += Shade.entries(typed)
        let link = Address.entry(typed)
        // Safari.app is an address in form, but it names an app here.
        if let link, near.isEmpty { list.append(link) }
        // Only the first apps are sure to have a row, so the windows of the others stay in.
        let pages = ((prefs.tabs ? tabs : []) + rooms(near.prefix(max(1,most-6)).map(\.0.id))).compactMap { page in names ? Rank.score(query,page.fields).map { (page,$0) } : nil }.enumerated()
            .sorted { ($1.element.1,$0.offset) < ($0.element.1,$1.offset) }.map(\.element.0)
        // One place to look further and one to ask, or all of them when nothing here fits.
        let engines = [prefs.engine] + (near.isEmpty && list.isEmpty && filed.isEmpty && pages.isEmpty && link == nil ? Engine.allCases.filter { $0 != prefs.engine } : [])
        let helpers = !prefs.asks ? [] : [prefs.assistant] + (engines.count > 1 ? Assistant.allCases.filter { $0 != prefs.assistant } : [])
        let after = engines.map { $0.entry(typed) } + helpers.map { $0.entry(typed) }
        // While files are looked for, rows are kept free for them. The apps above stay where they are when the files come in.
        list += near.prefix(max(1,most-after.count-(seeks ? 2 : 0)-min(2,pages.count))).map(\.0)
        if named { list += running.prefix(max(1,most-after.count-list.count)) }
        if let link, !near.isEmpty { list.append(link) }
        list += pages.prefix(max(2,most-after.count-list.count-min(2,filed.count)))
        list += filed
        return Array((list.prefix(max(0,most-after.count)) + after).prefix(most))
    }

    // MARK: - Choosing

    var chosen: Entry? { shown.indices.contains(selected) ? shown[selected] : nil }
    func acts(_ entry: Entry) -> [Act] {
        var all = plain(entry)
        // Quitting stays the last one.
        if prefs.learns, habits.knows(entry.id) { all.insert(.unlearn,at:all.last == .quit ? all.count-1 : all.count) }
        return all
    }
    private func plain(_ entry: Entry) -> [Act] {
        switch entry.action {
        case .app(let url): return entry.acts(running:running(url),folds:folds(entry))
        // While private windows are the usual ones, the same key opens an ordinary one, whatever the browser.
        case .open: return entry.acts(hides:outside.hides(prefs) || prefs.secret)
        case .ask(let who,_): return entry.acts(hides:outside.hides(prefs) || prefs.secret,both:outside.helpers[who] != nil)
        default: return entry.acts()
        }
    }
    /// What an act is called on this row, as it would turn out now.
    func name(_ act: Act, _ entry: Entry) -> String {
        if act == .fold { return unfolded(entry) ? t("창 접기","Hide Windows") : t("창 펼치기","Show Windows") }
        if act == .nick, entry.kind == .link { return t("바로가기에 추가","Add to Shortcuts") }
        if act == .nick, entry.kind == .spot { return t("바로가기 고치기","Edit Shortcut") }
        if act == .nick, entry.kind == .snip { return t("스니펫 고치기","Edit Snippet") }
        if act == .hot, let hot = prefs.hots.first(where:{ $0.id == entry.id }), !hot.key.isOff { return t("전역 단축키 바꾸기 · ","Change Global Hotkey · ") + hot.key.label }
        guard let errand = outside.errand(entry,act,prefs) else { return act == .open ? entry.verb : act.name }
        let asked = entry.kind == .ask, verb = asked ? t("묻기","Ask") : entry.verb
        if asked, errand.flag == nil, outside.helpers.values.contains(errand.app) { return t("앱에서 " + verb,verb + " in the App") }
        if prefs.secret != (act == .secret) { return t("시크릿 창에서 " + verb,verb + " in a Private Window") }
        if act == .secret { return t("일반 창에서 " + verb,verb + " in a Normal Window") }
        return asked ? t("웹에서 " + verb,verb + " on the Web") : verb
    }
    /// One step goes around the ends. A held key and a step of several rows stop there.
    func step(_ delta: Int, held: Bool = false) {
        let count = menu?.count ?? shown.count, from = menu == nil ? selected : picked
        guard count > 0 else { return }
        let to = held || abs(delta) > 1 ? max(0,min(count-1,from+delta)) : (from+delta+count)%count
        guard to != from else { return }
        if menu == nil { selected = to } else { picked = to }
        say(spoken,0)
    }
    func run(_ index: Int? = nil, as how: Act = .open) {
        let index = index ?? selected
        guard shown.indices.contains(index) else { return }
        let entry = shown[index]
        // A setting has no place in Finder, and a sum nothing to look at.
        guard acts(entry).contains(how) else { return }
        if how == .fold { fold(entry); return }
        if how == .unlearn { unlearn(entry); return }
        // Sums, files and what is looked up on the web are not kept, nor a place that is opened in a private window.
        if prefs.learns, how == .open, entry.lasting, entry.kind != .spot || !prefs.secret {
            habits.note(entry.id,text)
            habits.save(store)
        }
        menu = nil
        // The rest is typed after it.
        if case .type(let start) = entry.action, how == .open { search(start); return }
        // Among all that is open, one is often closed after another.
        if text.isEmpty, how == .quit || how == .shut { act(entry,how); return }
        close()
        // It led somewhere, so the next search begins anew.
        left = nil
        act(entry,how)
    }
    /// What the key of one entry opens. Nil when it is no longer there.
    func entry(_ id: String) -> Entry? { catalog.first { $0.id == id } }
    /// Opens the settings where an entry gets a key that works in every app.
    func addHot(_ entry: Entry) {
        guard entry.lasting else { return }
        if !prefs.hots.contains(where:{ $0.id == entry.id }) { prefs.hots.append(Hot(id:entry.id,title:entry.title)) }
        keying = entry.id
    }
    /// The acts of the chosen row in place of the list, and back.
    func toggleMenu() {
        guard menu == nil, let entry = chosen else { menu = nil; return }
        picked = 0
        menu = acts(entry)
        say(spoken,0)
    }
    /// The acts of the row that was clicked, which is the chosen one from then on.
    func showMenu(_ index: Int) {
        guard menu == nil, shown.indices.contains(index) else { return }
        selected = index
        toggleMenu()
    }
    /// The row's own text, or the file itself, for ⌘C.
    private func copies(_ entry: Entry) -> Bool { acts(entry).contains(.copy) || entry.kind == .sum }
    /// True when the key was used.
    private func perform(_ how: Act, marked: Bool) -> Bool {
        switch how {
        case .menu: toggleMenu()
        case .settings: menu = nil; close(); openSettings()
        case .copy:
            // With letters marked in the field, ⌘C copies those, as it does when the row has nothing to copy.
            guard !marked, let entry = chosen, copies(entry) else { return false }
            run(as:entry.kind == .sum ? .open : .copy)
        default: run(as:how)
        }
        return true
    }
    // MARK: - Names of one's own

    /// Opens the settings where the row gets a name: a line for it, or the place it stands for already.
    func nickname(_ entry: Entry) {
        switch (entry.kind,entry.action) {
        case (.spot,_): naming = String(entry.id.dropFirst("spot:".count))
        case (.snip,_): naming = String(entry.id.dropFirst("snip:".count))
        case (.link,.open(let url)): addSpot(Spot(address:url.absoluteString))
        default: addNick(entry)
        }
        pane = .own
        openSettings()
    }
    func addNick(_ entry: Entry) {
        guard entry.nameable else { return }
        if !prefs.nicks.contains(where:{ $0.id == entry.id }) { prefs.nicks.append(Nick(id:entry.id,title:entry.title)) }
        naming = entry.id
    }
    func addSpot(_ spot: Spot) {
        var spot = spot
        // A sample may be added twice, and each needs a place of its own.
        spot.id = UUID().uuidString
        prefs.spots.append(spot)
        naming = spot.id
    }
    func addSnip(_ text: String = "") {
        let snip = Snip(text:text)
        prefs.snips.append(snip)
        naming = snip.id
    }
    /// Only this one. What was typed for it finds something else first again.
    private func unlearn(_ entry: Entry) {
        habits.forget(entry.id)
        habits.save(store)
        menu = nil
        relist(near:true)
    }
    func forgetHabits() {
        habits = Habits()
        habits.save(store)
        refresh()
    }

    /// True when the key was used. While a syllable is open, plain keys belong to the input method first.
    /// Marked says that letters are selected in the field, and ended that the insertion point is behind the last one.
    func key(_ code: Int, _ flags: NSEvent.ModifierFlags, composing: Bool = false, repeated: Bool = false, marked: Bool = false, ended: Bool = true) -> Bool {
        let held = flags.intersection([.command,.option,.control,.shift])
        if held == .command, menu == nil {
            let numbers = [kVK_ANSI_1,kVK_ANSI_2,kVK_ANSI_3,kVK_ANSI_4,kVK_ANSI_5,kVK_ANSI_6,kVK_ANSI_7,kVK_ANSI_8,kVK_ANSI_9]
            if let index = numbers.firstIndex(of:code) { if !repeated { run(index) }; return true }
        }
        // A key with ⌘ is never part of a syllable.
        if held.contains(.command) || !composing, let how = Act.editable.first(where:{ prefs.key($0).matches(code,held) }) {
            // A held key must not do the same thing over and over.
            return repeated ? how != .copy : perform(how,marked:marked)
        }
        guard !composing else { return false }
        if held == .control {
            switch code {
            case kVK_ANSI_N: step(1,held:repeated); return true
            case kVK_ANSI_P: step(-1,held:repeated); return true
            default: return false
            }
        }
        switch (code,held) {
        case (kVK_DownArrow,[]), (kVK_Tab,[]): step(1,held:repeated)
        case (kVK_UpArrow,[]), (kVK_Tab,.shift): step(-1,held:repeated)
        // As in the clipboard history.
        case (kVK_PageDown,[]): step(most)
        case (kVK_PageUp,[]): step(-most)
        case (kVK_UpArrow,.command), (kVK_Home,[]): step(-max(2,shown.count))
        case (kVK_DownArrow,.command), (kVK_End,[]): step(max(2,shown.count))
        // At the end of the text → has nowhere to go, so it opens the row.
        case (kVK_RightArrow,[]):
            guard menu == nil, ended, let entry = chosen, folds(entry), !unfolded(entry) else { return false }
            fold(entry)
        // ← moves in the text, unless the list was the last thing used.
        case (kVK_LeftArrow,[]):
            guard menu == nil, let entry = head, unfolded(entry), text.isEmpty || chosen?.under != nil || turned[entry.id] == true else { return false }
            fold(entry)
        case (kVK_Return,[]), (kVK_ANSI_KeypadEnter,[]):
            guard !repeated else { break }
            if let menu { if menu.indices.contains(picked) { run(as:menu[picked]) } } else { run() }
        case (kVK_Escape,[]): if menu != nil { if sift.isEmpty { menu = nil } else { type("") } } else if text.isEmpty { close() } else { search("") }
        default: return false
        }
        return true
    }
}

/// The pages of the settings.
enum Pane: String, CaseIterable {
    case general, look, own, web, keys, input, clips, update
    var name: String {
        switch self {
        case .general: return t("일반","General")
        case .look: return t("모양","Look")
        case .own: return t("바로가기","Shortcuts")
        case .web: return t("웹과 AI","Web & AI")
        case .keys: return t("단축키","Hotkeys")
        case .input: return t("입력","Input")
        case .clips: return t("클립보드","Clipboard")
        case .update: return t("업데이트","Updates")
        }
    }
    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .look: return "paintpalette"
        case .own: return "bookmark"
        case .web: return "globe"
        case .keys: return "command"
        case .input: return "computermouse"
        case .clips: return "doc.on.clipboard"
        case .update: return "arrow.triangle.2.circlepath"
        }
    }
}

extension Win {
    /// The row that goes there: under its app, or found by its own name.
    func entry(under app: Entry? = nil, _ number: Int = 0) -> Entry {
        let detail = app != nil ? note : self.app + " · " + (note.isEmpty ? t("창","Window") : note)
        return Entry(id:"window:\(id)",kind:.window,title:title.isEmpty ? app == nil ? self.app : t("창 \(number)","Window \(number)") : title,detail:detail,
                     icon:app == nil ? .file(path) : .symbol("macwindow"),action:.window(self),fields:[Field(title)],under:app?.id)
    }
}
