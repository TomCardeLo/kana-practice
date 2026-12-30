import SwiftUI

/// Comparación de respuestas en japonés (igual que components/japones/cliente.ts de la web) y trazos de KanjiVG.
enum JpTexto {
    // Sin «'»: separa ん de la vocal siguiente en romaji (kin'youbi = きんようび), como en la web.
    private static let puntuacion = CharacterSet(charactersIn: " \u{3000}。、．，,.!！?？「」『』・…:：;；\"()（）\n\t")
    private static let vocales: [Character: String] = ["a": "あ", "i": "い", "u": "う", "e": "え", "o": "お"]

    /// Sin puntuación ni espacios; romaji y katakana a hiragana; «ー» como vocal larga (スーパー = すうぱあ = su-pa-).
    static func normalizar(_ texto: String) -> String {
        let limpio = String(String.UnicodeScalarView(
            texto.precomposedStringWithCompatibilityMapping.lowercased().unicodeScalars.filter { !puntuacion.contains($0) }
        )).replacingOccurrences(of: "-", with: "ー")
        let hiragana = Romaji.deKatakanaAHiragana(Romaji.aHiragana(limpio))
        var salida = ""
        for c in hiragana {
            if c == "ー", let previo = salida.last, let vocal = Romaji.aRomaji(String(previo)).last, let kana = vocales[vocal] {
                salida += kana
            } else {
                salida.append(c)
            }
        }
        return salida
    }

    static func coincide(_ respuesta: String, _ aceptadas: [String]) -> Bool {
        let r = normalizar(respuesta)
        return !r.isEmpty && aceptadas.contains { normalizar($0) == r }
    }

    /// Parecido de 0 a 1 (Levenshtein sobre lo normalizado), para el shadowing.
    static func parecido(_ a: String, _ b: String) -> Double {
        let x = Array(normalizar(a)), y = Array(normalizar(b))
        if x.isEmpty && y.isEmpty { return 1 }
        if x.isEmpty || y.isEmpty { return 0 }
        var fila = Array(0 ... y.count)
        for i in 1 ... x.count {
            var previo = fila[0]
            fila[0] = i
            for j in 1 ... y.count {
                let actual = fila[j]
                fila[j] = min(fila[j] + 1, fila[j - 1] + 1, previo + (x[i - 1] == y[j - 1] ? 0 : 1))
                previo = actual
            }
        }
        return 1 - Double(fila[y.count]) / Double(max(x.count, y.count))
    }
}

extension JpTexto {
    private static let pequenas: Set<Character> = ["ゃ", "ゅ", "ょ", "ぁ", "ぃ", "ぅ", "ぇ", "ぉ"]

    /// Kana → romaji Hepburn (きって → kitte, スーパー → suupaa); lo que no es kana queda igual.
    static func aRomaji(_ texto: String) -> String {
        let letras = Array(Romaji.deKatakanaAHiragana(texto))
        var salida = "", doblar = false
        var i = 0
        while i < letras.count {
            let c = letras[i]
            if c == "っ" { doblar = true; i += 1; continue }
            if c == "ー" { if let v = salida.last, "aeiou".contains(v) { salida.append(v) }; i += 1; continue }
            var unidad = String(c)
            if i + 1 < letras.count, pequenas.contains(letras[i + 1]) { unidad.append(letras[i + 1]); i += 1 }
            var romaji = Romaji.aRomaji(unidad)
            if romaji == unidad, unidad.count == 2 { romaji = Romaji.aRomaji(String(c)) + Romaji.aRomaji(String(unidad.last!)) }
            if doblar, let primera = romaji.first, primera.isLetter, !"aeiou".contains(primera) {
                romaji = (romaji.hasPrefix("ch") ? "t" : String(primera)) + romaji
            }
            doblar = false
            switch c {
            case "。": salida += ". "
            case "、": salida += ", "
            case "？": salida += "? "
            case "！": salida += "! "
            case "「", "」": break
            default: salida += romaji
            }
            i += 1
        }
        return salida.trimmingCharacters(in: .whitespaces)
    }
}

/// Cómo se muestran preguntas y opciones: en kana por defecto (refuerza la lectura), en romaji o en español.
enum JpModoAyuda: String, CaseIterable, Identifiable {
    case kana, romaji, es
    static let clave = "jp.modoAyuda"
    var id: String { rawValue }
    var etiqueta: String { switch self { case .kana: "かな"; case .romaji: "Romaji"; case .es: "Español" } }

    func texto(kana: String, es: String) -> String {
        switch self {
        case .kana: kana
        case .romaji: JpTexto.aRomaji(kana)
        case .es: es
        }
    }
}

/// Selector siempre visible del modo de ayuda (se recuerda en el equipo).
struct JpSelectorAyuda: View {
    @AppStorage(JpModoAyuda.clave) private var modo = JpModoAyuda.kana.rawValue
    var body: some View {
        Picker("Idioma de las opciones", selection: $modo) {
            ForEach(JpModoAyuda.allCases) { Text($0.etiqueta).tag($0.rawValue) }
        }
        .pickerStyle(.segmented)
        .frame(maxWidth: 240)
        .accessibilityIdentifier("jp-selector-ayuda")
    }
}

/// Trazado SVG de KanjiVG (M, C, S, L, Z y sus relativas) → Path en un recuadro de 109 × 109.
enum JpTrazo {
    static func camino(_ d: String) -> Path {
        var path = Path()
        let fichas = tokenizar(d)
        var i = 0, cmd: Character = "M"
        var p = CGPoint.zero, control = CGPoint.zero
        func num() -> CGFloat { defer { i += 1 }; return CGFloat(Double(fichas[i]) ?? 0) }
        while i < fichas.count {
            if let c = fichas[i].first, c.isLetter { cmd = c; i += 1; continue }
            let rel = cmd.isLowercase
            let o = rel ? p : .zero
            switch cmd.uppercased() {
            case "M":
                p = CGPoint(x: o.x + num(), y: o.y + num()); path.move(to: p); control = p
                cmd = rel ? "l" : "L"
            case "L":
                p = CGPoint(x: o.x + num(), y: o.y + num()); path.addLine(to: p); control = p
            case "C":
                let c1 = CGPoint(x: o.x + num(), y: o.y + num()), c2 = CGPoint(x: o.x + num(), y: o.y + num())
                p = CGPoint(x: o.x + num(), y: o.y + num()); path.addCurve(to: p, control1: c1, control2: c2); control = c2
            case "S":
                let c1 = CGPoint(x: 2 * p.x - control.x, y: 2 * p.y - control.y)
                let c2 = CGPoint(x: o.x + num(), y: o.y + num())
                p = CGPoint(x: o.x + num(), y: o.y + num()); path.addCurve(to: p, control1: c1, control2: c2); control = c2
            default:
                i += 1  // Z u otro: KanjiVG no usa más
            }
        }
        return path
    }

    private static func tokenizar(_ d: String) -> [String] {
        var fichas: [String] = [], actual = ""
        func cerrar() { if !actual.isEmpty { fichas.append(actual); actual = "" } }
        for c in d {
            if c.isLetter && c != "e" { cerrar(); fichas.append(String(c)) }
            else if c == "-" && !actual.isEmpty && actual.last != "e" { cerrar(); actual = "-" }
            else if c == "," || c == " " { cerrar() }
            else if c == "." && actual.contains(".") { cerrar(); actual = "." }
            else { actual.append(c) }
        }
        cerrar()
        return fichas
    }
}

/// Paleta del curso (washi, sumi, bermellón, oro), con variante oscura.
extension Color {
    static let jpPapel = Color(claro: 0xF6F0E4, oscuro: 0x1C1814)
    static let jpPapel2 = Color(claro: 0xEFE6D3, oscuro: 0x2A241D)
    static let jpTarjeta = Color(claro: 0xFFFCF5, oscuro: 0x26201A)
    static let jpTinta = Color(claro: 0x221C18, oscuro: 0xF3EADB)
    static let jpTintaSuave = Color(claro: 0x6F6458, oscuro: 0xB5A894)
    static let jpShu = Color(claro: 0xC8402B, oscuro: 0xE5674F)
    static let jpOro = Color(claro: 0xC99A2E, oscuro: 0xE0B44A)
    static let jpMatcha = Color(claro: 0x5F8A4A, oscuro: 0x8DBA72)
    static let jpAi = Color(claro: 0x2C3E6B, oscuro: 0x9AB0E0)
    static let jpBorde = Color(claro: 0xE0D4BD, oscuro: 0x3D352B)
}

extension Font {
    static func mincho(_ tamano: CGFloat, relativeTo estilo: Font.TextStyle = .body) -> Font {
        .custom("HiraMinProN-W6", size: tamano, relativeTo: estilo)
    }
}
