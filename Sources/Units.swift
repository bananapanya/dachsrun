import Foundation

/// Amounts from one unit to another: 32평, 10km 마일, 72 f c, 5 ft in cm. Worked out here, with nothing looked up.
enum Units {
    enum Kind { case length, weight, area, volume, heat, data, speed, time }
    struct Unit {
        let show: String
        let kind: Kind
        /// The base amount is (amount + shift) × size.
        let size: Decimal
        var shift = Decimal(0)
        /// What the amount is turned into when no other unit is named.
        let to: String?
        let names: [String]
        /// As it is written behind an amount.
        var label: String { Tongue.english ? Units.english[show] ?? show : show }
        var other: String? { Tongue.english && show == "㎡" ? "ft²" : to }
    }
    private static let english = ["근":"geun","돈":"don","평":"pyeong","초":"sec","분":"min","시간":"h","일":"days","주":"weeks"]
    private static func unit(_ show: String, _ kind: Kind, _ size: String, _ to: String?, _ names: [String], shift: String = "0") -> Unit {
        Unit(show:show,kind:kind,size:Decimal(string:size)!,shift:Decimal(string:shift)!,to:to,names:names)
    }
    static let all: [Unit] = [
        unit("mm",.length,"0.001","cm",["mm","밀리미터","밀리"]), unit("cm",.length,"0.01","in",["cm","센티미터","센티","센치"]),
        unit("m",.length,"1","ft",["m","미터"]), unit("km",.length,"1000","mi",["km","킬로미터"]),
        unit("in",.length,"0.0254","cm",["in","inch","inches","인치","\""]), unit("ft",.length,"0.3048","m",["ft","feet","foot","피트"]),
        unit("yd",.length,"0.9144","m",["yd","yard","yards","야드"]), unit("mi",.length,"1609.344","km",["mi","mile","miles","마일"]),
        unit("mg",.weight,"0.001","g",["mg","밀리그램"]), unit("g",.weight,"1","oz",["g","그램"]),
        unit("kg",.weight,"1000","lb",["kg","킬로그램","킬로"]), unit("t",.weight,"1000000","kg",["t","톤","ton"]),
        unit("oz",.weight,"28.349523125","g",["oz","온스","ounce","ounces"]), unit("lb",.weight,"453.59237","kg",["lb","lbs","파운드","pound","pounds"]),
        unit("근",.weight,"600","kg",["근"]), unit("돈",.weight,"3.75","g",["돈"]),
        // One 평 is 400/121 ㎡.
        unit("㎡",.area,"1","평",["㎡","m2","m²","제곱미터","평방미터","sqm"]), unit("평",.area,"3.305785123966942148760330578512","㎡",["평"]),
        unit("㎢",.area,"1000000","㎡",["㎢","km2","km²","제곱킬로미터"]), unit("ha",.area,"10000","㎡",["ha","헥타르"]),
        unit("ac",.area,"4046.8564224","㎡",["ac","acre","acres","에이커"]), unit("ft²",.area,"0.09290304","㎡",["ft2","ft²","sqft","제곱피트","평방피트"]),
        unit("mL",.volume,"0.001","L",["ml","밀리리터","cc","시시"]), unit("L",.volume,"1","gal",["l","리터"]),
        unit("gal",.volume,"3.785411784","L",["gal","갤런","gallon","gallons"]),
        unit("℃",.heat,"1","℉",["c","℃","°c","섭씨"]), unit("℉",.heat,"0.555555555555555555555555555555555556","℃",["f","℉","°f","화씨"],shift:"-32"),
        unit("K",.heat,"1","℃",["k","켈빈","kelvin"],shift:"-273.15"),
        unit("B",.data,"1","KB",["b","바이트","byte","bytes"]), unit("KB",.data,"1024","MB",["kb","킬로바이트"]),
        unit("MB",.data,"1048576","GB",["mb","메가바이트","메가"]), unit("GB",.data,"1073741824","MB",["gb","기가바이트","기가"]),
        unit("TB",.data,"1099511627776","GB",["tb","테라바이트","테라"]),
        unit("km/h",.speed,"0.277777777777777777777777777777777778","mph",["km/h","kph","시속"]), unit("mph",.speed,"0.44704","km/h",["mph"]),
        unit("m/s",.speed,"1","km/h",["m/s","초속"]), unit("kn",.speed,"0.514444444444444444444444444444444444","km/h",["kn","knot","knots","노트"]),
        // Times name no other unit by themselves: 3분 is too often just three minutes.
        unit("초",.time,"1",nil,["초","s","sec","secs","second","seconds"]), unit("분",.time,"60",nil,["분","min","mins","minute","minutes"]),
        unit("시간",.time,"3600",nil,["시간","h","hr","hrs","hour","hours"]), unit("일",.time,"86400",nil,["일","d","day","days"]),
        unit("주",.time,"604800",nil,["주","week","weeks"]),
    ]
    private static let named: [String:Unit] = Dictionary(all.flatMap { unit in unit.names.map { ($0,unit) } },uniquingKeysWith:{ first,_ in first })
    private static let shown: [String:Unit] = Dictionary(all.map { ($0.show,$0) },uniquingKeysWith:{ first,_ in first })
    private static let figures = Set("0123456789.,+-*/()^%×÷−십백천만억조")
    private static let joins: Set<String> = ["in","to","as","→","->","=","몇","은","는","를","을"]

    /// The unit a word names, and the word without what follows it: 평은, 마일로.
    private static func unit(_ word: String) -> (Unit,String)? {
        if let unit = named[word] { return (unit,word) }
        for particle in ["으로","에서","로","를","을","은","는","이","가"] where word.hasSuffix(particle) {
            let bare = String(word.dropLast(particle.count))
            if let unit = named[bare] { return (unit,bare) }
        }
        return nil
    }
    static func convert(_ amount: Decimal, _ from: Unit, _ to: Unit) -> Decimal { (amount+from.shift)*from.size/to.size - to.shift }
    /// As many places as say something: 105.79, 3.2808, 0.000001.
    static func round(_ value: Decimal) -> Decimal {
        var from = value, to = Decimal()
        NSDecimalRound(&to,&from,value.magnitude >= 100 ? 2 : value.magnitude >= 1 ? 4 : 8,.plain)
        return to
    }
    /// The amount, its unit and the unit asked for, or nil when the text is something else.
    static func read(_ text: String) -> (Decimal,Unit,Unit)? {
        let letters = Array(text.trimmingCharacters(in:.whitespaces))
        guard letters.count <= 200, let end = letters.firstIndex(where:{ !figures.contains($0) && !$0.isWhitespace }), end > 0 else { return nil }
        let head = String(letters[..<end]).trimmingCharacters(in:.whitespaces)
        var words = String(letters[end...]).lowercased().split(whereSeparator:\.isWhitespace).map(String.init)
        guard let amount = Calc.value(head) ?? plain(head), let (from,typed) = unit(words.removeFirst()) else { return nil }
        guard let last = words.popLast() else {
            // A single letter is too little to go by: 4k is a screen and 5g a network.
            guard typed.count > 1 || typed.unicodeScalars.allSatisfy({ $0.value > 127 }), let other = from.other.flatMap({ shown[$0] }) else { return nil }
            return (amount,from,other)
        }
        guard let (to,_) = unit(last), to.kind == from.kind, to.show != from.show, words.allSatisfy(joins.contains) else { return nil }
        return (amount,from,to)
    }
    private static func plain(_ text: String) -> Decimal? {
        guard text.range(of:#"^-?\d[\d,]*(\.\d+)?$"#,options:.regularExpression) != nil else { return nil }
        return Decimal(string:text.replacingOccurrences(of:",",with:""),locale:Locale(identifier:"en_US_POSIX"))
    }
    static func entry(_ text: String) -> Entry? {
        guard let (amount,from,to) = read(text) else { return nil }
        let value = round(convert(amount,from,to))
        return Entry(id:"sum",kind:.sum,title:Calc.show(value) + " " + to.label,detail:Calc.show(amount) + " " + from.label,
                     icon:.symbol("arrow.left.arrow.right"),action:.copy(Calc.show(value,grouped:false)))
    }
}
