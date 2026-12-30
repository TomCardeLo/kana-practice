import SwiftUI

/// La sesión diaria: siete bloques con reloj de tiempo activo, XP en vivo y celebraciones (igual que la web).
struct SesionJaponesVista: View {
    let plan: String
    let unidadPedida: String?
    let bloqueInicial: String?

    @Environment(Sincronizador.self) private var sync
    @Environment(JaponesCliente.self) private var jp
    @Environment(\.dismiss) private var cerrar
    @Environment(\.scenePhase) private var fase
    @State private var bloque = "repaso"
    @State private var hechos: Set<String> = []
    @State private var segundos = 0
    @State private var xp = 0
    @State private var errorPulso: String?
    @State private var estado: Jp.Estado?
    @State private var errorCarga: String?
    @State private var ultimoPulso = Date()
    private let reloj = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack {
            Group {
                if let curso = jp.curso, let estado, let unidad = curso.unidad(estado.sesion.unidad) {
                    contenido(curso: curso, estado: estado, unidad: unidad)
                } else if let error = errorCarga {
                    VStack(spacing: 12) {
                        Text(error).multilineTextAlignment(.center)
                        Button("Cerrar") { cerrar() }.buttonStyle(JpBoton())
                    }.padding().accessibilityElement(children: .contain).accessibilityIdentifier("jp-error-sesion")
                } else {
                    ProgressView("Preparando la sesión…")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.jpPapel.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Panel") { salir() }.accessibilityIdentifier("jp-volver")
                }
                ToolbarItem(placement: .primaryAction) {
                    HStack(spacing: 8) {
                        Text("⏱ \(minutos)/\(meta)′").font(.footnote.bold().monospacedDigit()).accessibilityIdentifier("jp-reloj")
                        Text("\(xp) XP").font(.footnote.bold()).padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Color.jpOro, in: Capsule()).foregroundStyle(.white).accessibilityIdentifier("jp-xp-hoy")
                    }
                }
            }
        }
        .overlay(alignment: .top) { JpCelebraciones() }
        .tint(.jpShu)
        .task {
            jp.empezarSesion()
            guard let e = await jp.cargar(con: sync, unidad: unidadPedida) else {
                errorCarga = jp.error ?? "No se pudo abrir la sesión."
                return
            }
            // Solo la unidad pedida (o la actual): nunca otra que dejó cargada el panel.
            guard unidadPedida == nil || e.sesion.unidad == unidadPedida else {
                errorCarga = "Deepy devolvió otra unidad. Vuelve a intentarlo."
                return
            }
            hechos = Set(e.sesion.pasosHechos)
            xp = e.sesion.xpHoy
            bloque = bloqueInicial ?? (unidadPedida != nil ? "leccion" : "repaso")
            estado = e
        }
        .onReceive(reloj) { _ in
            jp.tic()
            segundos = jp.segundosDeSesion
            if Date().timeIntervalSince(ultimoPulso) >= 30 {
                ultimoPulso = .now
                Task {
                    do { try await jp.pulso(sync, bloque: bloque); errorPulso = nil } catch { errorPulso = error.localizedDescription }
                }
            }
        }
        .onChange(of: jp.ultimoResultado?.id) { _, _ in if let r = jp.ultimoResultado { xp += r.resultado.xp } }
        .onChange(of: fase) { _, nueva in
            jp.activa = nueva == .active
            if nueva != .active {
                Task {
                    do { try await jp.pulso(sync, bloque: bloque, minimo: 1) } catch { JaponesCliente.registrarFallo("pulso en segundo plano", error) }
                }
            }
        }
        .simultaneousGesture(TapGesture().onEnded { jp.marcarInteraccion() })
        .onAppear { jp.marcarInteraccion() }
    }

    private var meta: Int { plan == "larga" ? (jp.curso?.reglas.metaLarga ?? 90) : (jp.curso?.reglas.metaMinutos ?? 60) }
    private var minutos: Int { (estado?.sesion.minutosHoy ?? 0) + segundos / 60 }

    private func salir() {
        let bloque = bloque
        cerrar()
        Task {
            do { try await jp.pulso(sync, bloque: bloque, minimo: 1) } catch { JaponesCliente.registrarFallo("pulso al salir", error) }
        }
    }

    private func siguiente(_ curso: Jp.Curso) {
        if bloque != "repaso" { hechos.insert(bloque) }
        let orden = curso.plan.map(\.bloque)
        let i = orden.firstIndex(of: bloque) ?? 0
        withAnimation { bloque = orden[(i + 1) % orden.count] }
    }

    @ViewBuilder
    private func contenido(curso: Jp.Curso, estado: Jp.Estado, unidad: Jp.Unidad) -> some View {
        let info = curso.plan.first { $0.bloque == bloque }
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Color.clear.frame(height: 0).id("arriba")
                    HStack {
                        Text("Unidad \(unidad.numero) · \(unidad.emoji) \(unidad.titulo)").font(.caption).foregroundStyle(Color.jpTintaSuave)
                        Spacer()
                    }
                    JpBarra(progreso: Double(minutos) / Double(meta), color: .jpShu)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(curso.plan) { b in
                                Button { withAnimation { bloque = b.bloque } } label: {
                                    HStack(spacing: 4) {
                                        Text(hechos.contains(b.bloque) ? "✅" : b.emoji)
                                        Text(b.titulo).font(.subheadline.bold())
                                        Text("\(plan == "larga" ? b.minutos.larga : b.minutos.corta)′").font(.caption2)
                                    }
                                    .padding(.horizontal, 12).padding(.vertical, 7)
                                    .foregroundStyle(b.bloque == bloque ? Color.jpPapel : Color.jpTinta)
                                    .background(b.bloque == bloque ? Color.jpTinta : Color.jpTarjeta, in: Capsule())
                                    .overlay(Capsule().stroke(Color.jpBorde))
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("jp-bloque-\(b.bloque)")
                                .accessibilityValue(hechos.contains(b.bloque) ? "hecho" : "pendiente")
                            }
                        }
                    }
                    if let info {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(info.ja).font(.mincho(32, relativeTo: .largeTitle))
                            Text("\(info.titulo) · \(info.habilidad)").font(.subheadline).foregroundStyle(Color.jpTintaSuave)
                        }
                    }
                    if let aviso = JpReproductor.compartido.aviso {
                        JpAviso(texto: aviso, tono: .jpOro) { JpReproductor.compartido.cerrarAviso() }.accessibilityIdentifier("jp-aviso-voz")
                    }
                    if let errorPulso {
                        JpAviso(texto: "No se pudo guardar el tiempo: \(errorPulso). Se reintentará.") { self.errorPulso = nil }
                    }
                    Group {
                        let seguir = { siguiente(curso); scroll.scrollTo("arriba") }
                        switch bloque {
                        case "repaso": JpRepaso(cola: estado.sesion.cola, nuevasPausadas: estado.sesion.nuevasPausadas, alTerminar: seguir)
                        case "leccion": JpLeccion(unidad: unidad, alTerminar: seguir)
                        case "escucha": JpEscucha(unidad: unidad, alTerminar: seguir)
                        case "habla": JpHabla(unidad: unidad, alTerminar: seguir)
                        case "conversacion": JpConversacion(unidad: unidad, alTerminar: seguir)
                        case "lectura": JpLectura(unidad: unidad, alTerminar: seguir)
                        default: JpEscritura(unidad: unidad, trazos: curso.trazos, alTerminar: seguir)
                        }
                    }
                    .id(bloque)
                }
                .padding(16)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .onScrollGeometryChange(for: CGFloat.self, of: { $0.contentOffset.y }) { _, _ in jp.marcarInteraccion() }
        }
    }
}

/// XP flotante y tarjeta de premio (logro o nivel) con pétalos.
struct JpCelebraciones: View {
    @Environment(JaponesCliente.self) private var jp
    @Environment(Sincronizador.self) private var sync
    @State private var destellos: [(id: UUID, xp: Int)] = []
    @State private var premios: [Premio] = []

    enum Premio: Hashable { case nivel(Int), logro(Jp.LogroMeta) }

    var body: some View {
        ZStack(alignment: .top) {
            VStack(alignment: .trailing, spacing: 4) {
                ForEach(destellos, id: \.id) { d in
                    Text("+\(d.xp) XP").font(.footnote.weight(.heavy)).foregroundStyle(.white)
                        .padding(.horizontal, 10).padding(.vertical, 4).background(Color.jpOro, in: Capsule())
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, 20).padding(.top, 60)
            .allowsHitTesting(false)
            if let p = premios.first {
                tarjeta(p).transition(.scale.combined(with: .opacity))
            }
        }
        .onChange(of: jp.ultimoResultado?.id) { _, _ in
            guard let r = jp.ultimoResultado?.resultado else { return }
            if r.xp > 0 {
                let id = UUID()
                withAnimation(.spring) { destellos.append((id, r.xp)) }
                Task { try? await Task.sleep(for: .seconds(1.3)); withAnimation { destellos.removeAll { $0.id == id } } }
            }
            var nuevos: [Premio] = r.nivelDespues > r.nivelAntes ? [.nivel(r.nivelDespues)] : []
            nuevos += r.logrosNuevos.map { .logro($0) }
            if !nuevos.isEmpty {
                Efectos.compartidos.reproducir(.hito)
                withAnimation(.spring) { premios += nuevos }
            }
        }
    }

    private func tarjeta(_ p: Premio) -> some View {
        ZStack {
            Color.black.opacity(0.4).ignoresSafeArea().onTapGesture { cerrarPremio() }
            Confeti(disparo: premios.count)
            VStack(spacing: 12) {
                switch p {
                case let .nivel(n):
                    Text("レベルアップ").font(.caption.bold()).tracking(3).foregroundStyle(Color.jpShu)
                    Text("\(n)").font(.mincho(52, relativeTo: .largeTitle)).foregroundStyle(.white)
                        .frame(width: 100, height: 100).background(Color.jpShu, in: RoundedRectangle(cornerRadius: 24))
                    Text("¡Subiste al nivel \(n)!").font(.mincho(24, relativeTo: .title2))
                case let .logro(l):
                    Text("NUEVO LOGRO").font(.caption.bold()).tracking(3).foregroundStyle(Color.jpOro)
                    ZStack {
                        Circle().fill(Color.jpPapel2)
                        Text(l.emoji).font(.system(size: 54))
                        if jp.curso?.logrosConImagen.contains(l.clave) == true {
                            JpImagen(ruta: "/japones/logro-\(l.clave).webp") { Color.clear }.clipShape(Circle())
                        }
                    }
                    .frame(width: 128, height: 128)
                    .overlay(Circle().stroke(Color.jpOro, lineWidth: 4))
                    .shadow(color: Color.jpOro.opacity(0.6), radius: 18)
                    Text(l.titulo).font(.mincho(24, relativeTo: .title2)).accessibilityIdentifier("jp-premio-titulo")
                    Text(l.descripcion).font(.subheadline).foregroundStyle(Color.jpTintaSuave)
                }
                Button("¡Genial!") { cerrarPremio() }.buttonStyle(JpBoton(acento: true)).accessibilityIdentifier("jp-premio-cerrar")
            }
            .padding(28)
            .frame(maxWidth: 340)
            .background(Color.jpTarjeta, in: RoundedRectangle(cornerRadius: 22))
            .accessibilityElement(children: .contain).accessibilityIdentifier("jp-premio")
        }
    }

    private func cerrarPremio() { withAnimation { _ = premios.removeFirst() } }
}
