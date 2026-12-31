import Foundation

/// Contenido y estado del curso de japonés, tal como los sirve Deepy (`/api/v1/japones/*`, mismos datos que la web
/// /japones de deepy_web). Contrato en deepy_web/docs/api-v1.md, sección «Japonés».
enum Jp {
    struct Frase: Codable, Hashable, Identifiable {
        let id: String
        let ja: String
        let kana: String
        let es: String
    }

    struct Ejemplo: Codable, Hashable {
        let ja: String
        let kana: String
        let es: String
    }

    struct Kanji: Codable, Hashable {
        let k: String
        let lecturas: String
        let es: String
        let ejemplo: Ejemplo
    }

    struct Punto: Codable, Hashable {
        let patron: String
        let explicacion: String
        let nota_hispano: String?
        let ejemplos: [Frase]
    }

    enum Ejercicio: Codable, Hashable {
        // Los campos *Kana son la misma frase toda en kana: se muestran mientras sus kanji no se hayan estudiado.
        case hueco(frase: String, es: String, opciones: [String], correcta: Int, explicacion: String, fraseKana: String, opcionesKana: [String])
        case ordenar(es: String, fichas: [String], solucion: [String], fichasKana: [String], solucionKana: [String])

        private enum Claves: String, CodingKey {
            case tipo, frase, es, opciones, correcta, explicacion, fichas, solucion
            case fraseKana = "frase_kana", opcionesKana = "opciones_kana", fichasKana = "fichas_kana", solucionKana = "solucion_kana"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Claves.self)
            switch try c.decode(String.self, forKey: .tipo) {
            case "hueco":
                self = .hueco(frase: try c.decode(String.self, forKey: .frase), es: try c.decode(String.self, forKey: .es),
                              opciones: try c.decode([String].self, forKey: .opciones), correcta: try c.decode(Int.self, forKey: .correcta),
                              explicacion: try c.decode(String.self, forKey: .explicacion),
                              fraseKana: try c.decode(String.self, forKey: .fraseKana), opcionesKana: try c.decode([String].self, forKey: .opcionesKana))
            case "ordenar":
                self = .ordenar(es: try c.decode(String.self, forKey: .es), fichas: try c.decode([String].self, forKey: .fichas),
                                solucion: try c.decode([String].self, forKey: .solucion),
                                fichasKana: try c.decode([String].self, forKey: .fichasKana), solucionKana: try c.decode([String].self, forKey: .solucionKana))
            case let otro:
                throw DecodingError.dataCorruptedError(forKey: .tipo, in: c, debugDescription: "Ejercicio desconocido: \(otro)")
            }
        }

        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: Claves.self)
            switch self {
            case let .hueco(frase, es, opciones, correcta, explicacion, fraseKana, opcionesKana):
                try c.encode("hueco", forKey: .tipo); try c.encode(frase, forKey: .frase); try c.encode(es, forKey: .es)
                try c.encode(opciones, forKey: .opciones); try c.encode(correcta, forKey: .correcta); try c.encode(explicacion, forKey: .explicacion)
                try c.encode(fraseKana, forKey: .fraseKana); try c.encode(opcionesKana, forKey: .opcionesKana)
            case let .ordenar(es, fichas, solucion, fichasKana, solucionKana):
                try c.encode("ordenar", forKey: .tipo); try c.encode(es, forKey: .es)
                try c.encode(fichas, forKey: .fichas); try c.encode(solucion, forKey: .solucion)
                try c.encode(fichasKana, forKey: .fichasKana); try c.encode(solucionKana, forKey: .solucionKana)
            }
        }

        var es: String {
            switch self { case let .hueco(_, es, _, _, _, _, _), let .ordenar(es, _, _, _, _): es }
        }
    }

    struct Linea: Codable, Hashable {
        let hablante: String
        let ja: String
        let kana: String
        let es: String
    }

    struct Dialogo: Codable, Hashable {
        let titulo: String
        let lineas: [Linea]
    }

    struct Pregunta: Codable, Hashable {
        let pregunta: String
        let opciones: [String]
        let correcta: Int
        /// Versión en kana (sin kanji): se lee en japonés por defecto.
        let pregunta_kana: String?
        let opciones_kana: [String]?
    }

    struct Lectura: Codable, Hashable {
        let titulo: String
        let parrafos: [Frase]
        let preguntas: [Pregunta]
    }

    struct Tarea: Codable, Hashable {
        let es: String
        let respuestas: [String]
    }

    struct Roleplay: Codable, Hashable {
        let escenario: String
        let rol_tutor: String
        let objetivo: String
        let frases_clave: [String]
    }

    struct Unidad: Codable, Hashable, Identifiable {
        let id: String
        let numero: Int
        let titulo: String
        let emoji: String
        let objetivo: String
        let gramatica: [Punto]
        let ejercicios: [Ejercicio]
        let vocabulario: [Frase]
        let kanji: [Kanji]
        let frases: [Frase]
        let dialogo: Dialogo
        let lectura: Lectura
        let escritura: [Tarea]
        let roleplay: Roleplay
    }

    struct Minutos: Codable, Hashable { let corta: Int; let larga: Int }

    struct Bloque: Codable, Hashable, Identifiable {
        let bloque: String
        let titulo: String
        let ja: String
        let habilidad: String
        let emoji: String
        let minutos: Minutos
        var id: String { bloque }
    }

    struct LogroMeta: Codable, Hashable, Identifiable {
        let clave: String
        let titulo: String
        let descripcion: String
        let emoji: String
        var id: String { clave }
    }

    struct Reglas: Codable, Hashable { let minutosRacha: Int; let metaMinutos: Int; let metaLarga: Int }

    struct Curso: Codable {
        let version: String
        let unidades: [Unidad]
        let trazos: [String: [String]]
        let plan: [Bloque]
        let logros: [LogroMeta]
        let reglas: Reglas
        let logrosConImagen: [String]

        func unidad(_ id: String) -> Unidad? { unidades.first { $0.id == id } }
    }

    // MARK: Estado

    struct Racha: Codable, Hashable { let racha: Int; let mejor: Int; let protectores: Int; let hoyCuenta: Bool }
    struct Titulo: Codable, Hashable { let ja: String; let es: String }
    struct Nivel: Codable, Hashable { let nivel: Int; let xpEnNivel: Int; let xpParaSubir: Int; let titulo: Titulo }
    struct Totales: Codable, Hashable {
        let palabrasAprendidas: Int
        let kanjiAprendidos: Int
        let unidadesCompletas: Int
        let turnosConversacion: Int
        let xp: Int
    }
    struct UnidadMapa: Codable, Hashable, Identifiable {
        let id: String
        let numero: Int
        let titulo: String
        let emoji: String
        let pasos: [String]
        let abierta: Bool
        let actual: Bool
    }
    struct DiaMapa: Codable, Hashable { let fecha: String; let minutos: Int }

    struct Panel: Codable {
        let minutosHoy: Int
        let xpHoy: Int
        let porBloque: [String: Int]
        let racha: Racha
        let nivel: Nivel
        let totales: Totales
        let vencidas: Int
        let logros: [String: String]
        let unidades: [UnidadMapa]
        let actual: String
        let mapa: [DiaMapa]
    }

    struct Tarjeta: Codable, Hashable {
        let item: String
        let tipo: String  // v, f, k
        let unidad: String
        let palabra: Frase?
        let frase: Frase?
        let kanji: Kanji?

        /// Lo que se escucha de la tarjeta.
        /// Lo que se manda a la voz: siempre la lectura en kana (con kanji, la voz multilingüe puede leerlo en chino).
        var audio: String { palabra?.kana ?? frase?.kana ?? kanji?.ejemplo.kana ?? "" }
    }

    struct TarjetaDeHoy: Codable, Hashable {
        let tarjeta: Tarjeta
        let nueva: Bool
        let produccion: Bool
    }

    struct Sesion: Codable {
        let unidad: String
        let pasosHechos: [String]
        let cola: [TarjetaDeHoy]
        let nuevasPausadas: Bool
        let kanjiConocidos: [String]
        let minutosHoy: Int
        let xpHoy: Int
    }

    struct Estado: Codable {
        let panel: Panel
        let sesion: Sesion
    }

    // MARK: Respuestas

    struct ResultadoEvento: Codable {
        let xp: Int
        let nivelAntes: Int
        let nivelDespues: Int
        let pasoNuevo: Bool
        let logrosNuevos: [LogroMeta]
    }

    struct Evento: Encodable {
        let bloque: String
        var unidad: String?
        var item: String?
        var correcto: Bool?
        var calificacion: Int?
        var segundos: Int
        var paso: String?
    }

    struct Mensaje: Codable, Hashable {
        let rol: String  // alumno, tutor
        let texto: String
    }

    struct PeticionTutor: Encodable {
        let unidad: String
        let mensajes: [Mensaje]
    }

    struct RespuestaTutor: Codable, Hashable {
        let ja: String
        let kana: String
        let es: String
        let correccion: String
        let sugerencias: [String]
        let terminado: Bool
    }

    static let pasos = ["leccion", "escucha", "habla", "conversacion", "lectura", "escritura"]
}
