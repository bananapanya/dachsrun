import Foundation

/// The language of the app: Korean where macOS prefers it to English, and English for everybody else.
/// macOS decides between the two, so the choice for one app in System Settings › Language & Region counts as well.
enum Tongue {
    static var english = Bundle.main.preferredLocalizations.first.map { !$0.hasPrefix("ko") } ?? false
    /// Both names of something that is searched, the one that is shown first.
    static func both(_ korean: String, _ english: String) -> [String] { Tongue.english ? [english,korean] : [korean,english] }
}
/// A text in both languages, side by side where it is used.
func t(_ korean: @autoclosure () -> String, _ english: @autoclosure () -> String) -> String { Tongue.english ? english() : korean() }
