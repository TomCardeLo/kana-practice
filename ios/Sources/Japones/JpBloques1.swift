import SwiftUI

// Bloques de la sesión, parte 1: repaso espaciado, lección y escucha (mismo comportamiento que la web).

/// Envía un evento y devuelve el error como texto (para mostrarlo), o nil si salió bien.
@MainActor
func jpEnviar(_ jp: JaponesCliente, _ sync: Sincronizador, bloque: String, unidad: String? = nil, item: String? = nil,
                    correcto: Bool? = nil, calificacion: Int? = nil, paso: String? = nil) async -> String? {
    do {
        try await jp.registrar(sync, bloque: bloque, unidad: unidad, item: item, correcto: correcto, calificacion: calificacion, paso: paso)
        return nil
    } catch {
        return error.localizedDescription
    }
}

// MARK: Repaso

struct JpRepaso: View {
    let cola: [Jp.TarjetaDeHoy]
    let nuevasPausadas: Bool
    let alTerminar: () -> Void
    @Environment(Sincronizador.self) private var sync
    @Environment(JaponesCliente.self) private var jp
    @State private var pendientes: [Jp.TarjetaDeHoy] = []
    @State private var i = 0
    @State private var revelada = false
    @State private var enviando = false
    @State private var hechas = 0
    @State private var error: String?
    @State private var iniciado = false

    var body: some View {
        VStack(spacing: 14) {
            if i >= pendientes.count {
                JpFinBloque(titulo: hechas > 0 ? "おつかれさま。Repaso terminado" : "Estás al día",
                            detalle: (hechas > 0 ? "Repasaste \(hechas) tarjetas." : "No hay tarjetas pendientes por ahora.")
                                + (nuevasPausadas ? " Las nuevas están en pausa hasta bajar la cola de pendientes." : ""),
                            seguir: alTerminar)
                    .accessibilityElement(children: .contain).accessibilityIdentifier("jp-repaso-fin")
            } else {
                let actual = pendientes[i]
                HStack {
                    Text("\(i + 1) / \(pendientes.count)").font(.caption.monospacedDigit()).accessibilityIdentifier("jp-repaso-progreso")
                    Spacer()
                    Text(etiqueta(actual)).font(.caption.bold()).padding(.horizontal, 8).padding(.vertical, 2)
                        .background(actual.nueva ? Color.jpOro : Color.jpPapel2, in: Capsule())
                        .foregroundStyle(actual.nueva ? .white : Color.jpTinta)
                }
                tarjeta(actual).id("\(actual.tarjeta.item)-\(i)").transition(.push(from: .trailing))
                if let error { JpAviso(texto: error) { self.error = nil } }
                if !revelada {
                    Button("Mostrar respuesta") { revelar(actual) }.buttonStyle(JpBoton()).frame(maxWidth: .infinity)
                        .accessibilityIdentifier("jp-revelar")
                } else {
                    HStack(spacing: 8) {
                        calificar(1, "Otra vez", .jpShu, actual)
                        calificar(2, "Difícil", .jpOro, actual)
                        calificar(3, "Bien", .jpMatcha, actual)
                        calificar(4, "Fácil", .jpAi, actual)
                    }
                }
                Text("Sé honesto contigo: «Otra vez» si no lo recordaste.").font(.caption2).foregroundStyle(Color.jpTintaSuave)
            }
        }
        .onAppear {
            guard !iniciado else { return }
            iniciado = true
            pendientes = cola
            if let primera = cola.first, primera.tarjeta.tipo == "f" { sonar(primera.tarjeta.audio) }
        }
    }

    private func etiqueta(_ t: Jp.TarjetaDeHoy) -> String {
        t.nueva ? "Nueva" : t.produccion ? "Dilo en japonés" : t.tarjeta.tipo == "f" ? "Frase" : t.tarjeta.tipo == "k" ? "Kanji" : "Palabra"
    }

    private func sonar(_ texto: String) {
        Task { await JpReproductor.compartido.reproducir(texto, con: sync) }
    }

    private func revelar(_ t: Jp.TarjetaDeHoy) {
        withAnimation { revelada = true }
        if t.tarjeta.tipo != "f" { sonar(t.tarjeta.audio) }
    }

    private func calificar(_ c: Int, _ texto: String, _ color: Color, _ t: Jp.TarjetaDeHoy) -> some View {
        Button {
            guard !enviando else { return }
            enviando = true
            Task {
                error = await jpEnviar(jp, sync, bloque: "repaso", unidad: t.tarjeta.unidad, item: t.tarjeta.item, correcto: c > 1, calificacion: c)
                if error == nil {
                    if c == 1 { pendientes.append(Jp.TarjetaDeHoy(tarjeta: t.tarjeta, nueva: false, produccion: t.produccion)) }
                    hechas += 1
                    withAnimation { i += 1; revelada = false }
                    if i < pendientes.count, pendientes[i].tarjeta.tipo == "f" { sonar(pendientes[i].tarjeta.audio) }
                }
                enviando = false
            }
        } label: {
            Text(texto).font(.subheadline.bold()).frame(maxWidth: .infinity).padding(.vertical, 14)
                .foregroundStyle(color)
                .background(Color.jpTarjeta, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(color, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .disabled(enviando)
        .accessibilityIdentifier("jp-calificar-\(c)")
    }

    private func tarjeta(_ t: Jp.TarjetaDeHoy) -> some View {
        JpTarjeta(relleno: 26) {
            VStack(spacing: 12) {
                if let p = t.tarjeta.palabra {
                    if t.produccion { Text(p.es).font(.title.bold()) } else { Text(JpKanji.escrito(p.ja, p.kana)).font(.mincho(56, relativeTo: .largeTitle)).accessibilityIdentifier("jp-tarjeta-frente") }
                } else if let k = t.tarjeta.kanji {
                    Text(k.k).font(.mincho(96, relativeTo: .largeTitle))
                } else if let f = t.tarjeta.frase {
                    Text(JpKanji.escrito(f.ja, f.kana)).font(.mincho(28, relativeTo: .title)).multilineTextAlignment(.center)
                        .accessibilityIdentifier("jp-tarjeta-frente")
                    JpBotonAudio(texto: f.kana)
                }
                if revelada {
                    Divider()
                    VStack(spacing: 6) {
                        if let p = t.tarjeta.palabra {
                            if t.produccion { Text(JpKanji.escrito(p.ja, p.kana)).font(.mincho(44, relativeTo: .largeTitle)) }
                            if p.ja != p.kana { Text(JpKanji.otra(p.ja, p.kana)).font(.title3) }
                            if !t.produccion { Text(p.es).font(.title2.bold()) }
                            JpBotonAudio(texto: p.kana)
                        } else if let k = t.tarjeta.kanji {
                            Text(k.lecturas).font(.title3)
                            Text(k.es).font(.title2.bold())
                            Text("\(k.ejemplo.ja)（\(k.ejemplo.kana)）· \(k.ejemplo.es)").font(.footnote).foregroundStyle(Color.jpTintaSuave)
                            JpBotonAudio(texto: k.ejemplo.kana)
                        } else if let f = t.tarjeta.frase {
                            if f.ja != f.kana { Text(JpKanji.otra(f.ja, f.kana)).font(.body) }
                            Text(f.es).font(.title3.bold())
                        }
                    }
                    .multilineTextAlignment(.center)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("jp-respuesta")
                }
            }
            .frame(maxWidth: .infinity, minHeight: 240)
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("jp-tarjeta")
    }
}

// MARK: Lección

struct JpLeccion: View {
    let unidad: Jp.Unidad
    let alTerminar: () -> Void
    @Environment(Sincronizador.self) private var sync
    @Environment(JaponesCliente.self) private var jp
    private enum Paso: Hashable { case teoria(Int), ejercicio(Int, repaso: Bool) }
    @State private var pasos: [Paso] = []
    @State private var n = 0
    @State private var aciertos = 0
    @State private var terminado = false
    @State private var error: String?

    var body: some View {
        VStack(spacing: 14) {
            if terminado {
                JpFinBloque(titulo: "Lección completada", detalle: "\(aciertos) de \(unidad.ejercicios.count) ejercicios bien a la primera.", seguir: alTerminar)
            } else if n < pasos.count {
                JpBarra(progreso: Double(n) / Double(pasos.count))
                if let error { JpAviso(texto: error) { self.error = nil } }
                switch pasos[n] {
                case let .teoria(i): teoria(unidad.gramatica[i], i).id("t\(i)")
                case let .ejercicio(i, repaso): JpEjercicioVista(ej: unidad.ejercicios[i], repaso: repaso, responder: { responder(i, repaso, $0) }, seguir: avanzar).id("e\(n)")
                }
            }
        }
        .onAppear {
            if pasos.isEmpty {
                pasos = unidad.gramatica.indices.map { .teoria($0) } + unidad.ejercicios.indices.map { .ejercicio($0, repaso: false) }
            }
        }
    }

    private func teoria(_ g: Jp.Punto, _ i: Int) -> some View {
        JpTarjeta {
            VStack(alignment: .leading, spacing: 12) {
                Text("GRAMÁTICA \(i + 1) DE \(unidad.gramatica.count)").font(.caption.bold()).tracking(1.5).foregroundStyle(Color.jpShu)
                Text(g.patron).font(.mincho(30, relativeTo: .largeTitle))
                Text(g.explicacion)
                if let nota = g.nota_hispano {
                    (Text("Ojo, hispanohablante: ").bold() + Text(nota)).font(.subheadline)
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.jpOro.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                }
                ForEach(g.ejemplos) { e in
                    HStack(spacing: 10) {
                        JpBotonAudio(texto: e.kana, compacto: true)
                        JpFrase(ja: e.ja, kana: e.kana, es: e.es)
                    }
                    .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.jpPapel2, in: RoundedRectangle(cornerRadius: 12))
                }
                Button("Entendido →", action: avanzar).buttonStyle(JpBoton()).frame(maxWidth: .infinity, alignment: .trailing)
                    .accessibilityIdentifier("jp-seguir")
            }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("jp-teoria")
    }

    private func responder(_ i: Int, _ repaso: Bool, _ ok: Bool) {
        if ok && !repaso { aciertos += 1 }
        if !ok && !repaso { pasos.append(.ejercicio(i, repaso: true)) }
        Task { if let e = await jpEnviar(jp, sync, bloque: "leccion", unidad: unidad.id, item: "ej-\(i)", correcto: ok) { error = e } }
    }

    private func avanzar() {
        if n + 1 < pasos.count { withAnimation { n += 1 }; return }
        Task {
            error = await jpEnviar(jp, sync, bloque: "leccion", unidad: unidad.id, item: "paso", paso: "leccion")
            if error == nil { withAnimation { terminado = true } }
        }
    }
}

struct JpEjercicioVista: View {
    let ej: Jp.Ejercicio
    let repaso: Bool
    let responder: (Bool) -> Void
    let seguir: () -> Void
    @State private var elegida: Int?
    @State private var orden: [Int] = []
    @State private var fichas: [(f: String, i: Int)] = []
    @State private var resultado: Bool?
    @AppStorage(JpModoAyuda.clave) private var modoCrudo = JpModoAyuda.kana.rawValue
    private var modo: JpModoAyuda { JpModoAyuda(rawValue: modoCrudo) ?? .kana }
    private func ver(_ t: String) -> String {
        modo == .romaji && t.allSatisfy({ ("\u{3040}" ... "\u{30FF}").contains($0) }) ? JpTexto.aRomaji(t) : t
    }
    /// Kanji graduales: si el ejercicio lleva kanji aún no estudiados (o se pide romaji), va entero en kana.
    private var enKana: Bool {
        if modo == .romaji { return true }
        switch ej {
        case let .hueco(frase, _, opciones, _, _, fraseKana, opcionesKana):
            let ja = frase + opciones.joined()
            return JpKanji.escrito(ja, fraseKana + opcionesKana.joined()) != ja
        case let .ordenar(_, _, solucion, _, solucionKana):
            return JpKanji.escrito(solucion.joined(), solucionKana.joined()) != solucion.joined()
        }
    }

    var body: some View {
        JpTarjeta {
            VStack(alignment: .leading, spacing: 14) {
                ViewThatFits(in: .horizontal) {
                    HStack { etiqueta; Spacer(); JpSelectorAyuda() }
                    VStack(alignment: .leading) { etiqueta; JpSelectorAyuda() }
                }
                if modo == .es {
                    Text("«\(ej.es)»").font(.subheadline).foregroundStyle(Color.jpAi).accessibilityIdentifier("jp-pista")
                } else {
                    Text("Lee el japonés. Si necesitas la pista, cambia a «Español».").font(.caption).foregroundStyle(Color.jpTintaSuave)
                }
                switch ej {
                case let .hueco(fraseJa, _, opcionesJa, correcta, explicacion, fraseKana, opcionesKana):
                    let frase = enKana ? fraseKana : fraseJa
                    let opciones = enKana ? opcionesKana : opcionesJa
                    Text(frase.replacingOccurrences(of: "＿＿", with: elegida.map { "［\(opciones[$0])］" } ?? "＿＿"))
                        .font(.mincho(24, relativeTo: .title2))
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        ForEach(opciones.indices, id: \.self) { k in
                            JpOpcion(texto: ver(opciones[k]), estado: resultado == nil ? .neutra : k == correcta ? .bien : k == elegida ? .mal : .neutra, japones: true) {
                                guard resultado == nil else { return }
                                elegida = k
                                comprobar(k == correcta)
                            }
                            .accessibilityIdentifier("jp-opcion")
                        }
                    }
                    if resultado != nil { resultadoVista(explicacion: explicacion, correcta: nil, audio: nil) }
                case let .ordenar(_, piezasJa, solucionJa, piezasKana, solucionKana):
                    let piezas = enKana ? piezasKana : piezasJa
                    FlujoLayout {
                        ForEach(Array(orden.enumerated()), id: \.offset) { pos, k in
                            ficha(ver(piezas[k])) { if resultado == nil { orden.remove(at: pos) } }
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                    .padding(8)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(style: StrokeStyle(lineWidth: 1.5, dash: [5])).foregroundStyle(Color.jpBorde))
                    FlujoLayout {
                        ForEach(fichas.filter { !orden.contains($0.i) }, id: \.i) { x in
                            ficha(ver(piezas[x.i])) { if resultado == nil { orden.append(x.i) } }.accessibilityIdentifier("jp-ficha")
                        }
                    }
                    if resultado == nil {
                        Button("Comprobar") { comprobar(orden.map { piezasJa[$0] }.joined() == solucionJa.joined()) }
                            .buttonStyle(JpBoton()).disabled(orden.count != piezas.count).accessibilityIdentifier("jp-comprobar")
                    } else {
                        resultadoVista(explicacion: nil, correcta: (enKana ? solucionKana : solucionJa).joined(), audio: solucionKana.joined())
                    }
                }
                if resultado != nil {
                    Button("Seguir →", action: seguir).buttonStyle(JpBoton()).frame(maxWidth: .infinity, alignment: .trailing)
                        .accessibilityIdentifier("jp-seguir")
                }
            }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("jp-ejercicio")
        .onAppear {
            if case let .ordenar(_, piezas, _, _, _) = ej, fichas.isEmpty { fichas = piezas.enumerated().map { ($1, $0) }.shuffled() }
        }
    }

    private var titulo: String {
        if case .hueco = ej { return "COMPLETA EL HUECO" }
        return "ORDENA LA FRASE"
    }

    private var etiqueta: some View {
        Text(titulo + (repaso ? " · repaso del error" : "")).font(.caption.bold()).tracking(1.5).foregroundStyle(Color.jpShu)
    }

    private func ficha(_ texto: String, accion: @escaping () -> Void) -> some View {
        Button(action: accion) {
            Text(texto).font(.mincho(20)).padding(.horizontal, 12).padding(.vertical, 8)
                .foregroundStyle(Color.jpTinta)
                .background(Color.jpTarjeta, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.jpBorde, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }

    private func comprobar(_ ok: Bool) {
        withAnimation { resultado = ok }
        Efectos.compartidos.reproducir(ok ? .acierto(combo: 1) : .error)
        responder(ok)
    }

    private func resultadoVista(explicacion: String?, correcta: String?, audio: String?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(resultado == true ? "¡Correcto! 正解" : "No del todo").bold()
            if let explicacion { Text(explicacion).font(.subheadline) }
            if modo != .es { Text("«\(ej.es)»").font(.subheadline).foregroundStyle(Color.jpAi) }
            if let correcta {
                if resultado == false { Text("Correcto: \(correcta)").font(.mincho(18)) }
                if let audio { JpBotonAudio(texto: audio, compacto: true) }
            }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background((resultado == true ? Color.jpMatcha : Color.jpShu).opacity(0.13), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("jp-resultado")
        .accessibilityValue(resultado == true ? "correcto" : "incorrecto")
    }
}

// MARK: Escucha

struct JpEscucha: View {
    let unidad: Jp.Unidad
    let alTerminar: () -> Void
    static let dictados = 4
    @Environment(Sincronizador.self) private var sync
    @Environment(JaponesCliente.self) private var jp
    @State private var frases: [Jp.Frase] = []
    @State private var n = 0
    @State private var aciertos = 0
    @State private var terminado = false
    @State private var error: String?

    private var total: Int { unidad.dialogo.lineas.count + frases.count }

    var body: some View {
        VStack(spacing: 14) {
            if terminado {
                JpFinBloque(titulo: "Escucha completada", detalle: "\(aciertos) de \(total) bien.", seguir: alTerminar)
            } else if !frases.isEmpty {
                JpBarra(progreso: Double(n) / Double(total), color: .jpAi)
                if let error { JpAviso(texto: error) { self.error = nil } }
                if n < unidad.dialogo.lineas.count {
                    JpLineaEscucha(dialogo: unidad.dialogo, i: n, responder: { responder("dialogo-\(n)", $0) }, seguir: avanzar).id("l\(n)")
                } else {
                    let f = frases[n - unidad.dialogo.lineas.count]
                    JpDictado(frase: f, numero: n - unidad.dialogo.lineas.count + 1, total: frases.count,
                              responder: { responder("dictado-\(f.id)", $0) }, seguir: avanzar).id("d\(n)")
                }
            }
        }
        .onAppear { if frases.isEmpty { frases = Array(unidad.frases.shuffled().prefix(Self.dictados)) } }
    }

    private func responder(_ item: String, _ ok: Bool) {
        if ok { aciertos += 1 }
        Efectos.compartidos.reproducir(ok ? .acierto(combo: 1) : .error)
        Task { if let e = await jpEnviar(jp, sync, bloque: "escucha", unidad: unidad.id, item: item, correcto: ok) { error = e } }
    }

    private func avanzar() {
        if n + 1 < total { withAnimation { n += 1 }; return }
        Task {
            error = await jpEnviar(jp, sync, bloque: "escucha", unidad: unidad.id, item: "paso", paso: "escucha")
            if error == nil { withAnimation { terminado = true } }
        }
    }
}

struct JpLineaEscucha: View {
    let dialogo: Jp.Dialogo
    let i: Int
    let responder: (Bool) -> Void
    let seguir: () -> Void
    @State private var opciones: [Int] = []
    @State private var elegida: Int?
    @AppStorage(JpModoAyuda.clave) private var modoCrudo = JpModoAyuda.kana.rawValue
    private var modo: JpModoAyuda { JpModoAyuda(rawValue: modoCrudo) ?? .kana }

    var body: some View {
        let linea = dialogo.lineas[i]
        JpTarjeta {
            VStack(alignment: .leading, spacing: 14) {
                ViewThatFits(in: .horizontal) {
                    HStack { titulo; Spacer(); JpSelectorAyuda() }
                    VStack(alignment: .leading) { titulo; JpSelectorAyuda() }
                }
                // El hablante entero a la izquierda, el audio (pequeño) a la derecha y la consigna debajo.
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(linea.hablante).font(.mincho(18)).padding(.horizontal, 14).padding(.vertical, 6)
                            .background(Color.jpPapel2, in: Capsule()).accessibilityIdentifier("jp-hablante")
                        Spacer()
                        JpBotonAudio(texto: linea.kana, compacto: true)
                    }
                    Text("Escucha (las veces que quieras) y elige qué dijo.").font(.footnote).foregroundStyle(Color.jpTintaSuave)
                }
                ForEach(opciones, id: \.self) { j in
                    JpOpcion(texto: modo.texto(kana: dialogo.lineas[j].kana, es: dialogo.lineas[j].es),
                             estado: elegida == nil ? .neutra : j == i ? .bien : j == elegida ? .mal : .neutra, japones: modo == .kana) {
                        guard elegida == nil else { return }
                        elegida = j
                        responder(j == i)
                    }
                    .accessibilityIdentifier("jp-opcion")
                }
                if elegida != nil {
                    JpFrase(ja: linea.ja, kana: linea.kana, es: linea.es)  // tras responder, siempre el significado
                    Button("Seguir →", action: seguir).buttonStyle(JpBoton()).frame(maxWidth: .infinity, alignment: .trailing)
                        .accessibilityIdentifier("jp-seguir")
                }
            }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("jp-escucha-linea")
        .onAppear {
            if opciones.isEmpty {
                let otras = dialogo.lineas.indices.filter { $0 != i }.shuffled().prefix(3)
                opciones = ([i] + otras).shuffled()
            }
        }
    }
}

private extension JpLineaEscucha {
    var titulo: some View {
        Text("\(dialogo.titulo.uppercased()) · LÍNEA \(i + 1) DE \(dialogo.lineas.count)").font(.caption.bold()).tracking(1.2).foregroundStyle(Color.jpAi)
    }
}

struct JpDictado: View {
    @Environment(JaponesCliente.self) private var jp
    let frase: Jp.Frase
    let numero: Int
    let total: Int
    let responder: (Bool) -> Void
    let seguir: () -> Void
    @State private var texto = ""
    @State private var resultado: Bool?

    var body: some View {
        JpTarjeta {
            VStack(alignment: .leading, spacing: 14) {
                Text("DICTADO \(numero) DE \(total)").font(.caption.bold()).tracking(1.5).foregroundStyle(Color.jpAi)
                VStack(alignment: .leading, spacing: 8) {
                    HStack { Spacer(); JpBotonAudio(texto: frase.kana, compacto: true) }
                    Text("Escribe lo que oyes, en kana o en romaji.").font(.footnote).foregroundStyle(Color.jpTintaSuave)
                }
                TextField("わたしは…", text: $texto)
                    .font(.title3).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .padding(12).background(Color.jpTarjeta, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.jpBorde, lineWidth: 1.5))
                    .disabled(resultado != nil)
                    .onSubmit(comprobar)
                    .onChange(of: texto) { jp.marcarInteraccion() }
                    .accessibilityIdentifier("jp-dictado-entrada")
                if resultado == nil {
                    Button("Comprobar", action: comprobar).buttonStyle(JpBoton()).disabled(texto.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("jp-comprobar")
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(resultado == true ? "¡Perfecto! よくできました" : "Casi: compara con la frase").bold()
                        if resultado == false { JpDiferencias(respuesta: texto, correctas: [frase.kana]) }
                        JpFrase(ja: frase.ja, kana: frase.kana, es: frase.es)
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
        .accessibilityElement(children: .contain).accessibilityIdentifier("jp-dictado")
    }

    private func comprobar() {
        guard resultado == nil, !texto.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        let ok = JpTexto.coincide(texto, [frase.kana, frase.ja])
        withAnimation { resultado = ok }
        responder(ok)
    }
}

/// Lo escrito frente a la frase: en rojo lo que sobra o está mal, y resaltado en la correcta lo que faltó o cambia.
struct JpDiferencias: View {
    let respuesta: String
    let correctas: [String]
    /// Contra la respuesta aceptada más parecida a lo escrito (p. ej. la versión en kana si se escribió en romaji).
    private var tramos: [JpTexto.Tramo] {
        let errores = { (c: String) in JpTexto.diferencias(respuesta, c).filter { $0.tipo != .igual }.count }
        let correcta = correctas.min { errores($0) < errores($1) } ?? ""
        return JpTexto.diferencias(respuesta, correcta)
    }
    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 4) {
            GridRow {
                Text("Escribiste").font(.caption.bold()).foregroundStyle(Color.jpTintaSuave)
                linea(tramos.filter { !$0.tuyo.isEmpty }.map { ($0.tuyo, $0.tipo) }, marca: Color.jpShu, tachar: true)
                    .accessibilityIdentifier("jp-dif-tuyo")
            }
            GridRow {
                Text("Correcto").font(.caption.bold()).foregroundStyle(Color.jpTintaSuave)
                linea(tramos.filter { !$0.bien.isEmpty }.map { ($0.bien, $0.tipo) }, marca: Color.jpMatcha, tachar: false)
                    .accessibilityIdentifier("jp-dif-bien")
            }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("jp-diferencias")
    }

    /// Una línea en un solo Text (para que parta como texto): los tramos distintos van marcados.
    private func linea(_ partes: [(String, JpTexto.Tramo.Tipo)], marca: Color, tachar: Bool) -> Text {
        partes.reduce(Text("")) { acumulado, parte in
            let t = Text(parte.0)
            guard parte.1 != .igual else { return acumulado + t }
            return acumulado + t.bold().foregroundColor(marca).strikethrough(tachar, color: marca).underline(!tachar, color: marca)
        }
        .font(.mincho(19))
    }
}
