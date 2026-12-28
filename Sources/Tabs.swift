import AppKit
import ApplicationServices

/// A tab of a browser window. Its name is read while the search is open and forgotten after.
struct Tab: Equatable {
    var title: String
    var browser: String
    var path: String
    var pid: pid_t = 0
    var window: AXUIElement?
    var node: AXUIElement?
    /// The tab its window shows now.
    var current = false

    func entry(_ index: Int) -> Entry {
        Entry(id:"tab:\(index)",kind:.tab,title:title,detail:browser + (current ? t(" · 보는 중"," · on show") : t(" · 탭"," · tab")),icon:.file(path),action:.tab(self),fields:[Field(title)])
    }
    /// Shows the tab and brings its window forward. False when the tab is gone.
    func show() -> Bool {
        guard let window, let node else { return false }
        if !current {
            AXUIElementSetMessagingTimeout(node,0.55)
            // The window is on its way when a busy browser takes too long to answer.
            guard [.success,.cannotComplete].contains(AXUIElementPerformAction(node,kAXPressAction as CFString)) else { return false }
        }
        AXUIElementSetMessagingTimeout(window,0.55)
        AXUIElementSetAttributeValue(window,kAXMinimizedAttribute as CFString,kCFBooleanFalse)
        AXUIElementSetAttributeValue(window,kAXMainAttribute as CFString,kCFBooleanTrue)
        AXUIElementPerformAction(window,kAXRaiseAction as CFString)
        return NSRunningApplication(processIdentifier:pid)?.activate() ?? false
    }
}

/// Finds the tab strip in a window, the way DachsDeck does. Browsers nest it differently, but all mark each tab the same way.
enum TabStrip {
    struct Element<Node> {
        var isTab = false
        var title = ""
        var current = false
        var children = [Node]()
    }
    /// Goes level by level until tabs turn up, then stays inside their strip, where groups may hold more of them.
    /// `read` gives nothing for an element that did not answer. The result is then incomplete.
    static func tabs<Node>(in window: Node, limit: Int = 1500, expired: () -> Bool = { false },
                           read: (Node) -> Element<Node>?) -> (tabs:[(node:Node,title:String,current:Bool)],complete:Bool) {
        // Each entry holds the children of one parent, so a strip is known by the tabs in it.
        var level = [[window]], inside = false, complete = true, seen = 0
        var found = [(node:Node,title:String,current:Bool)]()
        while !level.isEmpty {
            var strips = [[Node]](), others = [[Node]]()
            for family in level {
                var below = [[Node]](), strip = inside
                for node in family {
                    seen += 1
                    guard seen <= limit else { return (found,complete) }
                    guard !expired() else { return (found,false) }
                    guard let element = read(node) else { complete = false; continue }
                    guard element.isTab else { if !element.children.isEmpty { below.append(element.children) }; continue }
                    strip = true
                    let title = name(element.title)
                    if !title.isEmpty { found.append((node,title,element.current)) }
                }
                if strip { strips += below } else { others += below }
            }
            inside = inside || !found.isEmpty || !strips.isEmpty
            level = inside ? strips : others
        }
        return (found,complete)
    }
    /// Chromium adds notes to a tab's name. Those on memory and unnamed groups would make a word such as 사용 match nearly every tab.
    static func name(_ title: String) -> String {
        let size = #"[\d.,]+\s?[KMGT]?B"#
        let notes = "(메모리 사용량( 많음)?|(High m|M)emory usage) - \(size)|\(size) (확보됨|freed up)|비활성 탭|Inactive tab|이름이 지정되지 않은 그룹에 속함|Part of unnamed group"
        return title.replacingOccurrences(of:"( - (\(notes)))+$",with:"",options:.regularExpression).trimmingCharacters(in:.whitespacesAndNewlines)
    }
}

/// Reads the tabs of the browsers that are open. This needs the permission that moving windows needs, and none for each browser.
enum Tabs {
    /// Answers on the main thread, with whether every browser answered in time.
    static func read(_ done: @escaping ([Tab],Bool) -> Void) {
        guard Reach.control else { done([],true); return }
        let apps = NSWorkspace.shared.runningApplications.filter { $0.bundleIdentifier.map(Browsers.known.contains) == true }
        DispatchQueue.global(qos:.userInitiated).async {
            // Asking one that was not allowed could bring up a question of macOS.
            let apps = Reach.grant == .all ? apps : apps.filter { Reach.may($0.bundleIdentifier) }, lock = NSLock()
            var found = [Int:[Tab]](), complete = true
            // One browser that does not answer must not hold back the others.
            DispatchQueue.concurrentPerform(iterations:apps.count) { index in
                let result = tabs(apps[index])
                lock.lock(); found[index] = result.0; complete = complete && result.1; lock.unlock()
            }
            let all = apps.indices.flatMap { found[$0] ?? [] }, whole = complete
            DispatchQueue.main.async { done(all,whole) }
        }
    }
    private static func tabs(_ app: NSRunningApplication) -> ([Tab],Bool) {
        let end = ProcessInfo.processInfo.systemUptime + 1, root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root,0.5)
        var raw: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(root,kAXWindowsAttribute as CFString,&raw)
        guard status == .success, let windows = raw as? [AXUIElement] else { return ([],status != .cannotComplete) }
        var all = [Tab](), complete = true
        for window in windows {
            let read = TabStrip.tabs(in:window,expired:{ ProcessInfo.processInfo.systemUptime > end },read:element)
            complete = complete && read.complete
            // Two parents may list the same tab.
            var seen = Set<AXUIElement>()
            all += read.tabs.filter { seen.insert($0.node).inserted }.map {
                Tab(title:$0.title,browser:app.localizedName ?? "",path:app.bundleURL?.path ?? "",pid:app.processIdentifier,window:window,node:$0.node,current:$0.current)
            }
        }
        return (all,complete)
    }
    /// Never holds a tab strip. A web page above all: it may have thousands of elements, and its own tabs look the same.
    private static let leaves: Set<String> = ["AXWebArea",kAXOutlineRole,kAXTableRole,kAXButtonRole,kAXPopUpButtonRole,kAXMenuButtonRole,
                                              kAXCheckBoxRole,kAXStaticTextRole,kAXTextFieldRole,kAXTextAreaRole,kAXImageRole]
    private static func values(_ node: AXUIElement, _ names: [String], _ status: inout AXError) -> [Any]? {
        var raw: CFArray?
        status = AXUIElementCopyMultipleAttributeValues(node,names as CFArray,AXCopyMultipleAttributeOptions(),&raw)
        guard status == .success, let all = raw as? [Any], all.count == names.count else { return nil }
        return all
    }
    /// Nothing when the browser did not answer in time. Any other failure only means that there is no tab here.
    private static func element(_ node: AXUIElement) -> TabStrip.Element<AXUIElement>? {
        AXUIElementSetMessagingTimeout(node,0.2)
        var status = AXError.success
        func none() -> TabStrip.Element<AXUIElement>? { status == .cannotComplete ? nil : .init() }
        guard let kind = values(node,[kAXRoleAttribute,kAXSubroleAttribute],&status), let role = kind[0] as? String else { return none() }
        if kind[1] as? String == "AXTabButton" {
            guard let all = values(node,[kAXTitleAttribute,kAXDescriptionAttribute,kAXValueAttribute,kAXSelectedAttribute],&status) else { return none() }
            let title = all[0] as? String ?? ""
            return .init(isTab:true,title:title.isEmpty ? all[1] as? String ?? "" : title,current:all[2...].contains { ($0 as? NSNumber)?.boolValue == true })
        }
        guard !leaves.contains(role), let children = values(node,[kAXChildrenAttribute],&status)?[0] as? [AXUIElement] else { return none() }
        return .init(children:children)
    }
}

/// An app that is open. Its place is needed for one that lies outside the usual folders.
struct OpenApp: Equatable {
    var bundle: String
    var name = ""
    var url: URL?
    /// The one in use while the search opened.
    var front = false
    /// A row for an app the catalog does not have. Nil for a program without a bundle to open.
    var entry: Entry? {
        guard let url, url.pathExtension == "app" else { return nil }
        let file = url.deletingPathExtension().lastPathComponent
        return .app(name.isEmpty ? file : name,[file] + Catalog.names(bundle,[file]),bundle:bundle,url:url)
    }
}

/// The apps that are open: those with a window in sight first, from front to back.
enum OpenApps {
    static func read() -> [OpenApp] {
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.processIdentifier != getpid() }
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]] ?? []
        let order = list.filter { $0[kCGWindowLayer as String] as? Int == 0 }.compactMap { $0[kCGWindowOwnerPID as String] as? pid_t }
        let places = Dictionary(order.enumerated().map { ($1,$0) },uniquingKeysWith:min)
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        var seen = Set<String>()
        // The app in use is the last one to go to.
        func place(_ app: NSRunningApplication) -> Int { app.processIdentifier == front ? .max : places[app.processIdentifier] ?? .max-1 }
        return apps.enumerated().sorted { (place($0.element),$0.offset) < (place($1.element),$1.offset) }
            // The same app may be open twice, and is one row.
            .compactMap { app in app.element.bundleIdentifier.flatMap { seen.insert($0).inserted ? OpenApp(bundle:$0,name:app.element.localizedName ?? "",url:app.element.bundleURL,front:app.element.processIdentifier == front) : nil } }
    }
}
