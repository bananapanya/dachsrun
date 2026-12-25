import AppKit

/// Runs a tool and waits for it. Not on the main thread.
enum Tool {
    struct Outcome { let status: Int32, out: String, problem: String }
    private static let most = 1 << 20
    /// Nil when it could not be started or did not end in time.
    static func run(_ path: String, _ arguments: [String], within limit: Double? = nil, folder: URL? = nil) -> Outcome? {
        let process = Process(), out = Pipe(), problem = Pipe()
        process.executableURL = URL(fileURLWithPath:path)
        process.arguments = arguments
        process.currentDirectoryURL = folder
        // An app is started with fewer folders to look in than a shell.
        var around = ProcessInfo.processInfo.environment
        around["PATH"] = ["/opt/homebrew/bin","/usr/local/bin",around["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"].joined(separator:":")
        around["LANG"] = around["LANG"] ?? t("ko_KR.UTF-8","en_US.UTF-8")
        process.environment = around
        (process.standardInput,process.standardOutput,process.standardError) = (FileHandle.nullDevice,out,problem)
        guard (try? process.run()) != nil else { return nil }
        var late = false
        let stop = DispatchWorkItem { late = true; process.terminate() }
        if let limit { DispatchQueue.global().asyncAfter(deadline:.now()+limit,execute:stop) }
        // Both are read as they come. A pipe that is full would hold the tool up.
        var texts = [Data(),Data()], open = [true,true]
        let lock = NSLock(), ends = DispatchGroup()
        for (index,pipe) in [out,problem].enumerated() {
            ends.enter()
            // The pipe is held on to until its end, and what comes after the answer is thrown away.
            pipe.fileHandleForReading.readabilityHandler = { file in
                let part = file.availableData
                lock.lock(); defer { lock.unlock() }
                if !part.isEmpty { if texts[index].count < most { texts[index].append(part) }; return }
                pipe.fileHandleForReading.readabilityHandler = nil
                if open[index] { open[index] = false; ends.leave() }
            }
        }
        process.waitUntilExit()
        stop.cancel()
        // Something it left running keeps the pipes open for as long as it likes, and is not waited for.
        _ = ends.wait(timeout:.now()+0.5)
        lock.lock(); defer { lock.unlock() }
        return late ? nil : Outcome(status:process.terminationStatus,out:String(decoding:texts[0],as:UTF8.self),problem:String(decoding:texts[1],as:UTF8.self))
    }
}

/// Scripts of the user's own, from one folder. Each is a command by the name of its file, or by the one written in it.
enum Scripts {
    static var folder: URL { FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("DachsRun/Scripts",isDirectory:true) }
    static let command = Entry(id:"command:scripts",kind:.command,title:t("스크립트 폴더 열기","Open Scripts Folder"),detail:"DachsRun",icon:.symbol("folder.badge.gearshape"),action:.scripts,
                               fields:(Tongue.both("스크립트 폴더 열기","Open Scripts Folder") + ["내 스크립트","Scripts Folder"]).map(Field.init))
    /// The names written at the top of a script. The ones Raycast reads count too, so that its scripts can be used as they are.
    static func header(_ text: String) -> (title: String?, detail: String?) {
        func value(_ keys: [String]) -> String? {
            for line in text.split(whereSeparator:\.isNewline).prefix(40) {
                let bare = line.drop { "#/-* ;".contains($0) }
                for key in keys where bare.hasPrefix(key + " ") || bare.hasPrefix(key + ":") {
                    let value = bare.dropFirst(key.count).trimmingCharacters(in:CharacterSet(charactersIn:": ").union(.whitespaces))
                    if !value.isEmpty { return value }
                }
            }
            return nil
        }
        return (value(["@이름","@name","@raycast.title"]),value(["@설명","@description","@raycast.packageName"]))
    }
    /// How a script is started: by what its first line names, so that it need not be marked as a program. Nil when nothing tells.
    static func start(_ url: URL, _ head: String) -> (String,[String])? {
        if ["scpt","applescript"].contains(url.pathExtension.lowercased()) { return ("/usr/bin/osascript",[url.path]) }
        if head.hasPrefix("#!"), let line = head.split(whereSeparator:\.isNewline).first {
            let words = line.dropFirst(2).split(separator:" ",omittingEmptySubsequences:true).map(String.init)
            if let first = words.first, first.hasPrefix("/") { return (first,words.dropFirst() + [url.path]) }
        }
        return FileManager.default.isExecutableFile(atPath:url.path) ? (url.path,[]) : nil
    }
    private static func head(_ url: URL) -> String {
        guard let file = try? FileHandle(forReadingFrom:url) else { return "" }
        defer { try? file.close() }
        return String(decoding:(try? file.read(upToCount:4096)) ?? Data(),as:UTF8.self)
    }
    static func entries(_ folder: URL = folder) -> [Entry] {
        let found = (try? FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:[.isRegularFileKey],options:.skipsHiddenFiles)) ?? []
        return found.sorted { $0.lastPathComponent < $1.lastPathComponent }.compactMap { url in
            guard (try? url.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile) == true else { return nil }
            let head = head(url), names = header(head), file = url.deletingPathExtension().lastPathComponent
            guard start(url,head) != nil else { return nil }
            let title = names.title ?? file
            return Entry(id:"script:"+url.lastPathComponent,kind:.script,title:title,detail:names.detail ?? t("스크립트","Script"),icon:.symbol("terminal"),action:.script(url,""),
                         fields:(title == file ? [title] : [title,file]).map(Field.init),own:[Search.normalize(title)])
        }
    }
    /// 배포 staging: a script by its whole name, with what follows for it to work on.
    static func asked(_ typed: String, _ catalog: [Entry]) -> [Entry] {
        let words = typed.split(whereSeparator:\.isWhitespace)
        guard words.count > 1 else { return [] }
        return catalog.compactMap { entry in
            guard case .script(let url,_) = entry.action, !entry.own.isEmpty else { return nil }
            for count in stride(from:words.count-1,to:0,by:-1) where Names.forms(words[..<count].joined(separator:" ")).contains(where:entry.own.contains) {
                let rest = words[count...].joined(separator:" ")
                return Entry(id:entry.id,kind:.script,title:entry.title + " " + rest,detail:entry.detail,icon:entry.icon,action:.script(url,rest))
            }
            return nil
        }
    }
    /// The last line the script wrote, for the note that shows when it is done.
    static func last(_ text: String) -> String? {
        text.split(whereSeparator:\.isNewline).map { $0.trimmingCharacters(in:.whitespaces) }.last { !$0.isEmpty }.map { $0.count > 200 ? $0.prefix(200) + "…" : $0 }
    }
    /// Answers on the main thread with what there is to say.
    static func run(_ url: URL, _ rest: String, _ name: String, _ done: @escaping (String) -> Void) {
        DispatchQueue.global(qos:.userInitiated).async {
            var text = t("‘\(name)’ 실행하지 못했습니다. 첫 줄에 #!/bin/bash처럼 실행할 프로그램을 적으세요","“\(name)” could not be run. Name the program on its first line, as in #!/bin/bash")
            if let (path,arguments) = start(url,head(url)), let made = Tool.run(path,arguments + rest.split(whereSeparator:\.isWhitespace).map(String.init),folder:url.deletingLastPathComponent()) {
                if made.status == 0 { text = last(made.out) ?? t("‘\(name)’ 실행했습니다","“\(name)” is done") }
                else { text = t("‘\(name)’ 실패(\(made.status))","“\(name)” failed (\(made.status))") + (last(made.problem).map { " · " + $0 } ?? ""); Log.note("script exit \(made.status)") }
            } else { Log.note("script not started") }
            DispatchQueue.main.async { done(text) }
        }
    }
}

/// What the user made in the Shortcuts app, as its own tool tells it.
enum Shortcuts {
    private static let tool = "/usr/bin/shortcuts"
    static func parse(_ text: String) -> [(name: String, id: String)] {
        text.split(whereSeparator:\.isNewline).compactMap { line in
            // The identifier is the last thing in the line: 물 마시기 (F0E1…)
            guard line.hasSuffix(")"), let open = line.lastIndex(of:"("), let id = UUID(uuidString:String(line[line.index(after:open)...].dropLast())) else { return nil }
            let name = line[..<open].trimmingCharacters(in:.whitespaces)
            return name.isEmpty ? nil : (name,id.uuidString)
        }
    }
    static func entries() -> [Entry] {
        guard let made = Tool.run(tool,["list","--show-identifiers"],within:3), made.status == 0 else { return [] }
        return parse(made.out).map { name,id in
            Entry(id:"shortcut:"+id,kind:.script,title:name,detail:t("단축어","Shortcut"),icon:.symbol("square.2.layers.3d"),action:.shortcut(id),fields:[Field(name)])
        }
    }
    static func run(_ id: String, _ name: String, _ done: @escaping (String) -> Void) {
        DispatchQueue.global(qos:.userInitiated).async {
            let made = Tool.run(tool,["run",id])
            if made?.status != 0 { Log.note("shortcut exit \(made?.status ?? -1)") }
            let text = made?.status == 0 ? t("‘\(name)’ 단축어를 실행했습니다","Ran the shortcut “\(name)”") : t("‘\(name)’ 단축어 실패","The shortcut “\(name)” failed") + (made.flatMap { Scripts.last($0.problem) }.map { " · " + $0 } ?? "")
            DispatchQueue.main.async { done(text) }
        }
    }
}
