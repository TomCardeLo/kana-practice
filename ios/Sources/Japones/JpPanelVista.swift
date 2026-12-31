import SwiftUI

/// Pestaña «Japonés»: el panel del curso (mismos datos que /japones en la web).
struct JaponesVista: View {
    @Environment(Sincronizador.self) private var sync
    @Environment(JaponesCliente.self) private var jp
    @State private var abrir: AbrirSesion?
    @State private var conectar = false
    @State private var avisoCerrado = false
    @Environment(\.horizontalSizeClass) private var ancho

    struct AbrirSesion: Identifiable, Hashable {
        var plan = "corta"
        var unidad: String?
        var bloque: String?
        var id: String { "\(plan)-\(unidad ?? "")-\(bloque ?? "")" }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    if !sync.conectado {
                        sinConexion
                    } else if let curso = jp.curso, let estado = jp.estado {
                        if let error = jp.error, !avisoCerrado {
                            JpAviso(texto: "No se pudo actualizar: \(error)") { avisoCerrado = true }
                        }
                        cabecera(curso: curso, panel: estado.panel)
                        hoy(panel: estado.panel, reglas: curso.reglas)
                        plan(curso: curso, panel: estado.panel)
                        camino(panel: estado.panel)
                        logros(curso: curso, panel: estado.panel)
                        mapa(panel: estado.panel, reglas: curso.reglas)
                    } else if let error = jp.error {
                        JpTarjeta {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("No se pudo cargar el curso").font(.headline)
                                Text(error).font(.subheadline).foregroundStyle(Color.jpTintaSuave)
                                Button("Reintentar") { Task { await jp.cargar(con: sync) } }.buttonStyle(JpBoton())
                            }
                        }.accessibilityElement(children: .contain).accessibilityIdentifier("jp-error-carga")
                    } else {
                        ProgressView("Cargando el curso…").padding(.top, 80)
                    }
                }
                .padding(16)
                .frame(maxWidth: 900)
                .frame(maxWidth: .infinity)
            }
            .background(Color.jpPapel.ignoresSafeArea())
            .navigationTitle("日本語")
            .refreshable { await jp.cargar(con: sync) }
            .task(id: sync.conectado) { await jp.cargar(con: sync) }
            .fullScreenCover(item: $abrir, onDismiss: { Task { await jp.cargar(con: sync) } }) { a in
                SesionJaponesVista(plan: a.plan, unidadPedida: a.unidad, bloqueInicial: a.bloque)
            }
            .sheet(isPresented: $conectar) { ConexionVista() }
        }
        .tint(.jpShu)
    }

    private var sinConexion: some View {
        JpTarjeta {
            VStack(alignment: .leading, spacing: 10) {
                Text("Conecta con Deepy").font(.mincho(22, relativeTo: .title2))
                Text("El curso de japonés guarda tu progreso, la racha y los logros en Deepy, igual que la web. El tutor y la voz también vienen de allí.")
                    .font(.subheadline).foregroundStyle(Color.jpTintaSuave)
                Button("Conectar") { conectar = true }.buttonStyle(JpBoton(acento: true)).accessibilityIdentifier("jp-conectar")
            }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("jp-sin-conexion")
    }

    private func cabecera(curso: Jp.Curso, panel: Jp.Panel) -> some View {
        let actual = curso.unidad(panel.actual)
        return VStack(alignment: .leading, spacing: 8) {
                Text("日本語の道 · EL CAMINO DEL JAPONÉS").font(.caption2.bold()).tracking(2).foregroundStyle(Color.jpShu)
                Text(panel.minutosHoy > 0 ? "おかえり。Sigue donde lo dejaste." : "こんにちは。Tu sesión de hoy te espera.")
                    .font(.mincho(24, relativeTo: .title)).foregroundStyle(Color.jpTinta)
                if let actual {
                    Text("Unidad \(actual.numero): \(actual.titulo) · \(panel.vencidas) por repasar")
                        .font(.footnote).foregroundStyle(Color.jpTintaSuave)
                }
                HStack {
                    Button(panel.minutosHoy > 0 ? "Continuar · 60 min" : "Empezar · 60 min") { abrir = AbrirSesion() }
                        .buttonStyle(JpBoton(acento: true)).accessibilityIdentifier("jp-empezar")
                    Button("90 min") { abrir = AbrirSesion(plan: "larga") }.buttonStyle(JpBotonSuave())
                }
            }
            .padding(18)
            .padding(.top, 70)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                // La ilustración (agy) llena el fondo sin empujar el ancho, anclada arriba para que el Fuji no se corte en el iPad.
                JpImagen(ruta: "/japones/hero.webp", alineacion: .top) { LinearGradient(colors: [.jpPapel2, .jpPapel], startPoint: .top, endPoint: .bottom) }
                    .overlay(LinearGradient(colors: [Color.jpPapel.opacity(0.96), Color.jpPapel.opacity(0.6), .clear], startPoint: .bottom, endPoint: .top))
            }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.jpBorde))
    }

    private func hoy(panel: Jp.Panel, reglas: Jp.Reglas) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) { anilloYRacha(panel: panel, reglas: reglas); nivel(panel: panel) }
            VStack(spacing: 14) { anilloYRacha(panel: panel, reglas: reglas); nivel(panel: panel) }
        }
    }

    private func anilloYRacha(panel: Jp.Panel, reglas: Jp.Reglas) -> some View {
        JpTarjeta {
            HStack(spacing: 18) {
                ZStack {
                    Circle().stroke(Color.jpBorde, lineWidth: 6).padding(-8)
                    Circle().trim(from: 0, to: min(1, Double(max(0, panel.minutosHoy - reglas.metaMinutos)) / Double(reglas.metaLarga - reglas.metaMinutos)))
                        .stroke(Color.jpOro, style: StrokeStyle(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90)).padding(-8)
                    Circle().stroke(Color.jpBorde, lineWidth: 11)
                    Circle().trim(from: 0, to: min(1, Double(panel.minutosHoy) / Double(reglas.metaMinutos)))
                        .stroke(Color.jpShu, style: StrokeStyle(lineWidth: 11, lineCap: .round)).rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text("\(panel.minutosHoy)").font(.mincho(34, relativeTo: .largeTitle)).accessibilityIdentifier("jp-minutos-hoy")
                        Text("de \(reglas.metaMinutos) min").font(.caption2).foregroundStyle(Color.jpTintaSuave)
                    }
                }
                .frame(width: 104, height: 104).padding(8)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("🔥").font(.largeTitle).saturation(panel.racha.racha > 0 ? 1 : 0).opacity(panel.racha.racha > 0 ? 1 : 0.4)
                        Text("\(panel.racha.racha)").font(.mincho(28, relativeTo: .title)).accessibilityIdentifier("jp-racha-dias")
                        Text(panel.racha.racha == 1 ? "día" : "días").font(.subheadline.bold())
                    }
                    Text(panel.racha.hoyCuenta ? "Hoy ya cuenta" : "Faltan \(max(0, reglas.minutosRacha - panel.minutosHoy)) min hoy")
                        .font(.caption).foregroundStyle(Color.jpTintaSuave)
                    HStack(spacing: 2) {
                        ForEach(0 ..< 2, id: \.self) { i in Text("🧧").opacity(i < panel.racha.protectores ? 1 : 0.25) }
                        Text("\(panel.racha.protectores) amuletos · mejor \(panel.racha.mejor)").font(.caption).foregroundStyle(Color.jpTintaSuave)
                    }
                    .accessibilityIdentifier("jp-protectores")
                    Text("+\(panel.xpHoy) XP hoy").font(.caption.bold()).foregroundStyle(Color.jpOro)
                }
            }
        }
    }

    private func nivel(panel: Jp.Panel) -> some View {
        JpTarjeta {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Text("\(panel.nivel.nivel)").font(.mincho(24, relativeTo: .title)).foregroundStyle(.white)
                        .frame(width: 52, height: 52).background(Color.jpShu, in: RoundedRectangle(cornerRadius: 12))
                        .accessibilityIdentifier("jp-nivel")
                    VStack(alignment: .leading) {
                        Text("\(panel.nivel.titulo.ja) · \(panel.nivel.titulo.es)").font(.mincho(18, relativeTo: .headline))
                        Text("\(panel.nivel.xpEnNivel) / \(panel.nivel.xpParaSubir) XP para el nivel \(panel.nivel.nivel + 1)")
                            .font(.caption).foregroundStyle(Color.jpTintaSuave)
                    }
                }
                JpBarra(progreso: Double(panel.nivel.xpEnNivel) / Double(max(1, panel.nivel.xpParaSubir)), color: .jpOro)
                HStack {
                    dato("Palabras", "\(panel.totales.palabrasAprendidas)")
                    dato("Kanji", "\(panel.totales.kanjiAprendidos)")
                    dato("Unidades", "\(panel.totales.unidadesCompletas)/12")
                    dato("Charla", "\(panel.totales.turnosConversacion)")
                }
            }
        }
    }

    private func dato(_ titulo: String, _ valor: String) -> some View {
        VStack(spacing: 2) {
            Text(valor).font(.mincho(19, relativeTo: .headline))
            Text(titulo).font(.caption2).foregroundStyle(Color.jpTintaSuave)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 8)
        .background(Color.jpPapel2, in: RoundedRectangle(cornerRadius: 10))
    }

    private func plan(curso: Jp.Curso, panel: Jp.Panel) -> some View {
        JpTarjeta {
            VStack(alignment: .leading, spacing: 10) {
                Text("Plan de hoy").font(.mincho(20, relativeTo: .title3))
                GrillaFija(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: ancho == .regular ? 4 : 2), spacing: 8) {
                    ForEach(curso.plan) { b in
                        let hecho = panel.porBloque[b.bloque] ?? 0
                        Button { abrir = AbrirSesion(bloque: b.bloque) } label: {
                            HStack(spacing: 10) {
                                Text(b.emoji).font(.title2)
                                VStack(alignment: .leading, spacing: 5) {
                                    HStack {
                                        Text(b.titulo).font(.subheadline.bold()).lineLimit(1)
                                        Spacer(minLength: 2)
                                        Text("\(hecho)/\(b.minutos.corta)′").font(.caption2).foregroundStyle(Color.jpTintaSuave)
                                    }
                                    JpBarra(progreso: Double(hecho) / Double(b.minutos.corta), color: .jpMatcha)
                                }
                            }
                            .padding(10)
                            .foregroundStyle(Color.jpTinta)
                            .background(Color.jpPapel.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.jpBorde))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("jp-plan-\(b.bloque)")
                    }
                }
            }
        }
    }

    private func camino(panel: Jp.Panel) -> some View {
        JpTarjeta {
            VStack(alignment: .leading, spacing: 6) {
                Text("Tu camino").font(.mincho(20, relativeTo: .title3))
                Text("Cada unidad tiene seis pasos: lección, escucha, shadowing, conversación, lectura y escritura.")
                    .font(.caption).foregroundStyle(Color.jpTintaSuave)
                VStack(spacing: 0) {
                    ForEach(Array(panel.unidades.enumerated()), id: \.element.id) { i, u in
                        paradaCamino(u, indice: i, ultima: i == panel.unidades.count - 1)
                    }
                }
                .padding(.top, 8)
            }
        }
    }

    private func paradaCamino(_ u: Jp.UnidadMapa, indice: Int, ultima: Bool) -> some View {
        let completa = u.pasos.count == Jp.pasos.count
        let desplazamiento = sin(Double(indice) * 1.15) * 70
        return VStack(spacing: 0) {
            Button {
                if u.abierta { abrir = AbrirSesion(unidad: u.id, bloque: "leccion") }
            } label: {
                HStack(spacing: 12) {
                    Text(u.abierta ? u.emoji : "🔒").font(.title)
                        .frame(width: 60, height: 60)
                        .background(completa ? Color.jpOro : u.abierta ? Color.jpShu : Color.jpPapel2, in: Circle())
                        .overlay(Circle().stroke(completa ? Color.white : .clear, lineWidth: 3))
                        .shadow(color: completa ? Color.jpOro.opacity(0.6) : .clear, radius: 10)
                        .scaleEffect(u.actual ? 1.08 : 1)
                        .phaseAnimator(u.actual ? [false, true] : [false]) { v, fase in v.scaleEffect(fase ? 1.06 : 1) } animation: { _ in .easeInOut(duration: 1.1) }
                    VStack(alignment: .leading) {
                        Text("\(u.numero). \(u.titulo)").font(.subheadline.bold())
                        if u.abierta, !completa { Text("\(u.pasos.count)/6 pasos").font(.caption2).foregroundStyle(Color.jpTintaSuave) }
                    }
                    .frame(minWidth: 150, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(Color.jpTinta)
                .opacity(u.abierta ? 1 : 0.55)
            }
            .buttonStyle(.plain)
            .disabled(!u.abierta)
            .offset(x: desplazamiento)
            .accessibilityIdentifier("jp-unidad-\(u.id)")
            .accessibilityValue(completa ? "completa" : u.abierta ? "abierta" : "cerrada")
            if !ultima {
                Rectangle().fill(Color.jpBorde).frame(width: 4, height: 22).offset(x: (desplazamiento + sin(Double(indice + 1) * 1.15) * 70) / 2)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func logros(curso: Jp.Curso, panel: Jp.Panel) -> some View {
        JpTarjeta {
            VStack(alignment: .leading, spacing: 12) {
                Text("Logros").font(.mincho(20, relativeTo: .title3))
                GrillaFija(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: ancho == .regular ? 6 : 3), spacing: 14) {
                    ForEach(curso.logros) { l in
                        let si = panel.logros[l.clave] != nil
                        VStack(spacing: 4) {
                            ZStack {
                                Circle().fill(Color.jpPapel2)
                                Text(l.emoji).font(.title)
                                if curso.logrosConImagen.contains(l.clave) {
                                    JpImagen(ruta: "/japones/logro-\(l.clave).webp") { Color.clear }.clipShape(Circle())
                                }
                            }
                            .frame(width: 62, height: 62)
                            .overlay(Circle().stroke(si ? Color.jpOro : Color.jpBorde, lineWidth: si ? 3 : 1.5))
                            .saturation(si ? 1 : 0).opacity(si ? 1 : 0.4)
                            Text(l.titulo).font(.caption2.bold()).multilineTextAlignment(.center).lineLimit(2)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("jp-logro-\(l.clave)")
                        .accessibilityValue(si ? "obtenido" : "pendiente")
                    }
                }
            }
        }
    }

    private func mapa(panel: Jp.Panel, reglas: Jp.Reglas) -> some View {
        JpTarjeta {
            VStack(alignment: .leading, spacing: 10) {
                Text("Últimas 12 semanas").font(.mincho(20, relativeTo: .title3))
                LazyHGrid(rows: Array(repeating: GridItem(.fixed(12), spacing: 3), count: 7), spacing: 3) {
                    ForEach(panel.mapa, id: \.fecha) { d in
                        RoundedRectangle(cornerRadius: 3)
                            .fill(d.minutos >= reglas.minutosRacha ? Color.jpShu.opacity(min(1, 0.45 + Double(d.minutos) / 120)) : Color.jpPapel2)
                            .frame(width: 12, height: 12)
                    }
                }
                .frame(height: 7 * 15)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Días con al menos \(reglas.minutosRacha) minutos en las últimas 12 semanas: \(panel.mapa.filter { $0.minutos >= reglas.minutosRacha }.count)")
            }
        }
    }
}

/// Rejilla que crea todas sus celdas (no perezosa): son pocas y así existen para VoiceOver y las pruebas aunque
/// estén fuera de la pantalla.
struct GrillaFija<Contenido: View>: View {
    let columns: [GridItem]
    var spacing: CGFloat = 8
    @ViewBuilder let content: Contenido
    var body: some View {
        _VariadicView.Tree(Filas(columnas: columns.count, espacio: spacing)) { content }
    }

    private struct Filas: _VariadicView_MultiViewRoot {
        let columnas: Int
        let espacio: CGFloat
        func body(children: _VariadicView.Children) -> some View {
            let filas = stride(from: 0, to: children.count, by: columnas).map { Array(children[$0 ..< min($0 + columnas, children.count)]) }
            VStack(spacing: espacio) {
                ForEach(filas.indices, id: \.self) { f in
                    HStack(alignment: .top, spacing: espacio) {
                        ForEach(filas[f]) { $0.frame(maxWidth: .infinity) }
                        ForEach(0 ..< (columnas - filas[f].count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 0) }
                    }
                }
            }
        }
    }
}
