import SwiftUI

/// Tarjeta de papel del curso.
struct JpTarjeta<Contenido: View>: View {
    var relleno: CGFloat = 18
    @ViewBuilder let contenido: Contenido
    var body: some View {
        contenido
            .padding(relleno)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {  // sombra solo del papel, no de los textos
                RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.jpTarjeta)
                    .shadow(color: Color.jpTinta.opacity(0.08), radius: 10, y: 6)
            }
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.jpBorde))
    }
}

/// Botón principal (tinta) o de acento (bermellón), con la sombra «hundida» de la web.
struct JpBoton: ButtonStyle {
    var acento = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .padding(.vertical, 12).padding(.horizontal, 20)
            .foregroundStyle(acento ? Color.white : Color.jpPapel)
            // La sombra solo en la cápsula: aplicada al botón entero, también la proyectaba el texto (letra doble).
            .background {
                Capsule().fill(acento ? Color.jpShu : Color.jpTinta)
                    .shadow(color: (acento ? Color.jpShu : .black).opacity(0.5), radius: 0, y: configuration.isPressed ? 1 : 3)
            }
            .offset(y: configuration.isPressed ? 2 : 0)
    }
}

struct JpBotonSuave: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .padding(.vertical, 9).padding(.horizontal, 14)
            .foregroundStyle(Color.jpTinta)
            .background(Color.jpTarjeta, in: Capsule())
            .overlay(Capsule().stroke(Color.jpBorde))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// Opción de respuesta: neutra, bien (matcha) o mal (bermellón).
struct JpOpcion: View {
    enum Estado { case neutra, bien, mal }
    let texto: String
    var estado: Estado = .neutra
    var japones = false
    let accion: () -> Void
    var body: some View {
        Button(action: accion) {
            Text(texto)
                .font(japones ? .mincho(20) : .body)
                .frame(maxWidth: .infinity, alignment: japones ? .center : .leading)
                .padding(14)
                .foregroundStyle(Color.jpTinta)
                .background(fondo, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(borde, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }
    private var fondo: Color {
        switch estado { case .neutra: .jpTarjeta; case .bien: .jpMatcha.opacity(0.15); case .mal: .jpShu.opacity(0.12) }
    }
    private var borde: Color {
        switch estado { case .neutra: .jpBorde; case .bien: .jpMatcha; case .mal: .jpShu }
    }
}

/// Botón de audio (normal y lento).
struct JpBotonAudio: View {
    let texto: String
    var compacto = false
    @Environment(Sincronizador.self) private var sync
    var body: some View {
        HStack(spacing: 6) {
            boton("speaker.wave.2.fill", velocidad: 1, oscuro: true).accessibilityIdentifier("jp-audio")
            boton("tortoise.fill", velocidad: 0.7, oscuro: false).accessibilityLabel("Escuchar despacio")
        }
    }
    private func boton(_ icono: String, velocidad: Float, oscuro: Bool) -> some View {
        Button {
            Task { await JpReproductor.compartido.reproducir(texto, velocidad: velocidad, con: sync) }
        } label: {
            Image(systemName: icono)
                .font(compacto ? .footnote : .body)
                .frame(width: compacto ? 34 : 44, height: compacto ? 34 : 44)
                .foregroundStyle(oscuro ? Color.jpPapel : Color.jpTinta)
                .background(oscuro ? Color.jpTinta : Color.jpTarjeta, in: Circle())
                .overlay(Circle().stroke(Color.jpBorde, lineWidth: oscuro ? 0 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(velocidad == 1 ? "Escuchar" : "Escuchar despacio")
    }
}

/// Kanji graduales: una palabra o frase se escribe con kanji solo cuando ya se estudiaron todos sus kanji (sus
/// tarjetas de repaso); antes se muestra en kana. El cliente fija la lista al cargar el estado.
/// ponytail: todo o nada por frase (sin separar palabras); una frase con un kanji nuevo sale entera en kana.
@MainActor
enum JpKanji {
    static var conocidos: Set<String> = []
    static func escrito(_ ja: String, _ kana: String) -> String {
        ja.unicodeScalars.allSatisfy { !$0.properties.isIdeographic || conocidos.contains(String($0)) } ? ja : kana
    }
    /// La forma que no se muestra en grande (en kana, la de kanji va en pequeño para irla reconociendo).
    static func otra(_ ja: String, _ kana: String) -> String { escrito(ja, kana) == ja ? kana : ja }
}

/// Frase con lectura y traducción opcionales.
struct JpFrase: View {
    let ja: String
    let kana: String
    let es: String
    var verKana = true
    var verEs = true
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(JpKanji.escrito(ja, kana)).font(.mincho(21, relativeTo: .title3)).accessibilityIdentifier("jp-frase-principal")
            if verKana, kana != ja { Text(JpKanji.otra(ja, kana)).font(.subheadline).foregroundStyle(Color.jpTintaSuave) }
            if verEs { Text(es).font(.subheadline.italic()).foregroundStyle(Color.jpAi) }
        }
    }
}

/// Error visible con botón para cerrarlo.
struct JpAviso: View {
    let texto: String
    var tono: Color = .jpShu
    let cerrar: () -> Void
    var body: some View {
        HStack(alignment: .top) {
            Text(texto).font(.footnote)
            Spacer()
            Button("Cerrar", action: cerrar).font(.footnote.bold())
        }
        .padding(10)
        .foregroundStyle(Color.jpTinta)
        .background(tono.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(tono.opacity(0.6)))
        .accessibilityElement(children: .contain).accessibilityIdentifier("jp-error")
    }
}

/// Fin de un bloque.
struct JpFinBloque: View {
    let titulo: String
    let detalle: String
    let seguir: () -> Void
    var body: some View {
        JpTarjeta(relleno: 28) {
            VStack(spacing: 12) {
                Text("🎉").font(.system(size: 54))
                Text(titulo).font(.mincho(24, relativeTo: .title2))
                Text(detalle).font(.subheadline).foregroundStyle(Color.jpTintaSuave).multilineTextAlignment(.center)
                Button("Siguiente bloque →", action: seguir).buttonStyle(JpBoton()).accessibilityIdentifier("jp-siguiente-bloque")
            }
            .frame(maxWidth: .infinity)
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("jp-bloque-fin")
    }
}

/// Barra de progreso fina.
struct JpBarra: View {
    let progreso: Double
    var color: Color = .jpShu
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.jpPapel2)
                Capsule().fill(color).frame(width: g.size.width * min(1, max(0, progreso)))
            }
        }
        .frame(height: 6)
        .animation(.easeOut, value: progreso)
    }
}

/// Imagen del curso servida por Deepy (ilustraciones generadas con agy). Si falla, se ve el respaldo.
struct JpImagen<Respaldo: View>: View {
    let ruta: String
    var alineacion: Alignment = .center
    @ViewBuilder let respaldo: Respaldo
    @Environment(Sincronizador.self) private var sync
    var body: some View {
        AsyncImage(url: sync.urlPublica(ruta)) { fase in
            if let imagen = fase.image { imagen.resizable().scaledToFill() } else { respaldo }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alineacion)
        .clipped()
    }
}
