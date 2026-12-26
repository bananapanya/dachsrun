import AppKit
import SwiftUI

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed:CGFloat(hex >> 16 & 255)/255,green:CGFloat(hex >> 8 & 255)/255,blue:CGFloat(hex & 255)/255,alpha:1)
    }
    /// From #RRGGBB, or nil for anything else.
    convenience init?(code: String) {
        guard code.count == 7, code.first == "#", let value = UInt32(code.dropFirst(),radix:16) else { return nil }
        self.init(hex:value)
    }
    var code: String {
        guard let c = usingColorSpace(.sRGB) else { return "#000000" }
        func part(_ value: CGFloat) -> Int { Int((min(1,max(0,value))*255).rounded()) }
        return String(format:"#%02X%02X%02X",part(c.redComponent),part(c.greenComponent),part(c.blueComponent))
    }
    /// How light it is to the eye, from 0 to 1, as WCAG reckons it.
    var luminance: CGFloat {
        guard let c = usingColorSpace(.sRGB) else { return 0 }
        func part(_ v: CGFloat) -> CGFloat { v <= 0.04045 ? v/12.92 : pow((v+0.055)/1.055,2.4) }
        return 0.2126*part(c.redComponent)+0.7152*part(c.greenComponent)+0.0722*part(c.blueComponent)
    }
    func contrast(_ other: NSColor) -> CGFloat {
        let (a,b) = (luminance,other.luminance)
        return (max(a,b)+0.05)/(min(a,b)+0.05)
    }
}
extension NSAppearance {
    var isDark: Bool { bestMatch(from:[.aqua,.darkAqua]) == .darkAqua }
}

/// The colours of one theme, either its light or its dark side.
struct Palette {
    var paper: NSColor
    /// Where the paper runs to, further down. The same as the paper unless the theme has a gradient.
    var far: NSColor
    var text: NSColor
    var muted: NSColor
    var line: NSColor
    /// What is marked: a border, a dot, a badge.
    var accent: NSColor
    /// The chosen row, from its left to its right end.
    var chosen: NSColor
    var beyond: NSColor
    /// Letters on the chosen row.
    var ink: NSColor
    /// Letters that match what was typed. An accent too faint to read on the paper gives way to the text.
    var mark: NSColor { accent.contrast(paper) >= 3 ? accent : text }
    /// The same on a tinted row. The accent moves towards the letters until it can be read there.
    var softMark: NSColor {
        let grounds = [soft,softer]
        var made = accent
        for _ in 0..<12 where grounds.contains(where:{ made.contrast($0) < 4.5 }) { made = made.blended(withFraction:0.12,of:dark ? .white : .black) ?? made }
        return made
    }
    /// Letters on the accent itself.
    var badge: NSColor { NSColor.white.contrast(accent) >= 3 ? .white : NSColor(hex:0x111111) }

    /// The words in an empty field. The grey of macOS lets the paper through, and a text field would draw it nearly as dark as what is typed.
    var faint: NSColor { paper.blended(withFraction:muted.alphaComponent,of:muted.withAlphaComponent(1)) ?? muted }
    /// The chosen row when it is only tinted, from its left to its right end. The letters keep their colour on it.
    var soft: NSColor { wash(chosen,over:paper) }
    var softer: NSColor { wash(beyond,over:far) }
    var dark: Bool { paper.luminance < 0.2 }
    /// The accent or the row, whichever stands out more. On a dark ground that is mostly the accent, on a light one the row.
    func vivid(_ row: NSColor) -> NSColor { accent.contrast(paper) > row.contrast(paper) ? accent : row }
    /// Fainter for a glaring accent, so that the letters stay as easy to read as on the paper.
    private func wash(_ row: NSColor, over ground: NSColor) -> NSColor {
        var made = ground
        for share in dark ? [0.18,0.14,0.1,0.06] : [0.12,0.09,0.06] as [CGFloat] {
            made = ground.blended(withFraction:share,of:vivid(row)) ?? ground
            if (made.blended(withFraction:text.alphaComponent,of:text.withAlphaComponent(1)) ?? text).contrast(made) >= 7.1 { break }
        }
        return made
    }
    /// How strong the quieter letters on it are.
    static let hush: CGFloat = 0.82
    var glow: NSColor { vivid(chosen) }
    /// A small picture in the colour of what it stands for. It is darkened, or lightened on a dark ground, until it can be made out on its own faint tile.
    func glyph(_ hue: Hue) -> NSColor {
        guard let base = base(hue) else { return muted }
        let tile = soft.blended(withFraction:Hue.tile(dark),of:base) ?? soft
        var made = base
        for _ in 0..<12 where made.contrast(tile) < 3.2 { made = made.blended(withFraction:0.1,of:dark ? .white : .black) ?? made }
        return made
    }
    /// A theme has its own colours, so there everything that is marked takes the accent. Red always warns.
    func base(_ hue: Hue) -> NSColor? {
        guard let color = hue.color else { return nil }
        return own && hue != .red ? accent : Self.fixed(color,dark)
    }
    /// False for the colours of macOS.
    var own = true

    init(_ paper: UInt32, _ text: UInt32, _ muted: UInt32, _ line: UInt32, _ accent: UInt32, _ chosen: UInt32, _ ink: UInt32, far: UInt32? = nil, beyond: UInt32? = nil) {
        (self.paper,self.far) = (NSColor(hex:paper),NSColor(hex:far ?? paper))
        (self.text,self.muted,self.line) = (NSColor(hex:text),NSColor(hex:muted),NSColor(hex:line))
        (self.accent,self.chosen,self.beyond,self.ink) = (NSColor(hex:accent),NSColor(hex:chosen),NSColor(hex:beyond ?? chosen),NSColor(hex:ink))
    }
    /// The colours of macOS, as they are in this appearance.
    init(system dark: Bool) {
        func fixed(_ color: NSColor) -> NSColor { Self.fixed(color,dark) }
        paper = fixed(.windowBackgroundColor); far = paper
        text = fixed(.labelColor); muted = fixed(.secondaryLabelColor); line = fixed(.separatorColor)
        accent = fixed(.controlAccentColor); chosen = fixed(.selectedContentBackgroundColor); beyond = chosen
        ink = .white; own = false
    }
    static func fixed(_ color: NSColor, _ dark: Bool) -> NSColor {
        var made = color
        NSAppearance(named:dark ? .darkAqua : .aqua)?.performAsCurrentDrawingAppearance { made = color.usingColorSpace(.sRGB) ?? color }
        return made
    }
    /// The same theme with a colour of one's own. The chosen row is darkened until white letters can be read on it, and a light colour takes dark letters.
    func tinted(_ color: NSColor) -> Palette {
        var made = self, row = color
        made.accent = color
        if color.luminance > 0.5 { made.ink = NSColor(hex:0x111111) }
        else {
            made.ink = .white
            while row.contrast(.white) < 4.5, let darker = row.blended(withFraction:0.08,of:.black) { row = darker }
        }
        (made.chosen,made.beyond) = (row,row)
        return made
    }
}

/// A theme: colours, corners, letters and what the window is made of. Each has a light and a dark side.
enum Skin: String, Codable, CaseIterable {
    case plain, liquid, pixel, terminal, dachs, hanji, celadon, forest, cherry, lavender, ocean, sunset
    var name: String {
        switch self {
        case .plain: return t("기본","Plain")
        case .liquid: return t("리퀴드","Liquid")
        case .pixel: return t("픽셀","Pixel")
        case .terminal: return t("터미널","Terminal")
        case .dachs: return t("닥스","Dachs")
        case .hanji: return t("한지","Hanji")
        case .celadon: return t("청자","Celadon")
        case .forest: return t("숲","Forest")
        case .cherry: return t("벚꽃","Cherry")
        case .lavender: return t("라벤더","Lavender")
        case .ocean: return t("바다","Ocean")
        case .sunset: return t("노을","Sunset")
        }
    }
    /// Said of the chosen theme in the settings.
    var note: String {
        switch self {
        case .plain: return t("macOS의 창과 강조 색을 그대로 따릅니다.","Follows the windows and the accent color of macOS.")
        case .liquid: return t("뒤가 비치는 유리입니다. 둥근 모서리에 macOS의 강조 색을 씁니다.","Clear glass with round corners and the accent color of macOS.")
        case .pixel: return t("계단 모서리, 굵은 테두리, 고정폭 글자에 아이콘도 도트로 그립니다.","Stepped corners, thick borders, monospaced letters, and icons drawn in dots.")
        case .terminal: return t("고정폭 글자와 초록 글씨, 가는 주사선입니다.","Monospaced green letters and faint scan lines.")
        case .dachs: return t("닥스훈트의 갈색입니다.","The brown of a dachshund.")
        case .hanji: return t("한지 바탕에 먹색 글자, 인주색 강조입니다. 글꼴은 명조이고, 어두울 때는 먹색 바탕입니다.","Ink and a red seal on Korean paper. Serif letters, and an ink-dark ground at night.")
        case .celadon: return t("청자의 옥색입니다.","The jade of Korean celadon.")
        case .forest: return t("이끼와 나뭇잎의 초록입니다.","The green of moss and leaves.")
        case .cherry: return t("벚꽃의 분홍입니다.","The pink of cherry blossom.")
        case .lavender: return t("라벤더의 보라입니다.","The purple of lavender.")
        case .ocean: return t("바다의 파랑입니다.","The blue of the sea.")
        case .sunset: return t("주황에서 보라로 번지는 그러데이션입니다.","A gradient from orange to purple.")
        }
    }
    var symbol: String {
        switch self {
        case .plain: return "macwindow"
        case .liquid: return "drop"
        case .pixel: return "gamecontroller"
        case .terminal: return "terminal"
        case .dachs: return "dog"
        case .hanji: return "scroll"
        case .celadon: return "cup.and.saucer"
        case .forest: return "leaf"
        case .cherry: return "camera.macro"
        case .lavender: return "sparkles"
        case .ocean: return "water.waves"
        case .sunset: return "sunset"
        }
    }
    /// The colours come from macOS, so its own accent stays in use.
    var system: Bool { self == .plain || self == .liquid }
    func palette(_ dark: Bool) -> Palette {
        switch (self,dark) {
        case (.plain,_), (.liquid,_): return Palette(system:dark)
        case (.pixel,false): return Palette(0xF7F3E3,0x1B1B3A,0x5C5C7A,0x1B1B3A,0xD4003A,0x2B4CD8,0xFFFFFF)
        case (.pixel,true): return Palette(0x12122B,0xF4F4FF,0x9FA0CC,0x6C6CF0,0xFFD23F,0xFFD23F,0x12122B)
        case (.terminal,false): return Palette(0xF3F6EE,0x12331C,0x4A6651,0xB9C9B6,0x1B7A38,0x1B7A38,0xFFFFFF)
        case (.terminal,true): return Palette(0x07110A,0xB6F5C0,0x6FAE7C,0x1F4428,0x3BE36B,0x3BE36B,0x04120A)
        case (.dachs,false): return Palette(0xFBF4E9,0x3A2415,0x7C614D,0xE2D0B8,0xA85B17,0x8A4B1F,0xFFF8EE)
        case (.dachs,true): return Palette(0x241912,0xF5E6D3,0xBCA28B,0x463328,0xE09A4F,0xD08A48,0x1E120A)
        case (.hanji,false): return Palette(0xF5EFE0,0x26221C,0x6A6152,0xD9CFB9,0xB3372B,0x2F2A24,0xF8F2E4)
        case (.hanji,true): return Palette(0x1C1B1A,0xEAE3D3,0xA49C8C,0x3B3834,0xE8705F,0xE6DCC6,0x1C1B1A)
        case (.celadon,false): return Palette(0xEAF2EC,0x1E3A34,0x526C65,0xC4D8CC,0x2A7565,0x2A6C61,0xFFFFFF)
        case (.celadon,true): return Palette(0x14221F,0xDCEDE5,0x8FB0A5,0x2A423C,0x7CC4AE,0x7CC4AE,0x10201B)
        case (.forest,false): return Palette(0xF1F5E9,0x23301B,0x5A684D,0xD0DABF,0x47741F,0x3F6B1F,0xFFFFFF)
        case (.forest,true): return Palette(0x161D12,0xE3EBD8,0x9CAB8B,0x313D28,0xA3CC6B,0x4B7828,0xFFFFFF)
        case (.cherry,false): return Palette(0xFFF3F6,0x4A1F2E,0x855262,0xF3D0DA,0xCC2C64,0xC42A60,0xFFFFFF)
        case (.cherry,true): return Palette(0x26151B,0xFBE4EB,0xC798A7,0x4A2A36,0xFF8FB1,0xFF8FB1,0x2B0F19)
        case (.lavender,false): return Palette(0xF5F2FD,0x2C2350,0x675D8C,0xDAD2F2,0x6B4FD0,0x6246C6,0xFFFFFF)
        case (.lavender,true): return Palette(0x1B1830,0xEAE6FA,0xA9A1CF,0x38325A,0xB49CFF,0x7457DB,0xFFFFFF)
        case (.ocean,false): return Palette(0xEDF5FB,0x10304A,0x4B6A82,0xC7DCEC,0x0A6BAE,0x0A65A5,0xFFFFFF)
        case (.ocean,true): return Palette(0x0C1A2B,0xDCEBFA,0x8FAECB,0x1F3854,0x4DB5FF,0x1F6FB8,0xFFFFFF)
        case (.sunset,false): return Palette(0xFFF1E6,0x43203A,0x7A4F6E,0xF0CDD0,0xB23A1A,0xC8402F,0xFFFFFF,far:0xFBE3EE,beyond:0xA8327A)
        case (.sunset,true): return Palette(0x331838,0xFCE7E4,0xC7A0B8,0x573360,0xFF8A5C,0xBC4430,0xFFFFFF,far:0x1A1230,beyond:0x9A2F7D)
        }
    }
    var letters: SwiftUI.Font.Design {
        switch self {
        case .pixel, .terminal: return .monospaced
        case .hanji: return .serif
        default: return .default
        }
    }
    /// A corner that is this round in the plain theme.
    func corner(_ base: CGFloat) -> CGFloat {
        switch self {
        case .liquid: return base >= 14 ? 26 : (base*1.8).rounded()
        case .pixel: return 0
        case .terminal: return min(3,base)
        default: return base
        }
    }
    /// A tint would be lost on glass, and in dots or on a terminal the full row belongs to the look.
    var solid: Bool { [.liquid,.pixel,.terminal].contains(self) }
    func edge(_ base: CGFloat) -> Edge { Edge(radius:corner(base),step:self == .pixel ? (base >= 14 ? 4 : base >= 8 ? 2 : 1) : 0) }
}

/// How much of what is behind the glass shows.
enum Haze: String, Codable, CaseIterable {
    case thin, usual, thick
    var name: String {
        switch self {
        case .thin: return t("맑게","Clear")
        case .usual: return t("보통","Medium")
        case .thick: return t("진하게","Dense")
        }
    }
    var veil: CGFloat {
        switch self {
        case .thin: return 0
        case .usual: return 0.4
        case .thick: return 0.75
        }
    }
}

/// How the chosen row is marked.
enum Fill: String, Codable, CaseIterable {
    case soft, full
    var name: String { self == .soft ? t("은은하게","Soft") : t("진하게","Solid") }
}

/// The colour of a small picture, by what it stands for.
enum Hue: CaseIterable {
    case plain, blue, green, teal, orange, indigo, brown, red
    var color: NSColor? {
        switch self {
        case .plain: return nil
        case .blue: return .systemBlue
        case .green: return .systemGreen
        case .teal: return .systemTeal
        case .orange: return .systemOrange
        case .indigo: return .systemIndigo
        case .brown: return .systemBrown
        case .red: return .systemRed
        }
    }
    static func tile(_ dark: Bool) -> CGFloat { dark ? 0.2 : 0.13 }
}

/// Round corners, or corners cut in two steps as if drawn in large dots.
struct Edge: InsettableShape {
    var radius: CGFloat
    var step: CGFloat = 0
    var inset: CGFloat = 0
    func inset(by amount: CGFloat) -> Edge { var other = self; other.inset += amount; return other }
    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx:inset,dy:inset)
        guard step > 0 else { return RoundedRectangle(cornerRadius:max(0,radius-inset),style:.continuous).path(in:r) }
        let s = min(step,min(r.width,r.height)/4)
        var path = Path()
        // One corner, turned for the other three.
        let corner = [CGPoint(x:0,y:2*s),CGPoint(x:s,y:2*s),CGPoint(x:s,y:s),CGPoint(x:2*s,y:s),CGPoint(x:2*s,y:0)]
        path.addLines(corner.map { CGPoint(x:r.minX+$0.x,y:r.minY+$0.y) } + corner.reversed().map { CGPoint(x:r.maxX-$0.x,y:r.minY+$0.y) }
                      + corner.map { CGPoint(x:r.maxX-$0.x,y:r.maxY-$0.y) } + corner.reversed().map { CGPoint(x:r.minX+$0.x,y:r.maxY-$0.y) })
        path.closeSubpath()
        return path
    }
}

/// The looks that every window reads. Set from the settings when they change.
enum Theme {
    static var skin = Skin.plain
    static var tint = Tint.system
    static var custom = Preferences.ownColor
    static var haze = Haze.usual
    static var scale = Scale.usual
    static var fill = Fill.soft
    static func use(_ prefs: Preferences) { (skin,tint,custom,haze,scale,fill) = (prefs.skin,prefs.tint,prefs.custom,prefs.haze,prefs.scale,prefs.fill) }
    /// Whether the chosen row is filled, so that its letters take another colour.
    static var solid: Bool { fill == .full || skin.solid }
    /// The corners of a window, and those of a row eight points inside it, which run beside them.
    static let sheet: CGFloat = 18, row: CGFloat = 10
    /// Changes with everything a view may have kept from an earlier look.
    static var stamp: String { [skin.rawValue,tint.rawValue,tint == .custom ? custom : "",haze.rawValue,scale.rawValue,fill.rawValue].joined(separator:" ") }

    static func palette(_ skin: Skin, _ dark: Bool, _ tint: Tint = Theme.tint, _ custom: String = Theme.custom) -> Palette {
        let own = skin.palette(dark)
        guard let color = tint.color(custom) else { return own }
        return own.tinted(Palette.fixed(color,dark))
    }
    /// A colour that is worked out when it is drawn, so that it follows light and dark.
    static func color(_ part: KeyPath<Palette,NSColor>) -> NSColor { color { $0[keyPath:part] } }
    static func color(_ part: @escaping (Palette) -> NSColor) -> NSColor {
        let (skin,tint,custom) = (skin,tint,custom)
        return NSColor(name:nil) { part(palette(skin,$0.isDark,tint,custom)) }
    }

    /// A measure of the search window, in whole points.
    static func sized(_ value: CGFloat) -> CGFloat { (value*scale.factor).rounded() }
    static func font(_ size: CGFloat, _ weight: SwiftUI.Font.Weight = .regular) -> SwiftUI.Font { .system(size:size,weight:weight,design:skin.letters) }
    static func typeface(_ size: CGFloat) -> NSFont {
        let plain = NSFont.systemFont(ofSize:size), design: NSFontDescriptor.SystemDesign
        switch skin.letters {
        case .monospaced: design = .monospaced
        case .serif: design = .serif
        default: return plain
        }
        return plain.fontDescriptor.withDesign(design).flatMap { NSFont(descriptor:$0,size:size) } ?? plain
    }
}

extension Color {
    // The plain theme uses the colours of macOS as they are.
    static var paper: Color { Color(nsColor:Theme.skin.system ? .windowBackgroundColor : Theme.color(\.paper)) }
    static var far: Color { Color(nsColor:Theme.skin.system ? .windowBackgroundColor : Theme.color(\.far)) }
    static var text: Color { Color(nsColor:Theme.skin.system ? .labelColor : Theme.color(\.text)) }
    /// On glass the grey of macOS would be lost.
    static var muted: Color { Theme.skin == .liquid ? Color(nsColor:.labelColor).opacity(0.85) : Color(nsColor:Theme.skin.system ? .secondaryLabelColor : Theme.color(\.muted)) }
    static var line: Color { Color(nsColor:Theme.skin.system ? .separatorColor : Theme.color(\.line)) }
    private static var usual: Bool { Theme.skin.system && Theme.tint == .system }
    static var chosen: Color { Color(nsColor:usual ? .selectedContentBackgroundColor : Theme.color(\.chosen)) }
    static var beyond: Color { Color(nsColor:usual ? .selectedContentBackgroundColor : Theme.color(\.beyond)) }
    static var ink: Color { usual ? .white : Color(nsColor:Theme.color(\.ink)) }
    static var accent: Color { Color(nsColor:usual ? .controlAccentColor : Theme.color(\.accent)) }
    /// What lies behind the glass is not known, so there the letters are only bold.
    static var mark: Color { Theme.skin == .liquid ? .text : Color(nsColor:Theme.color(\.mark)) }
    /// Found letters on the chosen row. On a filled one they keep the colour of the rest.
    static var rowMark: Color? { Theme.solid ? nil : Color(nsColor:Theme.color(\.softMark)) }
    static var badge: Color { Color(nsColor:Theme.color(\.badge)) }
    /// Letters on the chosen row, and the quieter ones.
    static var onRow: Color { Theme.solid ? .ink : .text }
    static var onRowQuiet: Color { Theme.solid ? .ink.opacity(0.85) : .text.opacity(Palette.hush) }
}

// MARK: - What the windows are made of

/// The sheet every window of DachsRun lies on: its material, its corners and its border.
struct Sheet: ViewModifier {
    var base = Theme.sheet
    @Environment(\.colorScheme) private var scheme
    private var edge: Edge { Theme.skin.edge(base) }
    func body(content: Content) -> some View {
        if Theme.skin == .liquid { glass(content.foregroundStyle(Color.text).tint(Color.accent)) }
        else {
            content.foregroundStyle(Color.text).tint(Color.accent)
                .background { paper }
                .clipShape(edge)
                .overlay { border.allowsHitTesting(false) }
        }
    }
    @ViewBuilder private func glass(_ content: some View) -> some View {
        // A message is read in passing, so it is never quite clear.
        let veiled = content.background(Color.paper.opacity(base < 14 ? max(0.75,Theme.haze.veil) : Theme.haze.veil)).clipShape(edge)
        if #available(macOS 26,*) { veiled.glassEffect(.regular,in:edge) }
        else { veiled.background(Frosted(radius:edge.radius)).overlay(edge.strokeBorder(Color.white.opacity(0.25),lineWidth:1).allowsHitTesting(false)) }
    }
    @ViewBuilder private var paper: some View {
        switch Theme.skin {
        case .sunset: LinearGradient(colors:[.paper,.far],startPoint:.topLeading,endPoint:.bottomTrailing)
        case .terminal:
            Color.paper.overlay(Canvas { context,size in
                for y in stride(from:CGFloat(0),to:size.height,by:3) { context.fill(Path(CGRect(x:0,y:y,width:size.width,height:1)),with:.color(Color.text.opacity(0.035))) }
            })
        default: Color.paper
        }
    }
    @ViewBuilder private var border: some View {
        if Theme.skin == .pixel {
            // A lit upper edge and a shaded lower one, as on an old game's window.
            ZStack {
                edge.inset(by:3).strokeBorder(LinearGradient(stops:[.init(color:.white.opacity(0.35),location:0),.init(color:.white.opacity(0),location:0.5),.init(color:.black.opacity(0.22),location:1)],
                                                             startPoint:.top,endPoint:.bottom),lineWidth:2)
                edge.strokeBorder(Color.line,lineWidth:3)
            }
        } else {
            // Light falls on the upper edge, just inside the border.
            ZStack {
                if Theme.skin != .terminal {
                    edge.inset(by:1).strokeBorder(LinearGradient(stops:[.init(color:.white.opacity(scheme == .dark ? 0.12 : 0.7),location:0),.init(color:.white.opacity(0),location:0.35)],startPoint:.top,endPoint:.bottom))
                }
                edge.strokeBorder(Color.line)
            }
        }
    }
}
extension View {
    func sheet(_ base: CGFloat = Theme.sheet) -> some View { modifier(Sheet(base:base)) }
    /// The ground of a row that is chosen, or that the pointer is over.
    func ground(_ chosen: Bool, _ hovering: Bool) -> some View {
        let edge = Theme.skin.edge(Theme.row)
        return foregroundStyle(chosen ? Color.onRow : .text).background {
            if chosen, !Theme.solid {
                edge.fill(LinearGradient(colors:[Color(nsColor:Theme.color(\.soft)),Color(nsColor:Theme.color(\.softer))],startPoint:.leading,endPoint:.trailing))
                    .overlay(edge.strokeBorder(Color(nsColor:Theme.color(\.glow)).opacity(0.16)))
            } else if chosen {
                edge.fill(LinearGradient(colors:[.chosen,.beyond],startPoint:.leading,endPoint:.trailing))
                    .overlay { if Theme.skin == .liquid { edge.strokeBorder(LinearGradient(colors:[.white.opacity(0.45),.white.opacity(0.08)],startPoint:.top,endPoint:.bottom)) } }
            } else { edge.fill(Color.text.opacity(hovering ? 0.05 : 0)).animation(.easeOut(duration:0.12),value:hovering) }
        }
    }
}

/// Before macOS 26 there is no glass. This is the blur that menus had.
private struct Frosted: NSViewRepresentable {
    let radius: CGFloat
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        (view.material,view.blendingMode,view.state) = (.popover,.behindWindow,.active)
        let side = 2*radius+1, mask = NSImage(size:CGSize(width:side,height:side),flipped:false) { [radius] all in
            NSColor.black.setFill(); NSBezierPath(roundedRect:all,xRadius:radius,yRadius:radius).fill(); return true
        }
        mask.capInsets = NSEdgeInsets(top:radius,left:radius,bottom:radius,right:radius)
        mask.resizingMode = .stretch
        view.maskImage = mask
        return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

/// A line between two parts. It takes one point, whatever the theme draws.
struct Rule: View {
    /// The room it takes, which a window has to count in its height.
    static let room: CGFloat = 1
    var upright = false
    var body: some View {
        let thick: CGFloat = Theme.skin == .pixel ? 2 : 1
        Color.clear.frame(width:upright ? Self.room : nil,height:upright ? nil : Self.room)
            .overlay { Rectangle().fill(Color.line.opacity(Theme.skin == .pixel ? 0.55 : 1)).frame(width:upright ? thick : nil,height:upright ? nil : thick) }
            .accessibilityHidden(true)
    }
}

/// A key as it looks on a keyboard: a light cap with a line around it.
struct Keycap: View {
    let key: String
    var size: CGFloat = 11
    var chosen = false
    var body: some View {
        let edge = Theme.skin.edge(5), ink = chosen ? Color.onRow : .text
        Text(key).font(Theme.font(size-0.5,.medium)).foregroundStyle(ink.opacity(0.8)).padding(.horizontal,5).frame(minWidth:size+7,minHeight:size+6)
            .background(edge.fill(ink.opacity(0.06))).overlay(edge.strokeBorder(ink.opacity(0.12)))
    }
}

/// The strip at the foot of a window, a shade off the rest.
struct Foot<Content: View>: View {
    let height: CGFloat
    @ViewBuilder let content: Content
    var body: some View {
        HStack(spacing:14) { content }.padding(.horizontal,18).frame(maxWidth:.infinity).frame(height:height).background(Color.text.opacity(0.025))
    }
}

/// A key and what it does, at the foot of a window.
struct Hint: View {
    let key: String
    let text: String
    var size: CGFloat = 11
    var body: some View {
        HStack(spacing:5) {
            if !key.isEmpty { Keycap(key:key,size:size) }
            Text(text).font(Theme.font(size)).foregroundStyle(Color.muted)
        }.fixedSize().accessibilityElement(children:.combine)
    }
}

/// Empties the search. Only there while something is typed.
struct ClearButton: View {
    let shown: Bool
    var size: CGFloat = 15
    var action: () -> Void
    var body: some View {
        if shown {
            Button(action:action) { Image(systemName:Theme.skin == .pixel ? "xmark" : "xmark.circle.fill").font(.system(size:size,weight:Theme.skin == .pixel ? .bold : .regular)).foregroundStyle(Color.muted).contentShape(Rectangle()) }
                .buttonStyle(.plain).focusable(false).help(t("지우기 (esc)","Clear (esc)")).accessibilityLabel(t("입력 지우기","Clear the text"))
        }
    }
}

/// The icon of a file or an app. The pixel theme draws it in dots.
struct Picture: View {
    let path: String
    let size: CGFloat
    var body: some View {
        if Theme.skin == .pixel { Image(nsImage:Icons.dots(path,Int((size/2).rounded()))).resizable().interpolation(.none).frame(width:size,height:size) }
        else { Image(nsImage:Icons.file(path)).resizable().frame(width:size,height:size) }
    }
}
