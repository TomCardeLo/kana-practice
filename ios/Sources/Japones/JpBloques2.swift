import PencilKit
import SwiftUI

// Bloques de la sesión, parte 2: shadowing, conversación, lectura y escritura.

// MARK: Shadowing

struct JpHabla: View {
    let unidad: Jp.Unidad
    let alTerminar: () -> Void
    static let umbral = 0.75
    static let intentos = 3
    @Environment(Sincronizador.self) private var sync
    @Environment(JaponesCliente.self) private var jp
    @State private var n = 0
    @State private var aprobadas = 0
    @State private var terminado = false
    @State private var error: String?
    private var frases: [Jp.Frase] { Array(unidad.frases.prefix(8)) }

    var body: some View {
        VStack(spacing: 14) {
            if terminado {
                JpFinBloque(titulo: "Shadowing completado", detalle: "\(aprobadas) de \(frases.count) frases aprobadas.", seguir: alTerminar)
            } else {
                if let error { JpAviso(texto: error) { self.error = nil } }
                JpFraseShadowing(frase: frases[n], numero: n + 1, total: frases.count, unidad: unidad.id,
                                 seguir: avanzar, alError: { error = $0 }).id(n)
            }
        }
    }

    private func avanzar(_ ok: Bool) {
        if ok { aprobadas += 1 }
        if n + 1 < frases.count { withAnimation { n += 1 }; return }
        Task {
            error = await jpEnviar(jp, sync, bloque: "habla", unidad: unidad.id, item: "paso", paso: "habla")
            if error == nil { withAnimation { terminado = true } }
        }
    }
}

struct JpFraseShadowing: View {
    let frase: Jp.Frase
    let numero: Int
    let total: Int
    let unidad: String
    let seguir: (Bool) -> Void
    let alError: (String) -> Void
    @Environment(Sincronizador.self) private var sync
    @Environment(JaponesCliente.self) private var jp
    private let reconocedor = JpReconocedor.compartido
    @State private var grabando = false
    @State private var intentos: [(oido: String, nota: Double)] = []

    private var mejor: Double { intentos.map(\.nota).max() ?? 0 }
    private var aprobada: Bool { mejor >= JpHabla.umbral }
    private var agotada: Bool { intentos.count >= JpHabla.intentos }

    var body: some View {
        JpTarjeta(relleno: 24) {
            VStack(spacing: 14) {
                Text("FRASE \(numero) DE \(total)").font(.caption.bold()).tracking(1.5).foregroundStyle(Color.jpMatcha)
                Text(JpKanji.escrito(frase.ja, frase.kana)).font(.mincho(28, relativeTo: .title)).multilineTextAlignment(.center)
                    .accessibilityIdentifier("jp-frase-principal")
                if frase.ja != frase.kana { Text(JpKanji.otra(frase.ja, frase.kana)).foregroundStyle(Color.jpTintaSuave) }
                Text(frase.es).font(.subheadline).foregroundStyle(Color.jpAi)
                JpBotonAudio(texto: frase.kana)
                Text("Escucha, imita el ritmo (cada mora dura lo mismo) y las vocales largas, y luego graba.")
                    .font(.caption).foregroundStyle(Color.jpTintaSuave).multilineTextAlignment(.center)
                if !aprobada && !agotada {
                    if reconocedor.disponible {
                        Button(action: grabar) {
                            Image(systemName: grabando ? "stop.fill" : "mic.fill").font(.title)
                                .frame(width: 76, height: 76).foregroundStyle(.white)
                                .background(grabando ? Color.jpShu : Color.jpTinta, in: Circle())
                                .symbolEffect(.pulse, isActive: grabando)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(grabando ? "Parar" : "Grabar")
                        .accessibilityIdentifier("jp-grabar")
                    } else {
                        Text("El reconocimiento de voz en japonés no está disponible: repite en voz alta y califícate.")
                            .font(.footnote).multilineTextAlignment(.center).accessibilityIdentifier("jp-sin-voz")
                        HStack {
                            Button("Me costó") { guardar(false); seguir(false) }.buttonStyle(JpBotonSuave())
                            Button("Lo dije bien") { guardar(true); seguir(true) }.buttonStyle(JpBoton())
                        }
                    }
                }
                if !intentos.isEmpty {
                    VStack(spacing: 4) {
                        ForEach(Array(intentos.enumerated()), id: \.offset) { _, it in
                            HStack {
                                Text(it.oido.isEmpty ? "(nada)" : it.oido).font(.subheadline)
                                Spacer()
                                Text("\(Int(it.nota * 100)) %").bold().foregroundStyle(it.nota >= JpHabla.umbral ? Color.jpMatcha : Color.jpShu)
                            }
                        }
                    }
                    .frame(maxWidth: 360)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("jp-intentos")
                }
                if aprobada || agotada {
                    VStack(spacing: 8) {
                        Text(aprobada ? "¡Muy bien! いいですね" : "Sigue practicándola: escúchala otra vez y repítela").bold()
                        Button("Seguir →") { seguir(aprobada) }.buttonStyle(JpBoton()).accessibilityIdentifier("jp-seguir")
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("jp-resultado")
                    .accessibilityValue(aprobada ? "correcto" : "incorrecto")
                }
            }
            .frame(maxWidth: .infinity)
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("jp-shadowing")
    }

    private func guardar(_ ok: Bool) {
        Task { if let e = await jpEnviar(jp, sync, bloque: "habla", unidad: unidad, item: frase.id, correcto: ok) { alError(e) } }
    }

    private func grabar() {
        if grabando { reconocedor.parar(); return }
        grabando = true
        Task {
            defer { grabando = false }
            do {
                let alternativas = try await reconocedor.escuchar(objetivo: frase.ja)
                let nota = alternativas.flatMap { [JpTexto.parecido($0, frase.ja), JpTexto.parecido($0, frase.kana)] }.max() ?? 0
                intentos.append((alternativas.first ?? "", nota))
                if nota >= JpHabla.umbral || intentos.count >= JpHabla.intentos {
                    Efectos.compartidos.reproducir(nota >= JpHabla.umbral ? .acierto(combo: 2) : .error)
                    guardar(nota >= JpHabla.umbral)
                }
            } catch {
                alError(error.localizedDescription)
            }
        }
    }
}

// MARK: Conversación

struct JpConversacion: View {
    let unidad: Jp.Unidad
    let alTerminar: () -> Void
    static let turnosMinimos = 6
    static let turnosMaximos = 19
    @Environment(Sincronizador.self) private var sync
    @Environment(JaponesCliente.self) private var jp
    @State private var turnos: [Turno] = []
    @State private var texto = ""
    @State private var pensando = false
    @State private var logrado = false
    @State private var terminado = false
    @State private var verEs = false
    @State private var error: String?
    private let reconocedor = JpReconocedor.compartido
    @State private var grabando = false
    @State private var arrancado = false

    struct Turno: Hashable {
        let rol: String
        let texto: String
        var respuesta: Jp.RespuestaTutor?
    }

    private var turnosAlumno: Int { turnos.filter { $0.rol == "alumno" }.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if terminado {
                JpFinBloque(titulo: "お疲れさまでした", detalle: "Conversación completada con \(turnosAlumno) turnos.", seguir: alTerminar)
            } else {
                escena
                HStack {
                    Toggle("Ver traducción", isOn: $verEs).toggleStyle(.button).font(.caption).accessibilityIdentifier("jp-ver-es")
                    Spacer()
                    Text("\(turnosAlumno) / \(Self.turnosMinimos) turnos").font(.caption).foregroundStyle(Color.jpTintaSuave)
                        .accessibilityIdentifier("jp-turnos-alumno")
                }
                ForEach(Array(turnos.enumerated()), id: \.offset) { _, t in burbuja(t) }
                if pensando { Text("🦊 escribiendo…").font(.footnote).foregroundStyle(Color.jpTintaSuave).accessibilityIdentifier("jp-pensando") }
                if let error { JpAviso(texto: error) { self.error = nil } }
                if turnos.isEmpty && !pensando {
                    Button("Reintentar el saludo del tutor") { Task { await pedir([]) } }.buttonStyle(JpBoton())
                        .accessibilityIdentifier("jp-reintentar-tutor")
                }
                if logrado {
                    Text("🎯 ¡Objetivo logrado! Puedes terminar o seguir practicando.").font(.subheadline.bold())
                        .padding(10).background(Color.jpMatcha.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
                }
                if let sugerencias = turnos.last?.respuesta?.sugerencias, !sugerencias.isEmpty, turnosAlumno < Self.turnosMaximos {
                    FlujoLayout {
                        Text("Ideas:").font(.caption).foregroundStyle(Color.jpTintaSuave)
                        ForEach(sugerencias, id: \.self) { s in
                            Button(s) { texto = s }.buttonStyle(JpBotonSuave()).accessibilityIdentifier("jp-sugerencia")
                        }
                    }
                }
                if turnosAlumno < Self.turnosMaximos { entrada }
                Button(puedeTerminar ? "Terminar conversación ✓" : "Terminar (mínimo \(Self.turnosMinimos) turnos)", action: terminar)
                    .buttonStyle(JpBoton(acento: puedeTerminar)).disabled(!puedeTerminar)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .accessibilityIdentifier("jp-terminar-conversacion")
            }
        }
        .task {
            guard !arrancado else { return }
            arrancado = true
            await pedir([])
        }
    }

    private var puedeTerminar: Bool { turnosAlumno >= Self.turnosMinimos || logrado }

    private var escena: some View {
        JpTarjeta(relleno: 14) {
            DisclosureGroup("🎭 Escena: \(unidad.roleplay.rol_tutor)") {
                VStack(alignment: .leading, spacing: 6) {
                    Text(unidad.roleplay.escenario).font(.subheadline)
                    (Text("Tu objetivo: ").bold() + Text(unidad.roleplay.objetivo)).font(.subheadline)
                    FlujoLayout {
                        ForEach(unidad.roleplay.frases_clave, id: \.self) { f in
                            Text(f).font(.subheadline).padding(.horizontal, 8).padding(.vertical, 3).background(Color.jpPapel2, in: Capsule())
                        }
                    }
                }
                .padding(.top, 6)
            }
            .font(.subheadline.bold())
            .tint(Color.jpTinta)
        }
    }

    @ViewBuilder
    private func burbuja(_ t: Turno) -> some View {
        if let r = t.respuesta {
            VStack(alignment: .leading, spacing: 6) {
                if !r.correccion.isEmpty {
                    Text("✍️ \(r.correccion)").font(.subheadline).padding(10)
                        .background(Color.jpOro.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .accessibilityIdentifier("jp-correccion")
                }
                HStack(alignment: .top, spacing: 10) {
                    JpImagen(ruta: "/japones/mascota.webp") { Text("🦊").font(.title) }
                        .frame(width: 40, height: 40).clipShape(Circle())
                    VStack(alignment: .leading, spacing: 4) {
                        Text(r.kana.isEmpty ? r.ja : JpKanji.escrito(r.ja, r.kana)).font(.mincho(20, relativeTo: .title3))
                        if verEs { Text(r.es).font(.subheadline.italic()).foregroundStyle(Color.jpAi) }
                        else { DisclosureGroup("¿Qué dijo?") { Text("\(r.kana.isEmpty ? r.kana : JpKanji.otra(r.ja, r.kana))\n\(r.es)").font(.subheadline) }.font(.caption).tint(Color.jpTintaSuave) }
                        JpBotonAudio(texto: r.kana.isEmpty ? r.ja : r.kana, compacto: true)
                    }
                }
                .padding(12)
                .frame(maxWidth: 520, alignment: .leading)
                .background(Color.jpTarjeta, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.jpBorde))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("jp-mensaje-tutor")
            }
        } else {
            Text(t.texto).font(.mincho(19)).padding(.horizontal, 14).padding(.vertical, 9)
                .foregroundStyle(Color.jpPapel).background(Color.jpTinta, in: RoundedRectangle(cornerRadius: 16))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityIdentifier("jp-mensaje-alumno")
        }
    }

    private var entrada: some View {
        HStack(spacing: 8) {
            TextField("Responde en japonés…", text: $texto)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .padding(12).background(Color.jpTarjeta, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.jpBorde, lineWidth: 1.5))
                .disabled(pensando)
                .onSubmit { Task { await enviar() } }
                .onChange(of: texto) { jp.marcarInteraccion() }
                .accessibilityIdentifier("jp-chat-entrada")
            if reconocedor.disponible {
                Button(action: microfono) {
                    Image(systemName: "mic.fill").frame(width: 44, height: 44)
                        .foregroundStyle(grabando ? .white : Color.jpTinta)
                        .background(grabando ? Color.jpShu : Color.jpTarjeta, in: Circle())
                        .overlay(Circle().stroke(Color.jpBorde))
                }
                .buttonStyle(.plain).disabled(pensando).accessibilityLabel("Hablar")
            }
            Button("Enviar") { Task { await enviar() } }.buttonStyle(JpBoton())
                .disabled(pensando || texto.trimmingCharacters(in: .whitespaces).isEmpty || turnos.count % 2 == 0)
                .accessibilityIdentifier("jp-enviar")
        }
    }

    private func pedir(_ historial: [Turno]) async -> Bool {
        pensando = true
        defer { pensando = false }
        do {
            let r = try await jp.tutor(sync, unidad: unidad.id, mensajes: historial.map { Jp.Mensaje(rol: $0.rol, texto: $0.texto) })
            turnos = historial + [Turno(rol: "tutor", texto: r.ja, respuesta: r)]
            if r.terminado { logrado = true }
            Task { await JpReproductor.compartido.reproducir(r.kana.isEmpty ? r.ja : r.kana, con: sync) }
            return true
        } catch {
            self.error = "El tutor no respondió: \(error.localizedDescription)"
            return false
        }
    }

    private func enviar() async {
        let t = texto.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty, !pensando, turnos.count % 2 == 1 else { return }
        let antes = turnos
        let historial = turnos + [Turno(rol: "alumno", texto: String(t.prefix(400)))]
        turnos = historial
        texto = ""
        if await pedir(historial) {
            if let e = await jpEnviar(jp, sync, bloque: "conversacion", unidad: unidad.id, item: "turno") { error = e }
        } else {
            turnos = antes  // se deshace para reintentar
            texto = t
        }
    }

    private func microfono() {
        if grabando { reconocedor.parar(); return }
        grabando = true
        Task {
            defer { grabando = false }
            do {
                let oido = try await reconocedor.escuchar(objetivo: turnos.last?.respuesta?.sugerencias.first ?? "はい")
                texto = texto.isEmpty ? (oido.first ?? "") : texto + " " + (oido.first ?? "")
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    private func terminar() {
        Task {
            error = await jpEnviar(jp, sync, bloque: "conversacion", unidad: unidad.id, item: "paso", paso: "conversacion")
            if error == nil { withAnimation { terminado = true } }
        }
    }
}

// MARK: Lectura

struct JpLectura: View {
    let unidad: Jp.Unidad
    let alTerminar: () -> Void
    @Environment(Sincronizador.self) private var sync
    @Environment(JaponesCliente.self) private var jp
    @State private var verKana = false
    @State private var abiertas: Set<Int> = []
    @State private var preguntas = false
    @State private var respuestas: [Int: Int] = [:]
    @State private var terminado = false
    @State private var error: String?
    @AppStorage(JpModoAyuda.clave) private var modoCrudo = JpModoAyuda.kana.rawValue
    private var modo: JpModoAyuda { JpModoAyuda(rawValue: modoCrudo) ?? .kana }

    var body: some View {
        let l = unidad.lectura
        VStack(alignment: .leading, spacing: 14) {
            if terminado {
                let bien = respuestas.filter { l.preguntas[$0.key].correcta == $0.value }.count
                JpFinBloque(titulo: "Lectura completada", detalle: "\(bien) de \(l.preguntas.count) preguntas bien.", seguir: alTerminar)
            } else {
                if let error { JpAviso(texto: error) { self.error = nil } }
                JpTarjeta(relleno: 22) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text(l.titulo).font(.mincho(24, relativeTo: .title2))
                            Spacer()
                            Button("🔊 Todo") {
                                Task { await JpReproductor.compartido.reproducir(l.parrafos.map(\.kana).joined(), con: sync) }
                            }
                            .buttonStyle(JpBotonSuave()).accessibilityIdentifier("jp-leer-todo")
                        }
                        Toggle("Ver kana", isOn: $verKana).font(.caption).accessibilityIdentifier("jp-ver-kana")
                        ForEach(Array(l.parrafos.enumerated()), id: \.offset) { i, p in
                            VStack(alignment: .leading, spacing: 4) {
                                Button {
                                    if abiertas.contains(i) { abiertas.remove(i) } else { abiertas.insert(i) }
                                } label: {
                                    Text(JpKanji.escrito(p.ja, p.kana)).font(.mincho(21, relativeTo: .title3)).multilineTextAlignment(.leading).foregroundStyle(Color.jpTinta)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("jp-frase-lectura")
                                if verKana, JpKanji.escrito(p.ja, p.kana) == p.ja, p.ja != p.kana { Text(p.kana).font(.subheadline).foregroundStyle(Color.jpTintaSuave) }
                                if abiertas.contains(i) {
                                    HStack { JpBotonAudio(texto: p.kana, compacto: true); Text(p.es).font(.subheadline.italic()).foregroundStyle(Color.jpAi) }
                                }
                            }
                        }
                        Text("Lee primero sin ayuda. Toca una frase solo si te atascas.").font(.caption).foregroundStyle(Color.jpTintaSuave)
                    }
                }
                .accessibilityElement(children: .contain).accessibilityIdentifier("jp-lectura")
                if !preguntas {
                    Button("Responder preguntas →") { withAnimation { preguntas = true } }.buttonStyle(JpBoton())
                        .frame(maxWidth: .infinity, alignment: .trailing).accessibilityIdentifier("jp-a-preguntas")
                } else {
                    JpTarjeta {
                        VStack(alignment: .leading, spacing: 16) {
                            HStack { Text("PREGUNTAS").font(.caption.bold()).tracking(1.5).foregroundStyle(Color.jpTintaSuave); Spacer(); JpSelectorAyuda() }
                            ForEach(Array(l.preguntas.enumerated()), id: \.offset) { i, q in
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("\(i + 1). \(modo.texto(kana: q.pregunta_kana ?? q.pregunta, es: q.pregunta))")
                                        .font(modo == .kana ? .mincho(19, relativeTo: .headline) : .body.bold())
                                        .accessibilityIdentifier("jp-pregunta-\(i)")
                                    ForEach(q.opciones.indices, id: \.self) { k in
                                        JpOpcion(texto: modo.texto(kana: q.opciones_kana?[safe: k] ?? q.opciones[k], es: q.opciones[k]),
                                                 estado: respuestas[i] == nil ? .neutra : k == q.correcta ? .bien : k == respuestas[i] ? .mal : .neutra,
                                                 japones: modo == .kana) {
                                            guard respuestas[i] == nil else { return }
                                            respuestas[i] = k
                                            Task {
                                                if let e = await jpEnviar(jp, sync, bloque: "lectura", unidad: unidad.id, item: "pregunta-\(i)",
                                                                          correcto: k == q.correcta) { error = e }
                                            }
                                        }
                                        .accessibilityIdentifier("jp-pregunta-\(i)-opcion")
                                    }
                                }
                            }
                            Button("Terminar lectura ✓") {
                                Task {
                                    error = await jpEnviar(jp, sync, bloque: "lectura", unidad: unidad.id, item: "paso", paso: "lectura")
                                    if error == nil { withAnimation { terminado = true } }
                                }
                            }
                            .buttonStyle(JpBoton()).disabled(respuestas.count < l.preguntas.count)
                            .frame(maxWidth: .infinity, alignment: .trailing).accessibilityIdentifier("jp-terminar-lectura")
                        }
                    }
                }
            }
        }
    }
}

// MARK: Escritura

struct JpEscritura: View {
    let unidad: Jp.Unidad
    let trazos: [String: [String]]
    let alTerminar: () -> Void
    @Environment(Sincronizador.self) private var sync
    @Environment(JaponesCliente.self) private var jp
    @State private var n = 0
    @State private var bien = 0
    @State private var terminado = false
    @State private var error: String?

    private var total: Int { unidad.kanji.count + unidad.escritura.count }

    var body: some View {
        VStack(spacing: 14) {
            if terminado {
                JpFinBloque(titulo: "Escritura completada", detalle: "\(bien) de \(total) bien.", seguir: alTerminar)
            } else {
                JpBarra(progreso: Double(n) / Double(total), color: .jpTinta)
                if let error { JpAviso(texto: error) { self.error = nil } }
                if n < unidad.kanji.count {
                    let k = unidad.kanji[n]
                    JpTrazoVista(kanji: k, trazos: trazos[k.k] ?? [], responder: { responder("kanji-\(k.k)", $0) }, seguir: avanzar).id("k\(n)")
                } else {
                    let i = n - unidad.kanji.count
                    JpTraduccion(tarea: unidad.escritura[i], numero: i + 1, total: unidad.escritura.count,
                                 responder: { responder("traduccion-\(i)", $0) }, seguir: avanzar).id("w\(n)")
                }
            }
        }
    }

    private func responder(_ item: String, _ ok: Bool) {
        if ok { bien += 1 }
        Task { if let e = await jpEnviar(jp, sync, bloque: "escritura", unidad: unidad.id, item: item, correcto: ok) { error = e } }
    }

    private func avanzar() {
        if n + 1 < total { withAnimation { n += 1 }; return }
        Task {
            error = await jpEnviar(jp, sync, bloque: "escritura", unidad: unidad.id, item: "paso", paso: "escritura")
            if error == nil { withAnimation { terminado = true } }
        }
    }
}

struct JpTrazoVista: View {
    let kanji: Jp.Kanji
    let trazos: [String]
    let responder: (Bool) -> Void
    let seguir: () -> Void
    @State private var dibujo = PKDrawing()
    @State private var animacion = 0
    @State private var progreso: Double = 0
    @State private var guia = true
    @State private var calificado = false

    var body: some View {
        JpTarjeta {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("KANJI · \(trazos.count) TRAZOS").font(.caption.bold()).tracking(1.5).foregroundStyle(Color.jpTintaSuave)
                    Spacer()
                    Text("\(kanji.es) · \(kanji.lecturas)").font(.subheadline.bold())
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 14) { modelo; lienzo }
                    VStack(spacing: 14) { modelo; lienzo }
                }
                HStack {
                    Button("Borrar") { dibujo = PKDrawing() }.buttonStyle(JpBotonSuave())
                    Toggle("Guía", isOn: $guia).toggleStyle(.button).font(.caption)
                    Spacer()
                    Text("\(kanji.ejemplo.ja)（\(kanji.ejemplo.kana)）· \(kanji.ejemplo.es)").font(.caption).foregroundStyle(Color.jpTintaSuave)
                }
                if !calificado {
                    HStack {
                        Spacer()
                        Button("Me salió mal") { calificado = true; responder(false) }.buttonStyle(JpBotonSuave())
                        Button("Me salió bien") { calificado = true; responder(true) }.buttonStyle(JpBoton()).accessibilityIdentifier("jp-trazo-bien")
                    }
                } else {
                    Button("Seguir →", action: seguir).buttonStyle(JpBoton()).frame(maxWidth: .infinity, alignment: .trailing)
                        .accessibilityIdentifier("jp-seguir")
                }
            }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("jp-trazo")
    }

    /// Orden de trazos animado (KanjiVG): el primero en bermellón.
    private var modelo: some View {
        ZStack(alignment: .bottomTrailing) {
            cuadricula
            if trazos.isEmpty {
                Text(kanji.k).font(.mincho(150)).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                GeometryReader { g in
                    let escala = min(g.size.width, g.size.height) / 109
                    ZStack {
                        ForEach(trazos.indices, id: \.self) { i in
                            JpTrazo.camino(trazos[i])
                                .trim(from: 0, to: min(1, max(0, progreso - Double(i))))
                                .stroke(i == 0 ? Color.jpShu : Color.jpTinta, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                        }
                    }
                    .frame(width: 109, height: 109)
                    .scaleEffect(escala, anchor: .topLeading)
                }
                .id(animacion)
            }
            Button("↻ Ver otra vez") { animar() }.buttonStyle(JpBotonSuave()).font(.caption).padding(8)
        }
        .aspectRatio(1, contentMode: .fit)
        .background(Color.jpTarjeta, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.jpBorde))
        .onAppear(perform: animar)
        .accessibilityElement(children: .contain).accessibilityIdentifier("jp-modelo")
    }

    private var lienzo: some View {
        ZStack {
            cuadricula
            if guia { Text(kanji.k).font(.mincho(150)).opacity(0.1).allowsHitTesting(false) }
            JpLienzo(dibujo: $dibujo).accessibilityIdentifier("jp-lienzo")
        }
        .aspectRatio(1, contentMode: .fit)
        .background(Color.jpTarjeta, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.jpTinta, lineWidth: 2))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var cuadricula: some View {
        GeometryReader { g in
            Path { p in
                p.move(to: CGPoint(x: g.size.width / 2, y: 0)); p.addLine(to: CGPoint(x: g.size.width / 2, y: g.size.height))
                p.move(to: CGPoint(x: 0, y: g.size.height / 2)); p.addLine(to: CGPoint(x: g.size.width, y: g.size.height / 2))
            }
            .stroke(Color.jpBorde, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
        }
        .allowsHitTesting(false)
    }

    private func animar() {
        progreso = 0
        animacion += 1
        withAnimation(.linear(duration: 0.65 * Double(max(1, trazos.count)))) { progreso = Double(trazos.count) }
    }
}

/// Lienzo de PencilKit: dedo o Apple Pencil, tinta negra.
struct JpLienzo: UIViewRepresentable {
    @Binding var dibujo: PKDrawing

    func makeUIView(context: Context) -> PKCanvasView {
        let v = PKCanvasView()
        v.drawingPolicy = .anyInput
        v.tool = PKInkingTool(.pen, color: .label, width: 14)
        v.backgroundColor = .clear
        v.isOpaque = false
        v.delegate = context.coordinator
        return v
    }

    func updateUIView(_ v: PKCanvasView, context: Context) {
        if v.drawing != dibujo { v.drawing = dibujo }
    }

    func makeCoordinator() -> Coordinador { Coordinador(self) }

    final class Coordinador: NSObject, PKCanvasViewDelegate {
        let padre: JpLienzo
        init(_ padre: JpLienzo) { self.padre = padre }
        func canvasViewDrawingDidChange(_ v: PKCanvasView) { padre.dibujo = v.drawing }
    }
}

struct JpTraduccion: View {
    @Environment(JaponesCliente.self) private var jp
    let tarea: Jp.Tarea
    let numero: Int
    let total: Int
    let responder: (Bool) -> Void
    let seguir: () -> Void
    @State private var texto = ""
    @State private var resultado: Bool?
    private static let soloKana = /^[぀-ヿ\s、。？！ー]+$/

    var body: some View {
        JpTarjeta {
            VStack(alignment: .leading, spacing: 14) {
                Text("TRADUCE AL JAPONÉS · \(numero) DE \(total)").font(.caption.bold()).tracking(1.5).foregroundStyle(Color.jpTintaSuave)
                Text("«\(tarea.es)»").font(.title2.bold())
                TextField("En kana, kanji o romaji", text: $texto)
                    .font(.title3).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .padding(12).background(Color.jpTarjeta, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.jpBorde, lineWidth: 1.5))
                    .disabled(resultado != nil).onSubmit(comprobar)
                    .onChange(of: texto) { jp.marcarInteraccion() }
                    .accessibilityIdentifier("jp-traduccion-entrada")
                if resultado == nil {
                    Button("Comprobar", action: comprobar).buttonStyle(JpBoton()).disabled(texto.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("jp-comprobar")
                } else {
                    let kana = tarea.respuestas.first { $0.wholeMatch(of: Self.soloKana) != nil } ?? tarea.respuestas[0]
                    VStack(alignment: .leading, spacing: 6) {
                        Text(resultado == true ? "¡Correcto! 正解" : "Respuesta esperada:").bold()
                        if resultado == false { JpDiferencias(respuesta: texto, correctas: tarea.respuestas) }
                        JpFrase(ja: tarea.respuestas[0], kana: kana, es: tarea.es, verEs: false)
                    }
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background((resultado == true ? Color.jpMatcha : Color.jpShu).opacity(0.13), in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("jp-resultado")
                    .accessibilityValue(resultado == true ? "correcto" : "incorrecto")
                    Button("Seguir →", action: seguir).buttonStyle(JpBoton()).frame(maxWidth: .infinity, alignment: .trailing)
                        .accessibilityIdentifier("jp-seguir")
                }
            }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("jp-traduccion")
    }

    private func comprobar() {
        guard resultado == nil, !texto.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        let ok = JpTexto.coincide(texto, tarea.respuestas)
        withAnimation { resultado = ok }
        Efectos.compartidos.reproducir(ok ? .acierto(combo: 1) : .error)
        responder(ok)
    }
}
