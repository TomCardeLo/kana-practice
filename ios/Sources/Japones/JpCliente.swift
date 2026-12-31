import Foundation
import OSLog
import SwiftUI
import WidgetKit

/// Estado del curso de japonés en la app: el contenido (guardado en disco por versión), el panel y la sesión de
/// hoy desde Deepy, el tiempo activo y los eventos. Todo el progreso vive en el servidor, compartido con la web.
///
/// Modos de fallo (escritos antes del código):
/// JI1 Sin conexión con Deepy: la pestaña lo dice y ofrece conectar; nunca muestra un panel vacío como si fuera real.
/// JI2 Sin red al abrir: con el curso ya guardado se ve el contenido, pero el panel avisa que no pudo actualizar.
/// JI3 Un evento que falla no se pierde en silencio: se muestra el error y los segundos vuelven a la cuenta.
/// JI4 El tiempo solo cuenta con la app activa y alguna interacción en el último minuto (tope de 120 s por evento,
///     igual que el servidor).
/// JI5 La XP la decide el servidor: la app solo muestra lo que devuelve.
@MainActor
@Observable
final class JaponesCliente {
    private(set) var curso: Jp.Curso?
    private(set) var estado: Jp.Estado?
    private(set) var cargando = false
    private(set) var error: String?
    /// Lo último que devolvió el servidor al registrar: Celebraciones lo observa.
    private(set) var ultimoResultado: (id: UUID, resultado: Jp.ResultadoEvento)?

    private static let log = Logger(subsystem: "com.tommycardelo.kana", category: "japones")
    private static let archivoCurso = "japones-curso.json"
    static let inactivoTras: TimeInterval = 60
    static let segundosMaximos = 120

    // Tiempo activo (JI4)
    private var ultimaInteraccion = Date.distantPast
    private var ultimoTic = Date()
    private var acumulado: Double = 0
    private(set) var segundosEnviados = 0
    var activa = true

    // MARK: Carga

    /// Carga curso y estado; devuelve el estado recién llegado (nil si falló), para que la sesión no use uno viejo.
    @discardableResult
    func cargar(con sync: Sincronizador, unidad: String? = nil) async -> Jp.Estado? {
        guard sync.conectado else { error = nil; return nil }
        cargando = true
        defer { cargando = false }
        if curso == nil { curso = Self.cursoGuardado() }
        do {
            let ruta = unidad.map { "/japones/estado?unidad=\($0)" } ?? "/japones/estado"
            async let nuevoEstado: Jp.Estado = sync.api("GET", ruta)
            let nuevoCurso: Jp.Curso = try await sync.api("GET", "/japones/curso", lenta: true)
            if nuevoCurso.version != curso?.version { Self.guardar(nuevoCurso) }
            curso = nuevoCurso
            let e = try await nuevoEstado
            JpKanji.conocidos = Set(e.sesion.kanjiConocidos)
            estado = e
            actualizarWidget(e)
            error = nil
            return e
        } catch {
            Self.log.error("No se pudo cargar el curso: \(error.localizedDescription, privacy: .public)")
            self.error = error.localizedDescription  // JI2: lo que haya guardado se sigue viendo, con el aviso
            return nil
        }
    }

    /// El widget de la pantalla de bloqueo muestra lo mismo que el panel: minutos de hoy y racha.
    private func actualizarWidget(_ e: Jp.Estado) {
        EstadoWidget(minutosHoy: e.panel.minutosHoy, meta: curso?.reglas.metaMinutos ?? 60, racha: e.panel.racha.racha,
                     dia: EstadoWidget.diaDeHoy()).guardar()
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Al abrir una sesión: lo enviado antes ya está en `minutosHoy` del servidor, el reloj empieza de cero.
    func empezarSesion() {
        segundosEnviados = 0
        acumulado = 0
        marcarInteraccion()
    }

    private static var urlCurso: URL {
        URL.applicationSupportDirectory.appending(path: archivoCurso)
    }

    private static func cursoGuardado() -> Jp.Curso? {
        guard let datos = try? Data(contentsOf: urlCurso) else { return nil }
        do { return try JSONDecoder().decode(Jp.Curso.self, from: datos) } catch {
            // Un curso guardado con un formato anterior: se descarta y se baja de nuevo (sin red, se ve el aviso JI2).
            log.error("Curso guardado ilegible, se descarta: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    private static func guardar(_ curso: Jp.Curso) {
        do {
            try FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
            try JSONEncoder().encode(curso).write(to: urlCurso, options: .atomic)
        } catch {
            log.error("No se pudo guardar el curso: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: Tiempo activo

    func marcarInteraccion() {
        tic()
        ultimaInteraccion = .now
    }

    func tic() {
        let ahora = Date()
        if activa, ahora.timeIntervalSince(ultimaInteraccion) < Self.inactivoTras {
            acumulado += min(ahora.timeIntervalSince(ultimoTic), 5)
        }
        ultimoTic = ahora
    }

    var segundosPendientes: Int { Int(acumulado) }
    var segundosDeSesion: Int { segundosEnviados + Int(acumulado) }

    private func tomarSegundos() -> Int {
        tic()
        let s = min(Self.segundosMaximos, Int(acumulado))
        acumulado -= Double(s)
        return s
    }

    // MARK: Eventos

    @discardableResult
    func registrar(_ sync: Sincronizador, bloque: String, unidad: String? = nil, item: String? = nil, correcto: Bool? = nil,
                   calificacion: Int? = nil, paso: String? = nil) async throws -> Jp.ResultadoEvento {
        let segundos = tomarSegundos()
        let evento = Jp.Evento(bloque: bloque, unidad: unidad, item: item, correcto: correcto, calificacion: calificacion,
                               segundos: segundos, paso: paso)
        do {
            let r: Jp.ResultadoEvento = try await sync.api("POST", "/japones/evento", cuerpo: evento)
            segundosEnviados += segundos
            ultimoResultado = (UUID(), r)
            return r
        } catch {
            acumulado += Double(segundos)  // JI3: se reintenta con el próximo evento
            throw error
        }
    }

    /// Pulso de tiempo activo (sin respuesta): cada 30 s mientras se estudia, y al salir.
    func pulso(_ sync: Sincronizador, bloque: String, minimo: Int = 20) async throws {
        guard segundosPendientes >= minimo else { return }
        try await registrar(sync, bloque: bloque, item: "pulso")
    }

    static func registrarFallo(_ que: String, _ error: Error) {
        log.error("\(que, privacy: .public): \(error.localizedDescription, privacy: .public)")
    }

    func tutor(_ sync: Sincronizador, unidad: String, mensajes: [Jp.Mensaje]) async throws -> Jp.RespuestaTutor {
        try await sync.api("POST", "/japones/tutor", cuerpo: Jp.PeticionTutor(unidad: unidad, mensajes: mensajes), lenta: true)
    }
}
