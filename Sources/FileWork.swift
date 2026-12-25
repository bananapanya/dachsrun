import AppKit
import UniformTypeIdentifiers

extension NSAlert {
    /// The button that does it, and one that does not. Esc presses that one in every language.
    func offer(_ act: String) {
        addButton(withTitle:act)
        addButton(withTitle:t("취소","Cancel")).keyEquivalent = "\u{1b}"
    }
}

/// Changes to a file that was found. Nothing is ever written over another file.
enum FileWork {
    enum Refusal: LocalizedError {
        case name, taken(String), same
        var errorDescription: String? {
            switch self {
            case .name: return t("쓸 수 없는 이름입니다","That name cannot be used")
            case .taken(let name): return t("‘\(name)’ 항목이 이미 있습니다","“\(name)” already exists")
            case .same: return t("이미 그 폴더에 있습니다","It is already in that folder")
            }
        }
    }
    private static let files = FileManager.default
    static func rename(_ url: URL, to name: String) throws -> URL {
        let name = name.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !name.isEmpty, name != ".", name != "..", !name.contains("/"), !name.contains(":"), name.utf8.count <= 255 else { throw Refusal.name }
        let target = url.deletingLastPathComponent().appendingPathComponent(name)
        if target.path == url.path { return url }
        // Only the case of a letter may differ, and then the file that is there is this one.
        guard !files.fileExists(atPath:target.path) || same(url,target) else { throw Refusal.taken(name) }
        try files.moveItem(at:url,to:target)
        return target
    }
    static func move(_ url: URL, to folder: URL) throws -> URL {
        guard folder.standardizedFileURL.path != url.deletingLastPathComponent().standardizedFileURL.path else { throw Refusal.same }
        let target = folder.appendingPathComponent(url.lastPathComponent)
        guard !files.fileExists(atPath:target.path) else { throw Refusal.taken(url.lastPathComponent) }
        try files.moveItem(at:url,to:target)
        return target
    }
    private static func same(_ a: URL, _ b: URL) -> Bool {
        func number(_ url: URL) -> NSObject? { (try? URL(fileURLWithPath:url.path).resourceValues(forKeys:[.fileResourceIdentifierKey]))?.fileResourceIdentifier as? NSObject }
        guard let one = number(a), let two = number(b) else { return false }
        return one.isEqual(two)
    }

    // MARK: - Asking

    /// The new name, with the part before the extension marked, or nil when it was called off.
    static func askName(_ url: URL) -> String? {
        let alert = NSAlert(), field = NSTextField(string:url.lastPathComponent)
        alert.messageText = t("이름 바꾸기","Rename")
        alert.informativeText = url.deletingLastPathComponent().path
        alert.offer(t("바꾸기","Rename"))
        field.frame = CGRect(x:0,y:0,width:320,height:24)
        field.setAccessibilityLabel(t("새 이름","New name"))
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        DispatchQueue.main.async { field.currentEditor()?.selectedRange = NSRange(location:0,length:(url.deletingPathExtension().lastPathComponent as NSString).length) }
        NSApp.activate()
        return alert.runModal() == .alertFirstButtonReturn ? field.stringValue : nil
    }
    static func askFolder(_ url: URL) -> URL? {
        let panel = NSOpenPanel()
        (panel.canChooseFiles,panel.canChooseDirectories,panel.canCreateDirectories) = (false,true,true)
        panel.directoryURL = url.deletingLastPathComponent()
        panel.message = t("‘\(url.lastPathComponent)’ 항목을 옮길 폴더를 고르세요","Choose a folder for “\(url.lastPathComponent)”")
        panel.prompt = t("옮기기","Move")
        NSApp.activate()
        return panel.runModal() == .OK ? panel.url : nil
    }
    /// The apps that open such a file, the usual one first, and any other through the open panel.
    static func askApp(_ url: URL) -> URL? {
        let usual = NSWorkspace.shared.urlForApplication(toOpen:url)
        let others = NSWorkspace.shared.urlsForApplications(toOpen:url).filter { $0 != usual }.sorted { files.displayName(atPath:$0.path) < files.displayName(atPath:$1.path) }
        let apps = (usual.map { [$0] } ?? []) + others
        let alert = NSAlert(), list = NSPopUpButton(frame:CGRect(x:0,y:0,width:320,height:26))
        alert.messageText = t("‘\(url.lastPathComponent)’ 열 앱","Open “\(url.lastPathComponent)” with")
        for app in apps {
            let icon = NSWorkspace.shared.icon(forFile:app.path)
            icon.size = CGSize(width:16,height:16)
            let item = NSMenuItem(title:files.displayName(atPath:app.path),action:nil,keyEquivalent:"")
            item.image = icon
            list.menu?.addItem(item)
        }
        list.menu?.addItem(.separator())
        list.menu?.addItem(NSMenuItem(title:t("다른 앱…","Other…"),action:nil,keyEquivalent:""))
        alert.accessoryView = list
        alert.offer(t("열기","Open"))
        NSApp.activate()
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        if apps.indices.contains(list.indexOfSelectedItem) { return apps[list.indexOfSelectedItem] }
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath:"/Applications",isDirectory:true)
        panel.allowedContentTypes = [.application]
        return panel.runModal() == .OK ? panel.url : nil
    }
}
