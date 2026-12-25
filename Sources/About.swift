import AppKit

enum ProjectLink {
    static let website = URL(string:"https://bananapanya.com/apps/dachsrun/")!
    static let repository = URL(string:"https://github.com/bananapanya/dachsrun")!
    static let issues = URL(string:"https://github.com/bananapanya/dachsrun/issues")!
    static let sponsor = URL(string:"https://github.com/sponsors/splatoon-git")!
    static let all: [(String,URL)] = [(t("웹사이트","Website"),website),("GitHub",repository),(t("문의","Contact"),issues),(t("후원하기","Sponsor"),sponsor)]
}

enum AboutPanel {
    static let summary = t("한글로 대충 쳐도 앱과 설정을 찾아 여는 도구","Finds and opens apps and settings, even from a few letters")
    static func show() {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.paragraphSpacing = 6
        let plain: [NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:NSFont.smallSystemFontSize),.paragraphStyle:style,
                                                   .foregroundColor:NSColor.labelColor]
        let text = NSMutableAttributedString(string:summary + "\n",attributes:plain)
        for (index,(title,url)) in ProjectLink.all.enumerated() {
            if index > 0 { text.append(NSAttributedString(string:"  ·  ",attributes:plain)) }
            var link = plain
            link[.link] = url
            text.append(NSAttributedString(string:title,attributes:link))
        }
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(options:[.credits:text])
    }
}
