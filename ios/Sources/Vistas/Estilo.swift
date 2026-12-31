import SwiftUI

/// Tokens «washi», los mismos de la pestaña Japonés (JpUtil): papel crema, tinta sumi, bermellón para la acción,
/// oro para metas y matcha para aciertos. Lienzo «Kana · rediseño washi» en Claude Design.
extension Color {
    init(claro: UInt32, oscuro: UInt32) {
        func ui(_ hex: UInt32) -> UIColor {
            UIColor(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                    blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? ui(oscuro) : ui(claro) })
    }

    static let papel = Color.jpPapel
    static let papel2 = Color.jpPapel2
    static let tinta = Color.jpTinta
    static let tintaSuave = Color.jpTintaSuave
    static let linea = Color.jpBorde
    /// Matcha para aciertos y lo dominado (más oscuro que jpMatcha para que como texto pase 4,5:1).
    static let verde = Color(claro: 0x4F7A3C, oscuro: 0x8DBA72)
    static let verdeFondo = Color(claro: 0xE4EDDC, oscuro: 0x22301B)
    /// Texto sobre verdeFondo (4,5:1 en los dos temas).
    static let verdeTinta = Color(claro: 0x3F6630, oscuro: 0xB5D9A0)
    /// Bermellón: la acción principal, la meta del día y el progreso.
    static let shu = Color.jpShu
    static let oro = Color.jpOro
    /// Superficie elevada de los bloques (papel de tarjeta).
    static let superficie = Color.jpTarjeta
    /// Fondo de fichas, pistas de progreso y anillos.
    static let chip = Color.jpPapel2
    static let sombra = Color(claro: 0x221C18, oscuro: 0x000000).opacity(0.08)
    static let rojo = Color(claro: 0xB03A26, oscuro: 0xF08A73)
    static let rojoFondo = Color(claro: 0xFBE9E4, oscuro: 0x40201A)
}

extension Font {
    /// Mincho para el kana: trazo de pincel, se distingue mejor シ/ツ y ソ/ン que en gótica.
    static func kana(_ tamano: CGFloat, relativeTo estilo: Font.TextStyle = .largeTitle) -> Font {
        .custom("HiraMinProN-W6", size: tamano, relativeTo: estilo)
    }
    static let etiqueta = Font.system(.caption, design: .monospaced).weight(.semibold)
}

/// Encabezado de sección («MODO», «ERRORES»).
struct Seccion<Contenido: View>: View {
    let numero: String
    let titulo: String
    @ViewBuilder let contenido: Contenido

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Washi: título de sección en mincho, como en Japonés (el número queda solo como parámetro).
            Text(titulo).font(.mincho(20, relativeTo: .title3)).foregroundStyle(Color.tinta)
                .padding(.leading, 4)
                .accessibilityAddTraits(.isHeader)  // VoiceOver salta de sección en sección
            contenido
        }
    }
}

/// Coloca subvistas en filas que se parten al llegar al borde (palabras de kana, chips de filas).
struct FlujoLayout: Layout {
    var espacio: CGFloat = 8
    var espacioFila: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let filas = acomodar(ancho: proposal.width ?? .infinity, subviews)
        let alto = filas.map(\.alto).reduce(0, +) + espacioFila * CGFloat(max(filas.count - 1, 0))
        return CGSize(width: proposal.width ?? filas.map(\.ancho).max() ?? 0, height: alto)
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        var y = bounds.minY
        for fila in acomodar(ancho: bounds.width, subviews) {
            var x = bounds.minX
            for i in fila.indices {
                var tamano = subviews[i].sizeThatFits(.unspecified)
                // Una subvista más ancha que el contenedor se ajusta a él en vez de salirse.
                tamano.width = min(tamano.width, bounds.width)
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(tamano))
                x += tamano.width + espacio
            }
            y += fila.alto + espacioFila
        }
    }

    private struct Fila { var indices: [Int] = []; var ancho: CGFloat = 0; var alto: CGFloat = 0 }

    private func acomodar(ancho: CGFloat, _ subviews: Subviews) -> [Fila] {
        var filas: [Fila] = [Fila()]
        for (i, subvista) in subviews.enumerated() {
            let tamano = subvista.sizeThatFits(.unspecified)
            let necesario = filas[filas.count - 1].indices.isEmpty ? tamano.width : filas[filas.count - 1].ancho + espacio + tamano.width
            if necesario > ancho, !filas[filas.count - 1].indices.isEmpty {
                filas.append(Fila())
            }
            let ultima = filas.count - 1
            filas[ultima].ancho = filas[ultima].indices.isEmpty ? tamano.width : filas[ultima].ancho + espacio + tamano.width
            filas[ultima].alto = max(filas[ultima].alto, tamano.height)
            filas[ultima].indices.append(i)
        }
        return filas
    }
}

/// Selector segmentado con el estilo de la app.
struct Segmentado<Valor: Hashable>: View {
    let opciones: [(Valor, String)]
    @Binding var seleccion: Valor
    var identificador = ""

    var body: some View {
        Picker("", selection: $seleccion) {
            ForEach(opciones, id: \.0) { Text($0.1).tag($0.0) }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier(identificador)
    }
}

extension View {
    /// Campo para escribir romaji: sin autocorrección ni mayúscula inicial (modo de fallo 54).
    func campoRomaji() -> some View {
        textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .keyboardType(.asciiCapable)
    }

    func tarjetaFondo() -> some View { bloque(relleno: 20) }

    /// Bloque blanco elevado: radio 22, sombra suave (en oscuro, un filo en vez de sombra).
    func bloque(relleno: CGFloat = 20, radio: CGFloat = 22) -> some View {
        padding(relleno)
            // La sombra solo en el fondo: aplicada a todo el bloque, también la proyectaban el kana y los textos.
            .background {
                RoundedRectangle(cornerRadius: radio, style: .continuous).fill(Color.superficie)
                    .shadow(color: Color.sombra, radius: 18, y: 10)
            }
            .overlay(RoundedRectangle(cornerRadius: radio, style: .continuous).strokeBorder(Color.linea.opacity(0.6), lineWidth: 0.5))
    }
}

/// Cabecera de cada pestaña: título en kanji con su nombre en español, como los bloques de Japonés (復習 Repaso).
/// Con `ilustracion`, lleva de fondo el Fuji de Deepy (anclado arriba para que no se corte la cima).
struct CabeceraKanji: View {
    let kanji: String
    let titulo: String
    let subtitulo: String
    var ilustracion = false

    var body: some View {
        HStack(alignment: .bottom, spacing: 12) {
            Text(kanji).font(.mincho(46, relativeTo: .largeTitle)).foregroundStyle(Color.tinta)
            VStack(alignment: .leading, spacing: 2) {
                Text(titulo).font(.headline).foregroundStyle(Color.tinta)
                Text(subtitulo).font(.subheadline).foregroundStyle(Color.tintaSuave)
            }
            .padding(.bottom, 5)
            Spacer(minLength: 0)
        }
        .padding(ilustracion ? 18 : 4)
        .frame(maxWidth: .infinity, minHeight: ilustracion ? 170 : nil, alignment: .bottomLeading)
        .background {
            if ilustracion {
                JpImagen(ruta: "/japones/hero.webp", alineacion: .top) { Color.chip }
                    .overlay(LinearGradient(colors: [Color.papel.opacity(0.97), Color.papel.opacity(0.6), .clear], startPoint: .bottom, endPoint: .top))
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.linea))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("cabecera-\(titulo)")
    }
}

func segundos(_ ms: Int) -> String { String(format: "%.1f s", Double(ms) / 1000) }
