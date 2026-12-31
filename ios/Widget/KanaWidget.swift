import SwiftUI
import WidgetKit

// Widgets de la pantalla de bloqueo (diseño A aprobado el 2026-12-30): un círculo con el anillo de minutos de
// japonés de hoy frente a la meta y otro con la racha (続). iOS los pinta monocromos con el tono de la hora.
//
// Modos de fallo:
// W1 Sin token o sin red: se muestra lo último que guardó la app (EstadoWidget); si es de otro día, 0 minutos.
// W2 Nunca hubo datos: se ve «—» en vez de un 0 que parezca real.
// W3 Se refresca cada 15 min (iOS puede espaciarlo); la app además lo recarga al cargar el estado.

struct Entrada: TimelineEntry {
    let date: Date
    let estado: EstadoWidget?
}

struct Proveedor: TimelineProvider {
    func placeholder(in _: Context) -> Entrada {
        Entrada(date: .now, estado: EstadoWidget(minutosHoy: 35, meta: 60, racha: 12, dia: EstadoWidget.diaDeHoy()))
    }

    func getSnapshot(in contexto: Context, completion: @escaping (Entrada) -> Void) {
        completion(contexto.isPreview ? placeholder(in: contexto) : Entrada(date: .now, estado: EstadoWidget.leer()?.paraHoy))
    }

    func getTimeline(in _: Context, completion: @escaping (Timeline<Entrada>) -> Void) {
        Task {
            let estado = await Self.consultarDeepy() ?? EstadoWidget.leer()?.paraHoy
            completion(Timeline(entries: [Entrada(date: .now, estado: estado)], policy: .after(.now.addingTimeInterval(15 * 60))))
        }
    }

    /// Estado fresco desde Deepy con el token de la app (llavero compartido). Si lo consigue, lo guarda para W1.
    private static func consultarDeepy() async -> EstadoWidget? {
        guard let token = token(), let url = URL(string: "https://asistente.tommycardelo.com/api/v1/japones/estado") else { return nil }
        var peticion = URLRequest(url: url, timeoutInterval: 15)
        peticion.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        struct Respuesta: Decodable {
            struct Panel: Decodable { let minutosHoy: Int; let racha: Racha }
            struct Racha: Decodable { let racha: Int }
            let panel: Panel
        }
        guard let (datos, r) = try? await URLSession.shared.data(for: peticion), (r as? HTTPURLResponse)?.statusCode == 200,
              let p = try? JSONDecoder().decode(Respuesta.self, from: datos).panel else { return nil }
        let estado = EstadoWidget(minutosHoy: p.minutosHoy, meta: EstadoWidget.leer()?.meta ?? 60, racha: p.racha.racha,
                                  dia: EstadoWidget.diaDeHoy())
        estado.guardar()
        return estado
    }

    private static func token() -> String? {
        EstadoWidget.llavero("token-kana").flatMap { String(data: $0, encoding: .utf8) }
    }
}

// MARK: Vistas

struct MinutosVista: View {
    let estado: EstadoWidget?
    var body: some View {
        let minutos = estado?.minutosHoy ?? 0, meta = max(estado?.meta ?? 60, 1)
        ZStack {
            AccessoryWidgetBackground()
            Circle().stroke(.primary.opacity(0.25), lineWidth: 5).padding(4)
            Circle().trim(from: 0, to: min(Double(minutos) / Double(meta), 1))
                .stroke(.primary, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90)).padding(4)
            VStack(spacing: -2) {
                Text(estado.map { "\($0.minutosHoy)" } ?? "—").font(.system(size: 20, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.6)
                Text("de \(meta)").font(.system(size: 9, weight: .semibold)).opacity(0.8)
            }
        }
        .widgetAccentable()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(estado.map { "Japonés hoy: \($0.minutosHoy) de \(meta) minutos" } ?? "Japonés: sin datos")
    }
}

struct RachaVista: View {
    let estado: EstadoWidget?
    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: -1) {
                Text("続").font(.custom("HiraMinProN-W6", size: 12)).opacity(0.85)
                Text(estado.map { "\($0.racha)" } ?? "—").font(.system(size: 21, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.6)
                Text(estado?.racha == 1 ? "día" : "días").font(.system(size: 9, weight: .semibold)).opacity(0.8)
            }
        }
        .widgetAccentable()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(estado.map { "Racha de \($0.racha) días" } ?? "Racha: sin datos")
    }
}

struct MinutosWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "KanaMinutos", provider: Proveedor()) { e in
            MinutosVista(estado: e.estado).containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Japonés hoy")
        .description("Minutos de japonés de hoy frente a la meta.")
        .supportedFamilies([.accessoryCircular])
    }
}

struct RachaWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "KanaRacha", provider: Proveedor()) { e in
            RachaVista(estado: e.estado).containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Racha")
        .description("Días seguidos practicando japonés.")
        .supportedFamilies([.accessoryCircular])
    }
}

// MARK: Anillo de la sección Kana (respuestas de hoy frente a la meta de 50)

struct EntradaKana: TimelineEntry {
    let date: Date
    let estado: EstadoKana?
}

/// Sin red: lo escribe la app al cambiar las respuestas. Se renueva a medianoche (vuelve a 0) y cada 30 min.
struct ProveedorKana: TimelineProvider {
    func placeholder(in _: Context) -> EntradaKana {
        EntradaKana(date: .now, estado: EstadoKana(respuestasHoy: 32, meta: 50, dia: EstadoWidget.diaDeHoy()))
    }

    func getSnapshot(in contexto: Context, completion: @escaping (EntradaKana) -> Void) {
        completion(contexto.isPreview ? placeholder(in: contexto) : EntradaKana(date: .now, estado: EstadoKana.leer()?.paraHoy))
    }

    func getTimeline(in _: Context, completion: @escaping (Timeline<EntradaKana>) -> Void) {
        var calendario = Calendar(identifier: .gregorian)
        calendario.timeZone = TimeZone(identifier: "America/Bogota")!
        let medianoche = calendario.startOfDay(for: .now.addingTimeInterval(86_400))
        let siguiente = min(medianoche, .now.addingTimeInterval(30 * 60))
        completion(Timeline(entries: [EntradaKana(date: .now, estado: EstadoKana.leer()?.paraHoy)], policy: .after(siguiente)))
    }
}

struct KanaVista: View {
    let estado: EstadoKana?
    var body: some View {
        let hoy = estado?.respuestasHoy ?? 0, meta = max(estado?.meta ?? 50, 1)
        ZStack {
            AccessoryWidgetBackground()
            Circle().stroke(.primary.opacity(0.25), lineWidth: 5).padding(4)
            Circle().trim(from: 0, to: min(Double(hoy) / Double(meta), 1))
                .stroke(.primary, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90)).padding(4)
            VStack(spacing: -2) {
                Text("かな").font(.custom("HiraMinProN-W6", size: 9)).opacity(0.85)
                Text(estado.map { "\(min($0.respuestasHoy, meta))" } ?? "—").font(.system(size: 19, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.6)
                Text("de \(meta)").font(.system(size: 8, weight: .semibold)).opacity(0.8)
            }
        }
        .widgetAccentable()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(estado.map { "Kana hoy: \($0.respuestasHoy) de \(meta) respuestas" } ?? "Kana: sin datos")
    }
}

struct KanaWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "KanaRespuestas", provider: ProveedorKana()) { e in
            KanaVista(estado: e.estado).containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Kana hoy")
        .description("Respuestas de kana de hoy frente a la meta diaria.")
        .supportedFamilies([.accessoryCircular])
    }
}

@main
struct KanaWidgets: WidgetBundle {
    var body: some Widget {
        MinutosWidget()
        RachaWidget()
        KanaWidget()
    }
}
