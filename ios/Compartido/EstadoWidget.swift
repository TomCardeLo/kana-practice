import Foundation
import Security

/// Lo que muestra el widget de la pantalla de bloqueo (minutos de japonés de hoy y racha). La app lo guarda cada
/// vez que carga el estado de Deepy; el widget lo usa si no puede consultar a Deepy por su cuenta. Se comparte por
/// el llavero (grupo `GrupoLlavero` del Info.plist): la firma gratuita no admite App Groups.
struct EstadoWidget: Codable, Equatable {
    static let servicio = "com.tommycardelo.kana"
    /// Grupo de llavero compartido entre la app y el widget ($(AppIdentifierPrefix)com.tommycardelo.kana).
    static var grupoLlavero: String? { Bundle.main.object(forInfoDictionaryKey: "GrupoLlavero") as? String }

    var minutosHoy: Int
    var meta: Int
    var racha: Int
    /// Día (America/Bogota) al que corresponden los minutos: de otro día, los minutos de hoy son 0.
    var dia: String

    static func diaDeHoy(_ fecha: Date = .now) -> String {
        var calendario = Calendar(identifier: .gregorian)
        calendario.timeZone = TimeZone(identifier: "America/Bogota")!
        let c = calendario.dateComponents([.year, .month, .day], from: fecha)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    /// Lee un dato del llavero compartido (el estado del widget o el token de Deepy).
    static func llavero(_ cuenta: String) -> Data? {
        guard let grupo = grupoLlavero else { return nil }
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: servicio,
                                kSecAttrAccount as String: cuenta, kSecAttrAccessGroup as String: grupo,
                                kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var resultado: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &resultado) == errSecSuccess else { return nil }
        return resultado as? Data
    }

    static func leer() -> EstadoWidget? {
        llavero("estado-widget").flatMap { try? JSONDecoder().decode(EstadoWidget.self, from: $0) }
    }

    func guardar() {
        guard let datos = try? JSONEncoder().encode(self) else { return }
        Self.guardarEnLlavero("estado-widget", datos)
    }

    static func guardarEnLlavero(_ cuenta: String, _ datos: Data) {
        guard let grupo = grupoLlavero else { return }
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: servicio,
                                kSecAttrAccount as String: cuenta, kSecAttrAccessGroup as String: grupo]
        SecItemDelete(q as CFDictionary)
        var nuevo = q
        nuevo[kSecValueData as String] = datos
        nuevo[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(nuevo as CFDictionary, nil)
    }

    /// Visto hoy: si es de otro día, los minutos vuelven a 0 (la racha se mantiene hasta que Deepy diga otra cosa).
    var paraHoy: EstadoWidget {
        dia == Self.diaDeHoy() ? self : EstadoWidget(minutosHoy: 0, meta: meta, racha: racha, dia: Self.diaDeHoy())
    }
}

/// La meta diaria de la sección Kana (respuestas de tarjetas, palabras y lectura de hoy) para su widget. Solo la
/// conoce la app (las respuestas se guardan en el equipo y luego se suben), así que la escribe cada vez que cambia.
struct EstadoKana: Codable, Equatable {
    var respuestasHoy: Int
    var meta: Int
    var dia: String

    static func leer() -> EstadoKana? {
        EstadoWidget.llavero("estado-kana").flatMap { try? JSONDecoder().decode(EstadoKana.self, from: $0) }
    }

    func guardar() {
        guard let datos = try? JSONEncoder().encode(self) else { return }
        EstadoWidget.guardarEnLlavero("estado-kana", datos)
    }

    var paraHoy: EstadoKana {
        dia == EstadoWidget.diaDeHoy() ? self : EstadoKana(respuestasHoy: 0, meta: meta, dia: EstadoWidget.diaDeHoy())
    }
}
