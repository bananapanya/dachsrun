import AppKit
import ApplicationServices
import SwiftUI

/// How far macOS lets DachsRun into other apps. From 27.3 on the user can allow only some of them. macOS then still says yes when asked in general,
/// but refuses the windows of all other apps, and drops keys that are sent to no app in particular.
enum Grant: Equatable {
    case none, some, all

    /// What is asked of macOS, kept apart so that the checks can answer in its place.
    struct Questions {
        /// Whether this macOS knows of single apps. It also shows no question of its own any more, and leaves the user to find the list.
        var scoped: Bool
        var trusted: () -> Bool
        /// Whether the app with this identifier can be reached. Nil where macOS cannot tell them apart.
        var allowed: ((String) -> Bool)?
        /// Asks for one app or for all of them.
        var ask: (String?) -> Void
    }
    /// Stands for every app.
    static let every = scope?.every ?? "*"
    /// Only the SDK of macOS 27.3 has these two, so they are looked up by name. An older SDK can then build the app as well.
    private static let scope: (target: String, every: String)? = {
        func text(_ name: String) -> String? { dlsym(UnsafeMutableRawPointer(bitPattern:-2),name).map { $0.load(as:CFString.self) as String } }
        guard let target = text("kAXTrustedCheckOptionTargetBundleIdentifier"), let every = text("kAXTrustedCheckTargetAllApplications") else { return nil }
        return (target,every)
    }()
    private static func trusted(_ bundle: String?, prompt: Bool) -> Bool {
        var options: [String:Any] = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:prompt]
        if let scope { options[scope.target] = bundle ?? scope.every }
        return AXIsProcessTrustedWithOptions(options as CFDictionary)
    }
    static let mac = Questions(scoped:scoped,trusted:AXIsProcessTrusted,allowed:scope == nil ? nil : { trusted($0,prompt:false) },ask:{ bundle in
        // Also puts DachsRun among the recent requests, where the + of that list offers it.
        _ = trusted(bundle,prompt:true)
        if bundle == nil, scoped, let list = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") { NSWorkspace.shared.open(list) }
    })
    private static let scoped = scope != nil || scopes(ProcessInfo.processInfo.operatingSystemVersion)
    static func scopes(_ system: OperatingSystemVersion) -> Bool { (system.majorVersion,system.minorVersion) >= (27,3) }

    /// What the list is called in System Settings.
    static func name(_ system: OperatingSystemVersion, scoped: Bool) -> String {
        scoped ? t("시스템 및 앱 보호 기능 오버라이드","System & App Protection Override") : system.majorVersion >= 27 ? t("기기 제어 및 데이터 접근","Device Control and Data Access") : t("손쉬운 사용","Accessibility")
    }
    /// What to press there to have every app allowed. Nil where macOS asks by itself, and when nothing is missing.
    var steps: String? {
        guard Reach.questions.scoped, self != .all else { return nil }
        if self == .some {
            return t("고른 앱에서만 됩니다. 휠 방향, 재생 조작, 다른 데스크탑으로 보내기도 쓰려면 설정의 목록에서 DachsRun을 골라 모든 앱으로 넓히세요. 바꿀 수 없으면 목록에서 지우고 ＋로 다시 추가하면서 ‘시스템 보호 기능 오버라이드’를 누르세요.",
                     "It works only in the apps you chose. For the wheel, playback and other desktops as well, pick DachsRun in the list and widen it to all apps. If that cannot be changed, remove it, add it again with + and press “Override System Protections”.")
        }
        return t("설정이 열리면 목록 아래의 ＋를 눌러 DachsRun을 고르고 ‘시스템 보호 기능 오버라이드’를 누르세요. ‘앱 선택’을 누르면 고른 앱에서만 되고, 휠 방향, 재생 조작, 다른 데스크탑으로 보내기는 되지 않습니다.",
                 "In the settings that open, press + below the list, choose DachsRun and press “Override System Protections”. With “Choose Apps” it works only in those apps, and the wheel, playback and other desktops are left out.")
    }
}

extension Reach {
    static var questions = Grant.mac
    static var grant: Grant { !questions.trusted() ? .none : questions.allowed?(Grant.every) == false ? .some : .all }
    /// Whether at least one app can be reached.
    static var control: Bool { questions.trusted() }
    /// Whether the windows of an app can be reached. Asks nobody.
    static func may(_ bundle: String?) -> Bool {
        switch grant {
        case .none: return false
        case .some: return bundle.map { questions.allowed?($0) == true } ?? false
        case .all: return true
        }
    }
    static func may(_ pid: pid_t) -> Bool { may(NSRunningApplication(processIdentifier:pid)?.bundleIdentifier) }
    static func askControl() { questions.ask(nil) }

    /// Nil when an app can be reached, or what to say. `text` is for when no app was allowed.
    static func excuse(_ pid: pid_t, _ text: @autoclosure () -> String) -> String? {
        guard !may(pid) else { return nil }
        guard control else { return text() }
        let name = NSRunningApplication(processIdentifier:pid)?.localizedName ?? t("이 앱","This app")
        return t("‘\(name)’ 앱은 허용한 앱에 없습니다. 시스템 설정의 ‘\(Paster.permission)’에서 DachsRun에 추가하세요","“\(name)” is not among the apps you allowed. Add it to DachsRun under “\(Paster.permission)” in System Settings")
    }
    /// The same, and asks macOS for that app.
    static func refusal(_ pid: pid_t, _ text: @autoclosure () -> String) -> String? {
        guard let excuse = excuse(pid,text()) else { return nil }
        questions.ask(control ? NSRunningApplication(processIdentifier:pid)?.bundleIdentifier : nil)
        return excuse
    }
    /// For what goes to no app in particular, which macOS lets through only when every app is allowed.
    static func refusal(_ text: @autoclosure () -> String) -> String? {
        let now = grant
        guard now != .all else { return nil }
        askControl()
        return now == .none ? text() : t("일부 앱만 허용되어 있어 할 수 없습니다. 시스템 설정의 ‘\(Paster.permission)’에서 DachsRun에 모든 앱을 허용하세요","This does not work with only some apps allowed. Allow all apps for DachsRun under “\(Paster.permission)” in System Settings")
    }
}

/// What was allowed, with a button for the rest.
struct GrantState: View {
    let grant: Grant
    var body: some View {
        switch grant {
        case .all: Text(t("허용됨","Allowed")).foregroundStyle(Color.secondary)
        case .some: HStack(spacing:8) { Text(t("일부 앱만 허용됨","Some apps only")).foregroundStyle(Color.orange); Button(t("모두 허용…","Allow All…")) { Reach.askControl() } }
        case .none: Button(t("권한 허용…","Allow…")) { Reach.askControl() }
        }
    }
}
