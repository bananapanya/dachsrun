import AppKit
import SwiftUI

/// What the windows look like after they changed their size.
extension Checks {
    private static func picture(_ window: NSWindow) -> NSBitmapImageRep {
        let view = window.contentView!, rep = view.bitmapImageRepForCachingDisplay(in:view.bounds)!
        view.cacheDisplay(in:view.bounds,to:rep)
        return rep
    }
    /// How many of the points looked at differ, or nil when the sizes do.
    private static func apart(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep) -> Int? {
        guard a.pixelsWide == b.pixelsWide, a.pixelsHigh == b.pixelsHigh, a.bytesPerRow == b.bytesPerRow, let one = a.bitmapData, let two = b.bitmapData else { return nil }
        var count = 0
        for at in stride(from:0,to:a.bytesPerRow*a.pixelsHigh,by:4) where abs(Int(one[at])-Int(two[at])) > 24 || abs(Int(one[at+1])-Int(two[at+1])) > 24 || abs(Int(one[at+2])-Int(two[at+2])) > 24 { count += 1 }
        return count
    }
    private static func aside(_ window: NSWindow) { window.setFrameOrigin(CGPoint(x:-30000,y:-30000)); window.orderBack(nil) }
    private static func settle(_ time: TimeInterval = 0.12) { RunLoop.main.run(until:Date()+time) }

    /// Whatever changes in the list, the window has to show the same as one that was opened with it: the old rows gone, and nothing cut off.
    static func shape() {
        let model = Demo.model()
        model.running = { _ in true }; model.prefs.rows = 6
        model.readWindows = { $0(Demo.windows()) }
        model.readOpen = { ["com.microsoft.VSCode","com.google.Chrome","com.apple.Safari","com.bananapanya.dachsdeck","com.apple.iCal"].map { OpenApp(bundle:$0) } }
        for (skin,scale) in [(Skin.plain,Scale.usual),(.liquid,.usual),(.pixel,.larger)] {
            model.prefs.skin = skin; model.prefs.scale = scale; Theme.use(model.prefs)
            model.search(""); model.show()
            let panel = RunPanel(model,interactive:false)
            panel.fit(); aside(panel); settle()
            let top = panel.frame.maxY
            func same(_ what: String) {
                check(panel.frame.height == RootView.height(model.menu?.count ?? min(model.shown.count,model.prefs.rows),model.menu != nil),"the window takes its height at once: \(what)")
                settle()
                let fresh = RunPanel(model,interactive:false)
                fresh.fit(); aside(fresh); settle()
                let wrong = apart(picture(panel),picture(fresh)), name = "\(what), \(skin.rawValue), \(scale.rawValue)"
                fresh.orderOut(nil)
                check(panel.frame.maxY == top && abs(panel.frame.height-Demo.tall(model)) < 0.5,"the window is as tall as what it shows: \(name)")
                check(wrong.map { $0 < 40 } == true,"nothing old and nothing cut off: \(name), \(wrong.map(String.init) ?? "another size")")
            }
            same("all that is open")
            model.toggleMenu(); same("the acts")
            model.type("복사"); same("acts that were found")
            model.type("없는 동작"); same("no act")
            model.type(""); same("all acts again")
            model.toggleMenu(); same("back to the list")
            if let app = model.shown.first(where:model.folds) { model.fold(app); same("folded"); model.fold(app); same("unfolded") }
            model.search("ㅅㅈ"); same("found")
            model.toggleMenu(); model.reread(); same("the acts, with what is open read again")
            model.toggleMenu(); model.search("없는 말입니다"); same("nothing by that name")
            model.search("3만 5천 * 12"); same("a sum")
            model.search(""); same("the search emptied")
            // The acts of a row further down than the list shows, and back to that row.
            model.selected = model.shown.count-1
            check(model.selected >= model.prefs.rows,"there are more rows than are shown at once"); settle()
            model.toggleMenu(); settle(); model.toggleMenu(); settle()
            let back = picture(panel)
            model.selected = 0; settle(); model.selected = model.shown.count-1; settle()
            check(apart(back,picture(panel)).map { $0 < 40 } == true,"the chosen row is in sight again after its acts, \(skin.rawValue)")
            model.selected = 0
            panel.orderOut(nil)
        }
        model.prefs.skin = Preferences().skin; model.prefs.scale = .usual; Theme.use(model.prefs)
        check(model.catalog.allSatisfy { model.acts($0).count <= Act.most },"no row has more acts than there is room for")
        strips(model)
        spreads()
    }
    /// The keys at the foot keep their width, so too many of them would push the whole window apart.
    private static func strips(_ model: RunModel) {
        for english in [false,true] {
            Tongue.english = english
            for scale in Scale.allCases {
                model.prefs.scale = scale; Theme.use(model.prefs)
                for version in [nil,"10.10.10"] {
                    model.updater.available = version
                    for text in ["","크롬","vsc","기획","닥스훈트 산책","절반","뜻 산책","이모지 하트","타이머 25분","테마","없는 말입니다"] {
                        model.search(text)
                        for menu in [false,true] {
                            if menu { model.toggleMenu() }
                            for row in menu ? 0..<1 : 0..<max(1,min(model.shown.count,12)) {
                                if !menu { model.selected = row }
                                let wide = NSHostingController(rootView:RootView(model:model,live:false).strip).sizeThatFits(in:CGSize(width:1,height:100)).width
                                check(wide <= RootView.width,"the foot fits: \(text) \(row)\(menu ? " acts" : ""), \(scale.rawValue)\(english ? ", English" : "")\(version == nil ? "" : ", with an update"): \(wide) of \(RootView.width)")
                            }
                        }
                    }
                }
            }
        }
        Tongue.english = false; model.updater.available = nil
        model.prefs.scale = .usual; Theme.use(model.prefs); model.search("")
    }
    /// The list of open windows changes its height as well.
    private static func spreads() {
        let model = Demo.overview(CGSize(width:OverviewView.list,height:900),.list), panel = OverviewPanel(model,interactive:false)
        panel.fit(); aside(panel); settle()
        let top = panel.frame.maxY
        for (what,change) in [("all",{}),("found",{ model.search("ㄱㅎㅇ") }),("none",{ model.search("없는 창") }),("all again",{ model.search("") })] as [(String,() -> Void)] {
            change(); settle()
            let fresh = OverviewPanel(model,interactive:false)
            fresh.fit(); aside(fresh); settle()
            let wrong = apart(picture(panel),picture(fresh))
            fresh.orderOut(nil)
            check(panel.frame.maxY == top && wrong.map { $0 < 40 } == true,"the list of windows shows what it has: \(what), \(wrong.map(String.init) ?? "another size")")
        }
        panel.orderOut(nil)
    }
}
