import AppKit

/// Colours typed as a web page or a design tool writes them, and what the other ways to write them are: #FF8800, rgb(255, 136, 0), hsl(32 100% 50%).
struct Shade: Equatable {
    /// From 0 to 1, in sRGB.
    var red: Double, green: Double, blue: Double, alpha = 1.0
    var color: NSColor { NSColor(srgbRed:red,green:green,blue:blue,alpha:alpha) }

    private static let named: Set<String> = ["색","색상","컬러","color","colour"]
    private static let form = try! NSRegularExpression(pattern:#"^(rgb|hsl)a?\(\s*([\d.]+)(?:deg|°)?\s*[,\s]\s*([\d.]+)(%?)\s*[,\s]\s*([\d.]+)(%?)\s*(?:[,/]\s*([\d.]+)(%?)\s*)?\)$"#)
    static func read(_ typed: String) -> Shade? {
        var text = typed.trimmingCharacters(in:.whitespaces).lowercased(), told = false
        guard text.count <= 60 else { return nil }
        // 색 ff8800: without the mark the letters alone could be any word.
        if let space = text.firstIndex(where:\.isWhitespace), named.contains(String(text[..<space])) { text = text[space...].trimmingCharacters(in:.whitespaces); told = true }
        if text.hasPrefix("#") { return code(String(text.dropFirst())) }
        if text.hasPrefix("0x"), text.count == 8 { return code(String(text.dropFirst(2))) }
        if told, let shade = code(text) { return shade }
        guard let match = form.firstMatch(in:text,range:NSRange(text.startIndex...,in:text)) else { return nil }
        func part(_ index: Int) -> String { Range(match.range(at:index),in:text).map { String(text[$0]) } ?? "" }
        guard let first = Double(part(2)), let second = Double(part(3)), let third = Double(part(5)), let clear = part(7).isEmpty ? 1 : Double(part(7)) else { return nil }
        let alpha = part(8) == "%" ? clear/100 : clear
        guard alpha <= 1 else { return nil }
        if part(1) == "hsl" {
            guard first <= 360, second <= 100, third <= 100 else { return nil }
            return hsl(first,second/100,third/100,alpha)
        }
        guard max(first,second,third) <= 255, part(4).isEmpty, part(6).isEmpty else { return nil }
        return Shade(red:first/255,green:second/255,blue:third/255,alpha:alpha)
    }
    /// f80, ff8800, and with how clear it is at the end: f808, ff880080.
    private static func code(_ text: String) -> Shade? {
        guard [3,4,6,8].contains(text.count), text.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else { return nil }
        let full = text.count < 6 ? text.map { "\($0)\($0)" }.joined() : text
        guard let value = UInt32(full.count == 6 ? full + "ff" : full,radix:16) else { return nil }
        func part(_ shift: UInt32) -> Double { Double(value >> shift & 255)/255 }
        return Shade(red:part(24),green:part(16),blue:part(8),alpha:part(0))
    }
    private static func hsl(_ hue: Double, _ full: Double, _ light: Double, _ alpha: Double) -> Shade {
        let reach = full*min(light,1-light)
        func part(_ n: Double) -> Double { let k = (n+hue/30).truncatingRemainder(dividingBy:12); return light-reach*max(-1,min(k-3,9-k,1)) }
        return Shade(red:part(0),green:part(8),blue:part(4),alpha:alpha)
    }

    // MARK: - Written out

    private static func whole(_ value: Double) -> Int { Int((min(1,max(0,value))*255).rounded()) }
    /// 0.5, without zeros at the end.
    private var clear: String { let text = String(format:"%.2f",alpha); return text.replacingOccurrences(of:#"\.?0+$"#,with:"",options:.regularExpression) }
    var hex: String { ([red,green,blue] + (alpha < 1 ? [alpha] : [])).reduce("#") { $0 + String(format:"%02X",Self.whole($1)) } }
    var rgb: String {
        let parts = [red,green,blue].map { "\(Self.whole($0))" }.joined(separator:", ")
        return alpha < 1 ? "rgba(\(parts), \(clear))" : "rgb(\(parts))"
    }
    var hsl: String {
        let most = max(red,green,blue), least = min(red,green,blue), light = (most+least)/2, reach = most-least
        var hue = 0.0
        if reach > 0 {
            hue = most == red ? ((green-blue)/reach).truncatingRemainder(dividingBy:6) : most == green ? (blue-red)/reach+2 : (red-green)/reach+4
            hue = (hue*60+360).truncatingRemainder(dividingBy:360)
        }
        let full = reach == 0 ? 0 : reach/(1-abs(2*light-1))
        func round(_ value: Double) -> Int { Int(value.rounded()) }
        let parts = "\(round(hue)%360), \(round(full*100))%, \(round(light*100))%"
        return alpha < 1 ? "hsla(\(parts), \(clear))" : "hsl(\(parts))"
    }
    static func entries(_ typed: String) -> [Entry] {
        guard let shade = read(typed) else { return [] }
        return [("HEX",shade.hex),("RGB",shade.rgb),("HSL",shade.hsl)].map { Entry(id:"color:"+$0,kind:.sum,title:$1,detail:$0,icon:.color(shade.color),action:.copy($1)) }
    }
}
