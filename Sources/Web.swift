import AppKit

/// A browser that is installed here.
struct Browser: Equatable {
    let id: String
    let name: String
}

enum Browsers {
    /// The word each browser takes for a private window, by bundle identifier. Safari has none, and of the others none is known.
    static let flags: [String:String] = [
        "com.google.Chrome":"--incognito","com.google.Chrome.beta":"--incognito","com.google.Chrome.dev":"--incognito","com.google.Chrome.canary":"--incognito",
        "org.chromium.Chromium":"--incognito","com.brave.Browser":"--incognito","com.vivaldi.Vivaldi":"--incognito","com.naver.Whale":"--incognito",
        "com.microsoft.edgemac":"--inprivate","com.operasoftware.Opera":"--private","org.mozilla.firefox":"--private-window",
    ]
    /// Other apps answer to https as well, a terminal for one. Only these are offered.
    static let known = Array(flags.keys) + ["com.apple.Safari","company.thebrowser.Browser","company.thebrowser.dia","com.kagi.kagimac","app.zen-browser.zen",
                                            "com.duckduckgo.macos.browser","com.openai.atlas"]
    private static let page = URL(string:"https://example.com")!
    /// The browsers of this Mac, by name. Copies that test tools keep in a cache are left out.
    static func installed() -> [Browser] {
        var seen = Set<String>()
        return NSWorkspace.shared.urlsForApplications(toOpen:page).compactMap { url -> Browser? in
            guard let id = Bundle(url:url)?.bundleIdentifier, known.contains(id), !url.path.contains("/Library/Caches/"), seen.insert(id).inserted else { return nil }
            var name = FileManager.default.displayName(atPath:url.path)
            if name.hasSuffix(".app") { name.removeLast(4) }
            return Browser(id:id,name:name)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    /// The one macOS opens addresses with.
    static var usual: String { NSWorkspace.shared.urlForApplication(toOpen:page).flatMap { Bundle(url:$0)?.bundleIdentifier } ?? "" }
}

/// Someone to put a question to. Nothing is sent before one is chosen.
enum Assistant: String, Codable, CaseIterable {
    case chatgpt, claude, gemini
    var name: String {
        switch self {
        case .chatgpt: return "ChatGPT"
        case .claude: return "Claude"
        case .gemini: return "Gemini"
        }
    }
    /// The apps that stand for it, the newest first.
    var apps: [String] {
        switch self {
        case .chatgpt: return ["com.openai.codex","com.openai.chat"]
        case .claude: return ["com.anthropic.claudefordesktop"]
        case .gemini: return []
        }
    }
    /// Gemini takes no question in its address, so the question goes by the clipboard.
    var carries: Bool { self != .gemini }
    private static func address(_ base: String, _ key: String, _ text: String) -> URL? {
        guard var parts = URLComponents(string:base) else { return nil }
        parts.queryItems = [URLQueryItem(name:key,value:text)]
        // A plus would arrive as a space.
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of:"+",with:"%2B")
        return parts.url
    }
    /// The page that opens with the question.
    func page(_ text: String) -> URL {
        switch self {
        case .chatgpt: return Self.address("https://chatgpt.com/","q",text)!
        case .claude: return Self.address("https://claude.ai/new","q",text)!
        case .gemini: return URL(string:"https://gemini.google.com/app")!
        }
    }
    /// The link that puts the question into a new chat of the app. Nil for an app that takes none.
    static func link(_ app: String, _ text: String) -> URL? {
        switch app {
        case "com.openai.codex": return address("codex://new","prompt",text)
        case "com.anthropic.claudefordesktop": return address("claude://claude.ai/new","q",String(text.prefix(14000)))
        default: return nil
        }
    }
    func entry(_ text: String) -> Entry {
        Entry(id:"ask:"+rawValue,kind:.ask,title:t("‘\(text)’ 물어보기","Ask “\(text)”"),detail:name,icon:.symbol("sparkles"),action:.ask(self,text))
    }
}

/// Whether a question goes to the app first, or to the web.
enum Via: String, Codable, CaseIterable {
    case app, web
    var name: String { self == .app ? t("앱이 있으면 앱으로","The app, if there is one") : t("항상 웹으로","Always the web") }
}

/// What is installed here to open addresses and questions with.
struct Outside: Equatable {
    var browsers = [Browser]()
    /// The browser macOS itself would use.
    var usual = ""
    /// The app each assistant has here.
    var helpers = [Assistant:String]()

    static func read() -> Outside {
        var helpers = [Assistant:String]()
        for who in Assistant.allCases { helpers[who] = who.apps.first { NSWorkspace.shared.urlForApplication(withBundleIdentifier:$0) != nil } }
        return Outside(browsers:Browsers.installed(),usual:Browsers.usual,helpers:helpers)
    }
    /// The browser an address goes to: the chosen one while it is installed, or the one macOS uses.
    func browser(_ prefs: Preferences) -> String { browsers.contains { $0.id == prefs.browser } ? prefs.browser : usual }
    func name(_ id: String) -> String { browsers.first { $0.id == id }?.name ?? t("기본 브라우저","Default Browser") }
    /// Whether that browser can be told to open a private window.
    func hides(_ prefs: Preferences) -> Bool { Browsers.flags[browser(prefs)] != nil }

    /// What ↩ and the other keys do with an address or a question. Nil when the row is neither, or has no such act.
    func errand(_ entry: Entry, _ how: Act, _ prefs: Preferences) -> Errand? {
        guard [.open,.secret,.other].contains(how) else { return nil }
        // The key for a private window opens the other kind when private is the usual one.
        let secret = prefs.secret != (how == .secret)
        switch entry.action {
        case .open(let url): return how == .other ? nil : page(url,secret,prefs)
        case .ask(let who,let text):
            let app = helpers[who], first = prefs.via == .app && app != nil
            if how == .other, app == nil { return nil }
            if how != .secret, first != (how == .other), let app {
                let link = Assistant.link(app,text)
                return Errand(url:link,app:app,copies:link == nil ? text : nil)
            }
            var errand = page(who.page(text),secret,prefs)
            if errand.problem == nil, !who.carries { errand.copies = text }
            return errand
        default: return nil
        }
    }
    private func page(_ url: URL, _ secret: Bool, _ prefs: Preferences) -> Errand {
        let id = browser(prefs)
        guard secret else { return Errand(url:url,app:id == prefs.browser ? id : "") }
        // Never in an ordinary window instead: that would leave what was to stay out of the history in it.
        guard let flag = Browsers.flags[id] else { return Errand(problem:t("\(name(id))에서는 시크릿 창을 바로 열 수 없습니다. 설정 › \(Pane.web.name)에서 다른 브라우저를 고르세요.","\(name(id)) cannot open a private window directly. Choose another browser in Settings › \(Pane.web.name).")) }
        return Errand(url:url,app:id,flag:flag)
    }
}

/// One thing to open outside, worked out before anything is opened.
struct Errand: Equatable {
    /// What is opened. Without one the app is opened alone.
    var url: URL?
    /// The app that opens it, by bundle identifier. Empty leaves the choice to macOS.
    var app = ""
    /// The browser's word for a private window.
    var flag: String?
    /// A question that has to go by the clipboard.
    var copies: String?
    /// Why nothing is opened.
    var problem: String?
}
