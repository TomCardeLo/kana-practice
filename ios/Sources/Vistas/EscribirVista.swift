import PencilKit
import SwiftData
import SwiftUI

/// Escribir a mano: sale un kana en romaji, se escribe en la cuadrícula (dedo o Apple Pencil) y se revisa trazo a trazo
/// contra su plantilla de KanjiVG: número, orden, dirección y forma de cada trazo (modos de fallo 113–123).
/// No guarda intentos: por decisión del usuario (2026-11-24), escribir no cuenta para la racha, la meta ni el
/// progreso hasta que lo pida (119). El servidor ya acepta el ejercicio «escritura» para cuando se active.
struct EscribirVista: View {
    @State private var silabario = Silabario.hiragana
    /// En orden: あいうえお… ん, luego los de dakuten, y vuelta a empezar (124). Se recuerda entre sesiones (125).
    @AppStorage("escribir-en-orden") private var enOrden = false
    @State private var cola: [Tarjeta] = []
    @State private var actual: Tarjeta?
    @State private var dibujo = PKDrawing()
    @State private var veredicto: Trazos.Veredicto?

    /// Sin plantillas no se puede revisar nada: se dice en pantalla, no se finge (sin fallbacks silenciosos).
    private static let plantillas: Result<[String: [Trazos.Trazo]], Error> = Result {
        guard let url = Bundle.main.url(forResource: "trazos-kana", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try Trazos.cargar(Data(contentsOf: url))
    }

    var body: some View {
        NavigationStack {
            // Sin ScrollView: un desplazamiento le robaría el trazo al lienzo (modo de fallo 121).
            VStack(spacing: 16) {
                Segmentado(opciones: Silabario.allCases.map { ($0, $0.nombre) }, seleccion: $silabario,
                           identificador: "escribir-silabario")
                HStack(spacing: 12) {
                    Segmentado(opciones: [(false, "Aleatorio"), (true, "En orden")], seleccion: $enOrden,
                               identificador: "escribir-orden")
                    if enOrden {  // 127
                        Button("Empezar de nuevo", systemImage: "arrow.counterclockwise") { empezarDeNuevo() }
                            .labelStyle(.iconOnly).font(.headline).foregroundStyle(Color.tinta)
                            .accessibilityIdentifier("btn-empezar-de-nuevo")
                    }
                }
                switch Self.plantillas {
                case let .failure(error):
                    Text("No se pudieron cargar las plantillas de trazos: \(error.localizedDescription)")
                        .foregroundStyle(Color.rojo).accessibilityIdentifier("escribir-error")
                    Spacer()
                case let .success(plantillas):
                    if let actual, let plantilla = plantillas[actual.kana] {
                        ejercicio(actual, plantilla)
                    } else if let actual {
                        Text("Falta la plantilla de \(actual.kana).").foregroundStyle(Color.rojo)  // 118
                        Button("Siguiente") { siguiente() }.buttonStyle(EstiloPrincipal())
                        Spacer()
                    }
                }
            }
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
            .padding(20)
            .background(Color.papel)
            .navigationTitle("書く · Escribir")
            .navigationBarTitleDisplayMode(.inline)  // sin cabecera grande: el lienzo necesita la altura
        }
        .onAppear { if actual == nil { arrancar() } }
        // Solo si cambió de verdad respecto del kana en pantalla: al fijar el primero (E2E) no se sortea otro.
        .onChange(of: silabario) { _, nuevo in
            guard actual?.silabario != nuevo else { return }
            cola = []
            siguiente()
        }
        .onChange(of: enOrden) { empezarDeNuevo() }
    }

    private func ejercicio(_ tarjeta: Tarjeta, _ plantilla: [Trazos.Trazo]) -> some View {
        VStack(spacing: 16) {
            VStack(spacing: 2) {
                Text("Escribe").font(.subheadline.weight(.bold)).foregroundStyle(Color.tintaSuave)
                Text(tarjeta.romaji).font(.system(size: 44, weight: .black, design: .monospaced))
                Text(tarjeta.silabario.nombre.lowercased()).font(.subheadline.weight(.bold)).foregroundStyle(Color.tintaSuave)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("escribir-consigna")

            ZStack {
                Cuadricula()
                LienzoKana(dibujo: $dibujo, activo: veredicto == nil)
                // Encima de la tinta y translúcida: con el mismo grosor, debajo quedaba tapada con sus números.
                if let veredicto {
                    Modelo(plantilla: plantilla, fallo: veredicto.trazoFallido)
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .bloque(relleno: 0)

            // Espacio fijo para el resultado: si la cuadrícula se achicara al revisar, la tinta (en puntos absolutos)
            // quedaría corrida respecto del modelo.
            Group {
                if let veredicto { resultado(veredicto, tarjeta) } else { Color.clear }
            }
            .frame(height: Self.altoResultado)
            botones(plantilla)
        }
    }

    private static let altoResultado: CGFloat = 72

    private func resultado(_ v: Trazos.Veredicto, _ tarjeta: Tarjeta) -> some View {
        HStack(spacing: 12) {
            Text(tarjeta.kana).font(.kana(40))
            Text(v.mensaje(tarjeta.kana)).font(.headline).lineLimit(2).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: v == .bien ? "checkmark" : "xmark").font(.headline.weight(.heavy)).accessibilityHidden(true)
        }
        .foregroundStyle(v == .bien ? Color.verdeTinta : Color.rojo)
        .padding(.horizontal, 16)
        .frame(maxHeight: .infinity)
        .background(v == .bien ? Color.verdeFondo : Color.rojoFondo, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityValue(v == .bien ? "correcto" : "incorrecto")
        .accessibilityIdentifier("escribir-resultado")
    }

    @ViewBuilder
    private func botones(_ plantilla: [Trazos.Trazo]) -> some View {
        if let veredicto {
            HStack(spacing: 12) {
                if veredicto != .bien {
                    Button("Reintentar") { limpiar() }.buttonStyle(EstiloSecundario())
                        .accessibilityIdentifier("btn-reintentar")
                }
                // En orden no se avanza hasta escribirlo bien (126).
                if veredicto == .bien || !enOrden {
                    Button("Siguiente") { siguiente() }.buttonStyle(EstiloPrincipal())
                        .accessibilityIdentifier("btn-siguiente")
                }
            }
        } else {
            HStack(spacing: 12) {
                // Solo icono: con texto, «Deshacer» se partía en dos líneas en el iPhone.
                Button("Deshacer", systemImage: "arrow.uturn.backward") { dibujo.strokes.removeLast() }
                    .labelStyle(.iconOnly).buttonStyle(EstiloSecundario()).accessibilityIdentifier("btn-deshacer")
                Button("Borrar", systemImage: "trash") { dibujo = PKDrawing() }
                    .labelStyle(.iconOnly).buttonStyle(EstiloSecundario()).accessibilityIdentifier("btn-borrar")
                // Sin nada dibujado no hay nada que revisar ni que registrar (modo de fallo 117).
                Button("Comprobar") { comprobar(plantilla) }.buttonStyle(EstiloPrincipal())
                    .accessibilityIdentifier("btn-comprobar")
            }
            .disabled(dibujo.strokes.isEmpty)
        }
    }

    // MARK: Lógica

    private func arrancar() {
        // E2E: `-uitest-escribir エ` fija el primer kana.
        let argumentos = ProcessInfo.processInfo.arguments
        if let i = argumentos.firstIndex(of: "-uitest-escribir"), i + 1 < argumentos.count,
           let fijo = Silabario.allCases.flatMap(Self.mazo).first(where: { $0.kana == argumentos[i + 1] }) {
            silabario = fijo.silabario
            mostrar(fijo)
            // En orden se sigue desde el kana fijado (el E2E lo usa para llegar a エ sin escribir ア, イ, ウ).
            if enOrden { cola = Array(Self.mazo(silabario).reversed().prefix(while: { $0 != fijo })) }
        } else {
            siguiente()
        }
    }

    /// Kana sueltos (básicos y con dakuten): las combinaciones como きゃ no se escriben aquí.
    private static func mazo(_ s: Silabario) -> [Tarjeta] { Kana.mazo(s, .todos).filter { $0.kana.count == 1 } }

    private func siguiente() {
        // Se saca del final: en orden, el mazo va al revés para que salga primero あ/ア.
        if cola.isEmpty { cola = enOrden ? Self.mazo(silabario).reversed() : Self.mazo(silabario).shuffled() }
        mostrar(cola.removeLast())
    }

    private func empezarDeNuevo() {
        cola = []
        siguiente()
    }

    private func mostrar(_ tarjeta: Tarjeta) {
        actual = tarjeta
        limpiar()
    }

    private func limpiar() {
        dibujo = PKDrawing()
        veredicto = nil
    }

    private func comprobar(_ plantilla: [Trazos.Trazo]) {
        guard veredicto == nil, !dibujo.strokes.isEmpty else { return }
        let trazos = dibujo.strokes.map { s in
            s.path.interpolatedPoints(by: .distance(2)).map {
                let p = $0.location.applying(s.transform)
                return Trazos.Punto(Double(p.x), Double(p.y))
            }
        }
        let v = Trazos.revisar(trazos, contra: plantilla)
        withAnimation(.easeOut(duration: 0.2)) { veredicto = v }
        Efectos.compartidos.reproducir(v == .bien ? .acierto(combo: 0) : .error)
    }
}

extension Trazos.Veredicto {
    var trazoFallido: Int? {
        switch self {
        case .bien, .cantidad: nil
        case let .orden(n), let .alReves(n), let .forma(n): n
        }
    }

    func mensaje(_ kana: String) -> String {
        switch self {
        case .bien: "¡Bien escrito!"
        case let .cantidad(esperados, dibujados):
            "\(kana) lleva \(esperados) \(esperados == 1 ? "trazo" : "trazos"); dibujaste \(dibujados)."
        case let .orden(n): "El trazo \(n) va en otro orden."
        case let .alReves(n): "El trazo \(n) va en la otra dirección."
        case let .forma(n): "El trazo \(n) no tiene la forma correcta."
        }
    }
}

/// Cuadrícula de práctica: cruz punteada al centro, como el papel de 練習.
private struct Cuadricula: View {
    var body: some View {
        Canvas { ctx, size in
            var cruz = Path()
            cruz.move(to: CGPoint(x: size.width / 2, y: 0)); cruz.addLine(to: CGPoint(x: size.width / 2, y: size.height))
            cruz.move(to: CGPoint(x: 0, y: size.height / 2)); cruz.addLine(to: CGPoint(x: size.width, y: size.height / 2))
            ctx.stroke(cruz, with: .color(.linea), style: StrokeStyle(lineWidth: 1.5, dash: [8, 6]))
        }
        .accessibilityHidden(true)
    }
}

/// El kana correcto sobre la cuadrícula tras revisar: trazos numerados en orden y el que falló en rojo.
private struct Modelo: View {
    let plantilla: [Trazos.Trazo]
    let fallo: Int?
    /// Lado del recuadro de KanjiVG.
    private static let lado = 109.0
    /// El mismo de la tinta: el trazo propio y la muestra se comparan a simple vista.
    static let grosor: CGFloat = 14

    var body: some View {
        GeometryReader { geo in
            let f = geo.size.width / Self.lado
            ZStack(alignment: .topLeading) {
                ForEach(plantilla.indices, id: \.self) { i in
                    let puntos = plantilla[i].map { CGPoint(x: $0.x * f, y: $0.y * f) }
                    Path { $0.addLines(puntos) }
                        .stroke(i + 1 == fallo ? Color.rojo.opacity(0.6) : Color.verde.opacity(0.45),
                                style: StrokeStyle(lineWidth: Self.grosor, lineCap: .round, lineJoin: .round))
                    if let p = puntos.first {
                        Text("\(i + 1)").font(.caption.weight(.black)).foregroundStyle(Color.papel)
                            .frame(width: 22, height: 22)
                            .background(i + 1 == fallo ? Color.rojo : Color.verde, in: Circle())
                            .position(p)
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Lienzo de PencilKit: dedo o Apple Pencil (modo de fallo 121), sin desplazamiento ni regla.
private struct LienzoKana: UIViewRepresentable {
    @Binding var dibujo: PKDrawing
    let activo: Bool

    func makeUIView(context: Context) -> PKCanvasView {
        let lienzo = PKCanvasView()
        lienzo.drawingPolicy = .anyInput
        // Color de tinta en claro: PencilKit lo invierte solo en modo oscuro.
        // Monoline: grosor fijo (sin presión ni velocidad), igual al de la muestra. Con .pen y 12 salía mucho más fino;
        // monoline pinta al doble del ancho que se le pasa (medido en captura: 14 → ~28 pt), de ahí la mitad.
        lienzo.tool = PKInkingTool(.monoline, color: UIColor(red: 0x0E / 255, green: 0x1C / 255, blue: 0x32 / 255, alpha: 1),
                                   width: Modelo.grosor / 2)
        lienzo.backgroundColor = .clear
        lienzo.isOpaque = false
        lienzo.isScrollEnabled = false
        lienzo.delegate = context.coordinator
        lienzo.accessibilityIdentifier = "escribir-lienzo"
        return lienzo
    }

    func updateUIView(_ lienzo: PKCanvasView, context _: Context) {
        if lienzo.drawing != dibujo { lienzo.drawing = dibujo }
        lienzo.isUserInteractionEnabled = activo
    }

    func makeCoordinator() -> Coordinador { Coordinador(dibujo: $dibujo) }

    final class Coordinador: NSObject, PKCanvasViewDelegate {
        let dibujo: Binding<PKDrawing>
        init(dibujo: Binding<PKDrawing>) { self.dibujo = dibujo }
        func canvasViewDrawingDidChange(_ lienzo: PKCanvasView) {
            if dibujo.wrappedValue != lienzo.drawing { dibujo.wrappedValue = lienzo.drawing }
        }
    }
}
