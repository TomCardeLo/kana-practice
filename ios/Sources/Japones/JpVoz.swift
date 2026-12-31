import AVFoundation
import OSLog
import Speech

/// Voz del curso: MP3 de ElevenLabs servido por Deepy (con caché en disco) y, si el servidor no puede, la voz
/// japonesa del sistema con un aviso visible (nunca un silencio sin explicación).
@MainActor
@Observable
final class JpReproductor {
    static let compartido = JpReproductor()
    private(set) var aviso: String?
    private var jugador: AVAudioPlayer?
    private var peticion = 0  // la última pulsación gana: una descarga lenta no pisa a la siguiente
    private let sintetizador = AVSpeechSynthesizer()
    private static let log = Logger(subsystem: "com.tommycardelo.kana", category: "japones-voz")

    private static var carpeta: URL { URL.cachesDirectory.appending(path: "japones-voz", directoryHint: .isDirectory) }

    func cerrarAviso() { aviso = nil }

    func reproducir(_ texto: String, velocidad: Float = 1, con sync: Sincronizador) async {
        peticion += 1
        let mia = peticion
        jugador?.stop()
        sintetizador.stopSpeaking(at: .immediate)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        try? AVAudioSession.sharedInstance().setActive(true)
        let archivo = Self.carpeta.appending(path: Self.nombre(texto))
        do {
            let datos: Data
            if let guardado = try? Data(contentsOf: archivo) {
                datos = guardado
            } else {
                let ruta = "/japones/audio?t=" + (texto.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")
                datos = try await sync.datos(ruta)
                try? FileManager.default.createDirectory(at: Self.carpeta, withIntermediateDirectories: true)
                try? datos.write(to: archivo, options: .atomic)
            }
            guard mia == peticion else { return }
            let j: AVAudioPlayer
            do { j = try AVAudioPlayer(data: datos) } catch {
                try? FileManager.default.removeItem(at: archivo)  // un MP3 roto en caché se vuelve a pedir la próxima vez
                throw error
            }
            j.enableRate = true
            j.rate = velocidad
            jugador = j
            j.play()
        } catch {
            Self.log.error("Voz de Deepy no disponible: \(error.localizedDescription, privacy: .public)")
            guard mia == peticion else { return }
            aviso = "Usando la voz del dispositivo: \(error.localizedDescription)"
            let u = AVSpeechUtterance(string: texto)
            u.voice = AVSpeechSynthesisVoice(language: "ja-JP")
            u.rate = AVSpeechUtteranceDefaultSpeechRate * velocidad
            sintetizador.speak(u)
        }
    }

    /// Nombre de archivo estable por texto (sin depender de Hasher, que cambia en cada arranque).
    private static func nombre(_ texto: String) -> String {
        var h: UInt64 = 1469598103934665603
        for b in texto.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return String(h, radix: 16) + ".mp3"
    }
}

/// Reconocimiento de voz en japonés (ja-JP) para el shadowing y la conversación.
/// En las pruebas E2E (`-uitest-oido-bien` / `-uitest-oido-mal`) se simula: oye la frase pedida o «ばなな».
@MainActor
final class JpReconocedor {
    static let compartido = JpReconocedor()

    enum Fallo: LocalizedError {
        case sinPermiso, noDisponible, nadaOido
        var errorDescription: String? {
            switch self {
            case .sinPermiso: "Sin permiso para el micrófono o el reconocimiento de voz. Actívalo en Ajustes > Kana."
            case .noDisponible: "El reconocimiento de voz en japonés no está disponible ahora."
            case .nadaOido: "No se oyó nada. Inténtalo de nuevo más cerca del micrófono."
            }
        }
    }

    private let motor = AVAudioEngine()
    private var peticion: SFSpeechAudioBufferRecognitionRequest?
    private var tarea: SFSpeechRecognitionTask?
    private let reconocedor = SFSpeechRecognizer(locale: Locale(identifier: "ja-JP"))

    private static var simulado: String? {
        let a = ProcessInfo.processInfo.arguments
        return a.contains("-uitest-oido-bien") ? "bien" : a.contains("-uitest-oido-mal") ? "mal" : nil
    }

    /// Tope de una grabación: se escucha hasta `parar()` (el botón ■); esto solo evita un micrófono abierto para siempre.
    static let maximo: Duration = .seconds(60)

    /// Escucha hasta `parar()` (o el tope de 60 s) y devuelve las alternativas transcritas.
    func escuchar(objetivo: String) async throws -> [String] {
        if let modo = Self.simulado {
            try await Task.sleep(for: .milliseconds(300))
            return [modo == "bien" ? objetivo : "ばなな"]
        }
        guard tarea == nil else { throw Fallo.noDisponible }  // ya hay una grabación en curso
        guard await Self.permisos() else { throw Fallo.sinPermiso }
        guard let reconocedor, reconocedor.isAvailable else { throw Fallo.noDisponible }
        let sesion = AVAudioSession.sharedInstance()
        try sesion.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .duckOthers])
        try sesion.setActive(true, options: .notifyOthersOnDeactivation)
        let peticion = SFSpeechAudioBufferRecognitionRequest()
        peticion.shouldReportPartialResults = false
        self.peticion = peticion
        let entrada = motor.inputNode
        entrada.removeTap(onBus: 0)
        entrada.installTap(onBus: 0, bufferSize: 1024, format: entrada.outputFormat(forBus: 0)) { buffer, _ in
            peticion.append(buffer)
        }
        motor.prepare()
        do { try motor.start() } catch { detener(); throw error }
        let corte = Task { [weak self] in
            try? await Task.sleep(for: JpReconocedor.maximo)
            self?.parar()
        }
        defer { corte.cancel() }
        return try await withCheckedThrowingContinuation { cont in
            var terminado = false
            tarea = reconocedor.recognitionTask(with: peticion) { [weak self] resultado, error in
                guard !terminado else { return }
                if let resultado, resultado.isFinal {
                    terminado = true
                    let alternativas = resultado.transcriptions.map(\.formattedString)
                    MainActor.assumeIsolated { self?.detener() }  // el handler corre en la cola principal
                    cont.resume(returning: alternativas)
                } else if error != nil {
                    terminado = true
                    MainActor.assumeIsolated { self?.detener() }
                    cont.resume(throwing: Fallo.nadaOido)
                }
            }
        }
    }

    func parar() { peticion?.endAudio() }

    private func detener() {
        motor.stop()
        motor.inputNode.removeTap(onBus: 0)
        tarea = nil
        peticion = nil
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
    }

    var disponible: Bool { Self.simulado != nil || (reconocedor?.isAvailable ?? false) }

    private static func permisos() async -> Bool {
        let voz = await withCheckedContinuation { c in SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) } }
        guard voz == .authorized else { return false }
        return await AVAudioApplication.requestRecordPermission()
    }
}
