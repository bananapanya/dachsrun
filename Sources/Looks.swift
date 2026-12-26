import AppKit
import SwiftUI

/// The search window in small, in any theme. Drawn from the colours themselves, so that every theme can be seen at once.
struct Sample: View {
    let skin: Skin
    let dark: Bool
    var tint = Tint.system
    var custom = ""
    var fill = Fill.soft
    var body: some View {
        let own = Theme.palette(skin,dark,tint,custom), edge = Edge(radius:skin == .liquid ? 9 : skin == .pixel ? 0 : skin == .terminal ? 2 : 6,step:skin == .pixel ? 2 : 0)
        let solid = fill == .full || skin.solid, ink = solid ? \Palette.ink : \.text
        let row = Edge(radius:skin == .liquid ? 5 : skin == .pixel ? 0 : skin == .terminal ? 1 : 3,step:skin == .pixel ? 1 : 0)
        func color(_ part: KeyPath<Palette,NSColor>) -> Color { Color(nsColor:own[keyPath:part]) }
        func bar(_ width: CGFloat, _ part: KeyPath<Palette,NSColor>, _ opacity: CGFloat) -> some View {
            Rectangle().fill(color(part).opacity(opacity)).frame(width:width,height:3).clipShape(Edge(radius:skin == .pixel ? 0 : 1.5))
        }
        return ZStack {
            desktop
            VStack(alignment:.leading,spacing:0) {
                HStack(spacing:4) {
                    Image(systemName:"magnifyingglass").font(.system(size:7,weight:.semibold)).foregroundStyle(color(\.muted))
                    Text(t("닥스","Dachs")).font(.system(size:9,weight:.medium,design:skin.letters)).foregroundStyle(color(\.text))
                    Rectangle().fill(color(\.accent)).frame(width:1,height:9).offset(x:-2)
                }.padding(.horizontal,7).frame(height:18)
                Rectangle().fill(color(\.line)).frame(height:skin == .pixel ? 1.5 : 0.5)
                VStack(spacing:1) {
                    HStack(spacing:4) {
                        row.fill(color(solid ? \.ink : \.glow).opacity(solid ? 0.35 : 0.6)).frame(width:8,height:8)
                        Text(t("가나 Aa","Bb Aa")).font(.system(size:8,design:skin.letters)).foregroundStyle(color(ink))
                        Spacer(minLength:0)
                    }.padding(.horizontal,4).frame(height:14)
                        .background(row.fill(LinearGradient(colors:solid ? [color(\.chosen),color(\.beyond)] : [color(\.soft),color(\.softer)],startPoint:.leading,endPoint:.trailing)))
                    ForEach([30,22],id:\.self) { width in
                        HStack(spacing:4) {
                            row.fill(color(\.text).opacity(0.18)).frame(width:8,height:8)
                            bar(CGFloat(width),\.text,0.55)
                            Spacer(minLength:0)
                            bar(10,\.muted,0.5)
                        }.padding(.horizontal,4).frame(height:12)
                    }
                }.padding(3)
            }
            .background { if skin == .liquid { Color(white:dark ? 0.12 : 1).opacity(0.5) } else { LinearGradient(colors:[color(\.paper),color(\.far)],startPoint:.topLeading,endPoint:.bottomTrailing) } }
            .clipShape(edge)
            .overlay(edge.strokeBorder(skin == .liquid ? Color.white.opacity(dark ? 0.35 : 0.8) : color(\.line),lineWidth:skin == .pixel ? 1.5 : 0.75))
            .shadow(color:.black.opacity(0.18),radius:3,y:1.5)
            .padding(6)
        }
        .frame(height:76).clipped()
        .accessibilityHidden(true)
    }
    /// Glass is only seen over something.
    @ViewBuilder private var desktop: some View {
        if skin == .liquid {
            LinearGradient(colors:dark ? [Color(red:0.1,green:0.2,blue:0.55),Color(red:0.45,green:0.15,blue:0.5),Color(red:0.6,green:0.25,blue:0.25)]
                           : [Color(red:0.35,green:0.7,blue:1),Color(red:0.75,green:0.55,blue:1),Color(red:1,green:0.65,blue:0.6)],startPoint:.topLeading,endPoint:.bottomTrailing)
        } else { Color(white:dark ? 0.24 : 0.84) }
    }
}

/// A picture to choose by, with its name below and a frame around the one in use.
private struct Card<Content: View>: View {
    let name: String
    let on: Bool
    let action: () -> Void
    @ViewBuilder let content: Content
    var body: some View {
        Button(action:action) {
            VStack(spacing:5) {
                content.clipShape(RoundedRectangle(cornerRadius:8,style:.continuous))
                    .overlay(RoundedRectangle(cornerRadius:8,style:.continuous).strokeBorder(Color(nsColor:.separatorColor),lineWidth:1))
                    .padding(3)
                    .overlay(RoundedRectangle(cornerRadius:11,style:.continuous).strokeBorder(on ? Color.accent : .clear,lineWidth:2.5))
                Text(name).font(.system(size:11,weight:on ? .semibold : .regular)).foregroundStyle(on ? Color.primary : .secondary)
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(name).accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct LookPicker: View {
    @Binding var prefs: Preferences
    private func sample(_ dark: Bool) -> Sample { Sample(skin:prefs.skin,dark:dark,tint:prefs.tint,custom:prefs.custom,fill:prefs.fill) }
    var body: some View {
        HStack(spacing:10) {
            ForEach(Look.allCases,id:\.self) { one in
                Card(name:one.name,on:prefs.look == one,action:{ prefs.look = one }) {
                    if one == .system {
                        // Both sides, met in the middle.
                        sample(false).overlay { sample(true).mask { HStack(spacing:0) { Color.clear; Color.black } } }
                    } else { sample(one == .dark) }
                }
            }
        }.padding(.vertical,4)
    }
}

struct SkinPicker: View {
    @Binding var prefs: Preferences
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:8),count:4),spacing:10) {
            ForEach(Skin.allCases,id:\.self) { skin in
                Card(name:skin.name,on:prefs.skin == skin,action:{ prefs.skin = skin }) { Sample(skin:skin,dark:scheme == .dark,tint:prefs.tint,custom:prefs.custom,fill:prefs.fill) }
            }
        }.padding(.vertical,4)
    }
}

struct TintPicker: View {
    @Binding var prefs: Preferences
    @Environment(\.colorScheme) private var scheme
    private var own: Binding<Color> {
        Binding(get:{ Color(nsColor:NSColor(code:prefs.custom) ?? .orange) },set:{ prefs.custom = NSColor($0).code; prefs.tint = .custom })
    }
    var body: some View {
        HStack(spacing:0) {
            ForEach(Tint.allCases.filter { $0 != .custom },id:\.self) { one in
                dot(one,Color(nsColor:one.color("") ?? prefs.skin.palette(scheme == .dark).accent))
                Spacer(minLength:0)
            }
            // The colour itself is changed in the well beside it.
            dot(.custom,own.wrappedValue)
            ColorPicker(t("직접 고른 강조 색","Accent color of your own"),selection:own,supportsOpacity:false).labelsHidden().padding(.leading,6)
        }.padding(.vertical,2)
    }
    private func dot(_ one: Tint, _ color: Color) -> some View {
        let on = prefs.tint == one
        return Button { prefs.tint = one } label: {
            Circle().fill(color).frame(width:20,height:20)
                .overlay { if one == .system { Image(systemName:"paintpalette.fill").font(.system(size:9)).foregroundStyle(.white) } }
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.15)))
                .padding(3).overlay(Circle().strokeBorder(on ? Color.primary.opacity(0.7) : .clear,lineWidth:2)).contentShape(Circle())
        }.buttonStyle(.plain).help(one.name).accessibilityLabel(one.name).accessibilityAddTraits(on ? .isSelected : [])
    }
}
