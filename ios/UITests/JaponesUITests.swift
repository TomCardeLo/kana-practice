import XCTest

/// E2E de la pestaña «Japonés» (curso de japonés de Deepy) contra el Deepy local de ios/scripts/servidor_deepy.mjs,
/// con Claude y ElevenLabs simulados. Corre en el iPhone y luego en el iPad contra el mismo servidor (e2e.sh), así que
/// las comprobaciones no suponen una base vacía salvo donde se dice.
///
/// Modos de fallo (escritos antes del código; los de datos y reglas ya los cubre deepy_web/e2e/japones.spec.ts):
/// JU1 Sin conexión con Deepy, la pestaña lo dice y ofrece conectar (no un panel vacío como si fuera real).
/// JU2 Conectado: el panel carga racha, nivel, plan, camino (unidad 1 abierta) y logros desde el servidor.
/// JU3 Repaso: revelar y calificar avanza la cola, suma XP en vivo y guarda en el servidor (el XP del panel sube).
/// JU4 Lección completa de la unidad 1 (teoría + huecos + ordenar) con el oráculo de los mismos datos: marca el paso.
/// JU5 Conversación: el tutor abre la escena, corrige el primer mensaje y sugiere respuestas; cuenta los turnos.
/// JU6 Shadowing: el reconocimiento (simulado) que oye la frase la aprueba; el que oye otra cosa la reprueba tras 3.
/// JU7 Escritura: el orden de trazos se dibuja, el lienzo acepta el dedo y la traducción en kana se corrige bien.
/// JU8 La voz llega de Deepy (ElevenLabs simulado): no aparece el aviso de «voz del iPhone».
/// JU10 Escucha: las opciones salen en kana por defecto; el selector las cambia a español y la elección se recuerda.
/// JU9 Con seis pestañas, en iPhone Escribir y Progreso siguen accesibles desde «Más».
final class JaponesUITests: XCTestCase {
    private var app: XCUIApplication!
    private static let servidor = "http://127.0.0.1:3108"
    private var esIPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private struct Unidad: Decodable {
        struct Punto: Decodable { let patron: String }
        struct Ejercicio: Decodable { let tipo: String; let es: String; let correcta: Int?; let solucion_kana: [String]? }
        struct Palabra: Decodable { let ja: String; let kana: String }
        let vocabulario: [Palabra]
        struct Tarea: Decodable { let es: String; let respuestas: [String] }
        let gramatica: [Punto]
        let ejercicios: [Ejercicio]
        let escritura: [Tarea]
        let kanji: [K]
        struct K: Decodable { let k: String }
        let dialogo: Dialogo
        struct Dialogo: Decodable { let lineas: [Linea] }
        struct Linea: Decodable { let kana: String; let es: String }
    }

    /// Oráculo: la unidad 1 tal como la sirve Deepy (data/japones/unidades/u01.json de deepy_web).
    private static let u01: Unidad = {
        let url = Bundle(for: JaponesUITests.self).url(forResource: "u01", withExtension: "json")!
        return try! JSONDecoder().decode(Unidad.self, from: Data(contentsOf: url))
    }()

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app = XCUIApplication()
    }

    private func lanzar(conServidor: Bool = true, extra: [String] = []) {
        app.launchArguments = ["-uitest"] + (conServidor ? ["-uitest-conexion"] : []) + extra
        if conServidor { app.launchEnvironment["KANA_BASE_URL"] = Self.servidor }
        app.launch()
        if conServidor {
            let campo = el("conexion-password")
            if campo.waitForExistence(timeout: 8) {
                campo.tap()
                campo.typeText("password-de-prueba")
                el("btn-conectar").tap()
                esperar(campo, "exists == false", 20)
            }
        }
        irA("Japonés")
    }

    // MARK: Pruebas

    func testJU1SinConexionPideConectar() {
        lanzar(conServidor: false)
        // Sin servidor local: o no hay sesión (aviso de conectar) o la sesión guardada no sirve (error visible).
        // Nunca un panel con datos inventados.
        let aviso = el("jp-sin-conexion"), error = el("jp-error-carga")
        let r = XCTWaiter().wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true"), object: aviso)], timeout: 25)
        XCTAssertTrue(r == .completed || error.exists, "Sin Deepy no se avisó nada")
        XCTAssertFalse(el("jp-racha-dias").exists, "Se mostró un panel sin datos del servidor")
        captura("japones-sin-conexion")
    }

    func testJU2JU3PanelYRepaso() {
        lanzar()
        XCTAssertTrue(el("jp-racha-dias").waitForExistence(timeout: 30), "No cargó el panel del curso")
        XCTAssertTrue(el("jp-unidad-u01").exists)
        XCTAssertNotEqual(el("jp-unidad-u01").value as? String, "cerrada")
        XCTAssertTrue(el("jp-logro-primer-paso").exists)
        captura("japones-panel")

        toca("jp-empezar")
        let progreso = el("jp-repaso-progreso")
        if !progreso.waitForExistence(timeout: 20) {
            XCTAssertTrue(el("jp-repaso-fin").exists, "Ni cola de repaso ni fin del repaso")
            return
        }
        let xpAntes = numero(el("jp-xp-hoy").label)
        let totalAntes = total(progreso.label)
        // Kanji graduales: sin estudiar 私, la primera tarjeta (私) se muestra en kana.
        let palabra = Self.u01.vocabulario[0]
        XCTAssertNotEqual(palabra.ja, palabra.kana)
        esperar(el("jp-tarjeta-frente"), "label == '\(palabra.kana)'", 10)
        captura("japones-repaso")
        toca("jp-revelar")
        XCTAssertTrue(el("jp-respuesta").waitForExistence(timeout: 5))
        toca("jp-calificar-1")  // «Otra vez»: vuelve al final de la cola
        cerrarPremioSiHay()
        esperar(progreso, "label == '2 / \(totalAntes + 1)'", 10)
        toca("jp-revelar")
        toca("jp-calificar-3")
        cerrarPremioSiHay()
        esperar(progreso, "label == '3 / \(totalAntes + 1)'", 10)
        XCTAssertGreaterThan(numero(el("jp-xp-hoy").label), xpAntes, "El XP en vivo no subió")
        captura("japones-repaso-calificado")
        toca("jp-volver")
        XCTAssertTrue(el("jp-nivel").waitForExistence(timeout: 20))
    }

    func testJU4LeccionCompleta() {
        lanzar()
        toca("jp-plan-leccion", espera: 30)
        for _ in Self.u01.gramatica {
            XCTAssertTrue(el("jp-teoria").waitForExistence(timeout: 15))
            toca("jp-seguir")
        }
        for ej in Self.u01.ejercicios {
            XCTAssertTrue(el("jp-ejercicio").waitForExistence(timeout: 10))
            if ej.tipo == "hueco", let correcta = ej.correcta {
                let opciones = app.descendants(matching: .any).matching(identifier: "jp-opcion")
                opciones.element(boundBy: correcta).tap()
            } else if let solucion = ej.solucion_kana {  // sin kanji estudiados, las fichas salen en kana
                for f in solucion {
                    app.buttons.matching(identifier: "jp-ficha").matching(NSPredicate(format: "label == %@", f)).firstMatch.tap()
                }
                toca("jp-comprobar")
            }
            cerrarPremioSiHay()
            esperar(el("jp-resultado"), "value == 'correcto'", 5)
            toca("jp-seguir")
        }
        XCTAssertTrue(el("jp-bloque-fin").waitForExistence(timeout: 15), "La lección no terminó")
        cerrarPremioSiHay()
        captura("japones-leccion-fin")
        XCTAssertEqual(el("jp-bloque-leccion").value as? String, "pendiente")  // se marca al pasar al siguiente
        toca("jp-siguiente-bloque")
        esperar(el("jp-bloque-leccion"), "value == 'hecho'", 5)
    }

    func testJU5ConversacionConTutor() {
        lanzar()
        toca("jp-plan-conversacion", espera: 30)
        let tutor = el("jp-mensaje-tutor")
        XCTAssertTrue(tutor.waitForExistence(timeout: 20), "El tutor no abrió la escena")
        XCTAssertTrue(app.staticTexts["いらっしゃいませ。おなまえは？"].exists)
        toca("jp-sugerencia")
        toca("jp-enviar")
        cerrarPremioSiHay()
        XCTAssertTrue(el("jp-correccion").waitForExistence(timeout: 20), "No llegó la corrección")
        esperar(el("jp-turnos-alumno"), "label == '1 / 6 turnos'", 5)
        XCTAssertFalse(el("jp-terminar-conversacion").isEnabled)
        captura("japones-conversacion")
    }

    func testJU6ShadowingReconocimientoSimulado() {
        lanzar(extra: ["-uitest-oido-bien"])
        toca("jp-plan-habla", espera: 30)
        toca("jp-grabar", espera: 15)
        cerrarPremioSiHay()
        esperar(el("jp-resultado"), "value == 'correcto'", 10)
        captura("japones-shadowing-aprobado")

        app.terminate()
        lanzar(extra: ["-uitest-oido-mal"])
        toca("jp-plan-habla", espera: 30)
        for i in 1 ... 3 {
            toca("jp-grabar", espera: 10)
            cerrarPremioSiHay()
            esperar(app.descendants(matching: .any).matching(identifier: "jp-intentos").firstMatch, "exists == true", 10)
            if i < 3 { XCTAssertTrue(el("jp-grabar").waitForExistence(timeout: 5)) }
        }
        esperar(el("jp-resultado"), "value == 'incorrecto'", 10)
    }

    func testJU7EscrituraTrazoYTraduccion() {
        lanzar()
        toca("jp-plan-escritura", espera: 30)
        XCTAssertTrue(el("jp-modelo").waitForExistence(timeout: 15))
        let lienzo = el("jp-lienzo")
        XCTAssertTrue(lienzo.waitForExistence(timeout: 5))
        let a = lienzo.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))
        a.press(forDuration: 0.05, thenDragTo: lienzo.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)))
        captura("japones-escritura-trazo")
        for _ in Self.u01.kanji {
            toca("jp-trazo-bien", espera: 10)
            cerrarPremioSiHay()
            toca("jp-seguir")
        }
        let tarea = Self.u01.escritura[0]
        let campo = el("jp-traduccion-entrada")
        XCTAssertTrue(campo.waitForExistence(timeout: 10))
        campo.tap()
        campo.typeText(tarea.respuestas[0])
        toca("jp-comprobar")
        cerrarPremioSiHay()
        esperar(el("jp-resultado"), "value == 'correcto'", 10)
        captura("japones-escritura-traduccion")
    }

    func testJU8VozDeDeepy() {
        lanzar()
        toca("jp-plan-lectura", espera: 30)
        toca("jp-leer-todo", espera: 15)
        let aviso = el("jp-aviso-voz")
        XCTAssertFalse(aviso.waitForExistence(timeout: 6), "Se usó la voz del iPhone: \(aviso.label)")
        captura("japones-lectura")
    }

    func testJU10OpcionesEnKanaConSelector() {
        lanzar()
        toca("jp-plan-escucha", espera: 30)
        let linea = Self.u01.dialogo.lineas[0]
        let opciones = app.descendants(matching: .any).matching(identifier: "jp-opcion")
        XCTAssertTrue(opciones.firstMatch.waitForExistence(timeout: 15))
        let correcta = opciones.matching(NSPredicate(format: "label == %@", linea.kana)).firstMatch
        XCTAssertTrue(correcta.exists, "La opción correcta no sale en kana por defecto")
        captura("japones-escucha-kana")
        app.segmentedControls["jp-selector-ayuda"].buttons["Español"].tap()
        XCTAssertTrue(opciones.matching(NSPredicate(format: "label == %@", linea.es)).firstMatch.waitForExistence(timeout: 5),
                      "El selector no pasó las opciones a español")
        captura("japones-escucha-espanol")
        app.segmentedControls["jp-selector-ayuda"].buttons["かな"].tap()
        XCTAssertTrue(opciones.matching(NSPredicate(format: "label == %@", linea.kana)).firstMatch.waitForExistence(timeout: 5))
    }

    func testJU9PestanasEnIPhone() throws {
        try XCTSkipIf(esIPad, "En iPad las seis pestañas están a la vista")
        lanzar(conServidor: false)
        irA("Progreso")
        XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 5))
        irA("Escribir")
        captura("japones-pestanas-iphone")
    }

    // MARK: Ayudas

    private func el(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }

    private func toca(_ id: String, espera: TimeInterval = 8, file: StaticString = #filePath, line: UInt = #line) {
        let e = el(id)
        XCTAssertTrue(e.exists || e.waitForExistence(timeout: espera), "No aparece \(id)", file: file, line: line)
        if !e.isHittable { app.swipeUp(velocity: .slow) }
        e.tap()
    }

    private func esperar(_ e: XCUIElement, _ formato: String, _ timeout: TimeInterval,
                         file: StaticString = #filePath, line: UInt = #line) {
        let r = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: formato), object: e)], timeout: timeout)
        XCTAssertEqual(r, .completed, "Tiempo agotado esperando \(formato) en \(e)", file: file, line: line)
    }

    /// La tarjeta de premio (primer logro, subida de nivel) tapa la pantalla: se cierra como lo haría el usuario.
    private func cerrarPremioSiHay() {
        let cerrar = el("jp-premio-cerrar")
        if cerrar.waitForExistence(timeout: 1.5) {
            captura("japones-premio")
            cerrar.tap()
        }
    }

    private func irA(_ pestana: String) {
        var boton = app.tabBars.buttons[pestana]
        if !boton.waitForExistence(timeout: 5) {
            if let celda = Optional(app.cells[pestana]), celda.exists { boton = celda }
            else if let mas = ["Más", "More"].map({ app.tabBars.buttons[$0] }).first(where: \.exists) {
                mas.tap()
                boton = app.cells[pestana].firstMatch
            } else {
                boton = app.buttons[pestana].firstMatch
            }
        }
        XCTAssertTrue(boton.waitForExistence(timeout: 5), "No se encuentra la pestaña \(pestana)")
        boton.tap()
    }

    private func numero(_ texto: String) -> Int { Int(texto.filter(\.isNumber)) ?? 0 }
    private func total(_ texto: String) -> Int { Int(texto.split(separator: "/").last?.trimmingCharacters(in: .whitespaces) ?? "") ?? 0 }

    private func captura(_ nombre: String) {
        let adjunto = XCTAttachment(screenshot: app.screenshot())
        adjunto.name = nombre
        adjunto.lifetime = .keepAlways
        add(adjunto)
    }
}
