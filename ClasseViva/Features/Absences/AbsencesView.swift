import ClasseVivaKit
import SwiftUI

extension Absence.Kind {
    var title: String {
        switch self {
        case .absence: "Assenza"
        case .delay: "Entrata in ritardo"
        case .shortDelay: "Ritardo breve"
        case .exit: "Uscita anticipata"
        case .other: "Evento"
        }
    }

    var symbol: String {
        switch self {
        case .absence: "person.slash"
        case .delay, .shortDelay: "clock.badge.exclamationmark"
        case .exit: "door.left.hand.open"
        case .other: "questionmark.circle"
        }
    }

    var tint: Color {
        switch self {
        case .absence: Palette.negative
        case .delay, .shortDelay: Palette.warning
        case .exit: Palette.info
        case .other: .secondary
        }
    }
}

struct AbsencesView: View {
    @Environment(AppState.self) private var state
    @State private var justifying: Absence?
    @State private var creating = false
    @State private var cieLogin = false
    @State private var parentLogin = false
    @State private var withdrawing: LibrettoJustification?
    @State private var withdrawError: String?

    var body: some View {
        let absences = state.snapshot.absences
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                PageHeader(title: "Assenze")

                HoursCard(official: state.officialAbsence)

                TileRow(spacing: 14) {
                    tile(absences.filter { $0.kind == .absence }.count, "Giorni di assenza", kind: .absence)
                    tile(absences.filter { $0.kind == .delay || $0.kind == .shortDelay }.count, "Ritardi", kind: .delay)
                    tile(absences.filter { $0.kind == .exit }.count, "Uscite", kind: .exit)
                    let pending = absences.filter { state.justificationState($0) == .toJustify }.count
                    Card(tint: pending > 0 ? Palette.warning : nil) {
                        VStack(alignment: .leading, spacing: 4) {
                            Image(systemName: pending > 0 ? "exclamationmark.bubble.fill" : "checkmark.bubble.fill")
                                .foregroundStyle(pending > 0 ? Palette.warning : Palette.positive)
                            Text("\(pending)").font(.system(size: 30, weight: .bold, design: .rounded))
                            Text("Da giustificare").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }

                if state.shouldOfferLibrettoLogin {
                    LibrettoAccessCard(cie: { cieLogin = true }, parent: { parentLogin = true })
                } else if state.librettoAccess != .student {
                    LibrettoAccessLine()
                }

                if !state.justifications.isEmpty {
                    JustificationsCard(withdraw: { withdrawing = $0 })
                }

                if absences.isEmpty {
                    ContentUnavailableView("Presenza perfetta", systemImage: "hand.thumbsup",
                                           description: Text("Nessuna assenza, ritardo o uscita registrati."))
                        .padding(.top, 40)
                } else {
                    Card(padding: 6) {
                        VStack(spacing: 0) {
                            ForEach(absences) { absence in
                                row(absence)
                                if absence.id != absences.last?.id { Divider().padding(.leading, 60) }
                            }
                        }
                    }
                }
            }
            .pagePadding()
            .frame(maxWidth: 900, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Assenze")
        .task { await state.loadLibretto() }
        #if os(macOS)
        .toolbar {
            if state.canCreateJustifications {
                ToolbarItem(placement: .primaryAction) {
                    Button("Nuova giustificazione", systemImage: "plus") { creating = true }
                        .help("Nuova giustificazione, anche in anticipo")
                }
            }
        }
        #else
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                NavigationLink {
                    AbsenceStatsView()
                } label: {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                }
                .accessibilityLabel("Statistiche")
            }
        }
        // Su iPhone e iPad il pulsante sta in basso al centro, sopra la barra delle schede.
        .safeAreaInset(edge: .bottom) {
            if state.canCreateJustifications {
                Button { creating = true } label: {
                    Label("Nuova giustificazione", systemImage: "plus")
                        .font(.headline)
                        .padding(.horizontal, 6)
                }
                .buttonStyle(.glassProminent)
                .tint(Palette.warning)
                .controlSize(.large)
                .padding(.bottom, 8)
            }
        }
        #endif
        .sheet(item: $justifying) { absence in
            JustifySheet(absence: absence)
        }
        .sheet(isPresented: $creating) {
            JustifySheet(absence: nil)
        }
        .sheet(isPresented: $cieLogin) {
            CIELoginSheet()
        }
        .sheet(isPresented: $parentLogin) {
            ParentLoginSheet()
        }
        .confirmationDialog("Annullare la giustificazione?", isPresented: Binding(
            get: { withdrawing != nil }, set: { if !$0 { withdrawing = nil } }
        ), presenting: withdrawing) { justification in
            Button("Annulla giustificazione", role: .destructive) {
                Task {
                    do { try await state.deleteJustification(justification) } catch { withdrawError = error.localizedDescription }
                }
            }
        }
        .alert("Non è stato possibile annullarla", isPresented: Binding(
            get: { withdrawError != nil }, set: { if !$0 { withdrawError = nil } }
        )) {
            Button("OK") { withdrawError = nil }
        } message: {
            Text(withdrawError ?? "")
        }
    }

    private func tile(_ count: Int, _ label: String, kind: Absence.Kind) -> some View {
        let card = Card(tint: kind.tint) {
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: kind.symbol).foregroundStyle(kind.tint)
                Text("\(count)").font(.system(size: 30, weight: .bold, design: .rounded))
                Text(label).font(.caption).foregroundStyle(.secondary)
            }
        }
        #if os(iOS)
        // Su iPhone e iPad il riquadro apre l'elenco di quel tipo di evento, con lo stato e il tasto Giustifica.
        return NavigationLink {
            AbsenceListView(kinds: kind == .delay ? [.delay, .shortDelay] : [kind], title: kind.listTitle)
        } label: {
            card
        }
        .buttonStyle(.plain)
        #else
        return card
        #endif
    }

    private func row(_ absence: Absence) -> some View {
        AbsenceRow(absence: absence) { justifying = $0 }
    }
}

/// Un evento (assenza, ritardo o uscita) con lo stato della giustificazione o il tasto Giustifica.
struct AbsenceRow: View {
    @Environment(AppState.self) private var state
    @Environment(\.isCompact) private var isCompact
    let absence: Absence
    let justify: (Absence) -> Void

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: absence.kind.symbol)
                .foregroundStyle(absence.kind.tint)
                .frame(width: 34, height: 34)
                .background(absence.kind.tint.opacity(0.13), in: .rect(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(absence.kind.title).font(.headline)
                Text(absence.date.map(Fmt.long) ?? absence.evtDate).font(.caption).foregroundStyle(.secondary)
                // Su iPhone lo stato va sotto la data, altrimenti la riga non entra.
                if isCompact { justification.padding(.top, 2) }
            }
            Spacer()
            if !isCompact { justification }
        }
        .padding(12)
    }

    @ViewBuilder private var justification: some View {
        switch state.justificationState(absence) {
        case .justified:
            Pill(text: absence.justifReasonDesc?.capitalizedFirst ?? "Giustificata", tint: Palette.positive)
        case .pending:
            Pill(text: "In attesa", tint: Palette.info)
        case .rejected(let reason):
            HStack(spacing: 6) {
                Pill(text: "Rifiutata", tint: Palette.negative).help(reason ?? "")
                if state.canJustify(absence) { justifyButton }
            }
        case .toJustify:
            if state.canJustify(absence) { justifyButton } else { Pill(text: "Da giustificare", tint: Palette.warning) }
        }
    }

    private var justifyButton: some View {
        Button("Giustifica") { justify(absence) }
            .buttonStyle(.borderedProminent)
            .tint(Palette.warning)
            .controlSize(.small)
    }
}

extension Absence.Kind {
    /// Titolo della pagina con l'elenco di quel tipo di evento.
    var listTitle: String {
        switch self {
        case .absence: "Assenze"
        case .delay, .shortDelay: "Ritardi"
        case .exit: "Uscite"
        case .other: "Eventi"
        }
    }
}

/// Da studente il libretto web non c'è: si entra con la CIE o con l'account del genitore.
private struct LibrettoAccessCard: View {
    @Environment(AppState.self) private var state
    @Environment(\.isCompact) private var isCompact
    let cie: () -> Void
    let parent: () -> Void

    var body: some View {
        Card(tint: Palette.warning) {
            VStack(alignment: .leading, spacing: 12) {
                CardHeader(title: "Giustificazioni", symbol: "signature", tint: Palette.warning)
                if let error = state.librettoError, state.librettoAccess != .student {
                    Text(error).font(.callout).foregroundStyle(Palette.negative).fixedSize(horizontal: false, vertical: true)
                }
                let layout = isCompact ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                                       : AnyLayout(HStackLayout(spacing: 10))
                layout {
                    Button(action: cie) {
                        Label("Accedi con CIE", systemImage: "person.text.rectangle")
                            .frame(maxWidth: isCompact ? .infinity : nil)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Palette.warning)
                    Button(action: parent) {
                        Label("Accesso genitore", systemImage: "person.2")
                            .frame(maxWidth: isCompact ? .infinity : nil)
                    }
                    .buttonStyle(.bordered)
                }
                .controlSize(.large)
            }
        }
    }
}

/// Con quale accesso si giustifica (CIE o genitore), con l'uscita.
private struct LibrettoAccessLine: View {
    @Environment(AppState.self) private var state

    var body: some View {
        HStack(spacing: 8) {
            switch state.librettoAccess {
            case .cie: Label("Libretto web con CIE", systemImage: "person.text.rectangle")
            case .parent(let uid): Label("Libretto web come genitore · \(uid)", systemImage: "person.2")
            case .student: EmptyView()
            }
            Spacer()
            Button("Esci") {
                Task {
                    switch state.librettoAccess {
                    case .cie: await state.signOutCIE()
                    case .parent: await state.signOutParent()
                    case .student: break
                    }
                }
            }
            .buttonStyle(.borderless)
        }
        .font(.callout)
        .foregroundStyle(.secondary)
    }
}

/// Le giustificazioni inviate dal libretto web (anche in anticipo): stato e annullamento.
private struct JustificationsCard: View {
    @Environment(AppState.self) private var state
    let withdraw: (LibrettoJustification) -> Void

    var body: some View {
        let items = state.sortedJustifications
        VStack(alignment: .leading, spacing: 10) {
            Text("Giustificazioni").font(.title3.weight(.semibold))
            Card(padding: 6) {
                VStack(spacing: 0) {
                    ForEach(items) { item in
                        row(item)
                        if item.id != items.last?.id { Divider().padding(.leading, 60) }
                    }
                }
            }
        }
    }

    private func row(_ item: LibrettoJustification) -> some View {
        let kind = (item.evtType ?? .absence).absenceKind
        let causal = state.librettoConfig?.causals.first { $0.code == item.causalCode }?.title ?? item.causalCode
        return HStack(alignment: .top, spacing: 14) {
            Image(systemName: kind.symbol)
                .foregroundStyle(kind.tint)
                .frame(width: 34, height: 34)
                .background(kind.tint.opacity(0.13), in: .rect(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(kind.title).font(.headline)
                Text(dates(item)).font(.caption).foregroundStyle(.secondary)
                if let detail = [causal, item.reason].compactMap({ $0?.nilIfEmpty }).joined(separator: " · ").nilIfEmpty {
                    Text(detail).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                }
                if case .rejected(let reason?) = state.status(of: item), !reason.isEmpty {
                    Text(reason).font(.caption).foregroundStyle(Palette.negative)
                }
            }
            Spacer(minLength: 8)
            status(item)
            if item.isDeletable {
                Menu {
                    Button("Annulla giustificazione", systemImage: "arrow.uturn.backward", role: .destructive) { withdraw(item) }
                } label: {
                    Image(systemName: "ellipsis.circle").foregroundStyle(.secondary)
                }
                .menuStyle(.button)
                .buttonStyle(.borderless)
                .menuIndicator(.hidden)
                .fixedSize()
            }
        }
        .padding(12)
    }

    /// "Lunedì 23 novembre", "dal 23 al 25 novembre", con l'ora per ritardi e uscite.
    private func dates(_ item: LibrettoJustification) -> String {
        guard let start = item.startDate else { return item.dateStart ?? "" }
        var text = Fmt.long(start)
        if let end = item.endDate, end > start { text = "Dal \(Fmt.dayMonth(start)) al \(Fmt.dayMonth(end))" }
        if let time = item.time?.nilIfEmpty { text += " · \(time)" }
        return text
    }

    @ViewBuilder private func status(_ item: LibrettoJustification) -> some View {
        switch state.status(of: item) {
        case .pending: Pill(text: "In attesa", tint: Palette.info)
        case .approved: Pill(text: "Approvata", tint: Palette.positive)
        case .rejected: Pill(text: "Rifiutata", tint: Palette.negative)
        }
    }
}

/// Ore di assenza ufficiali del registro e percentuale sul monte ore dell'utente (troncata al primo decimale).
/// L'anello è pieno al 25%, il limite oltre il quale l'anno non è valido.
/// Senza un valore letto: "Non disponibile", mai 0 né una stima.
private struct HoursCard: View {
    let official: OfficialAbsenceSummary?
    @Environment(\.isCompact) private var isCompact

    private var ratio: Double? { official?.ratio }

    var body: some View {
        let tint = Palette.absenceTint(ratio)
        let layout = isCompact ? AnyLayout(VStackLayout(alignment: .leading, spacing: 20))
                               : AnyLayout(HStackLayout(alignment: .center, spacing: 28))
        Card(tint: tint) {
            layout {
                ring(tint: tint)
                    .frame(width: 130, height: 130)
                    .frame(maxWidth: isCompact ? .infinity : nil)

                VStack(alignment: .leading, spacing: 14) {
                    if let official {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(Fmt.hours(official.hours))
                                .font(.system(size: 44, weight: .bold, design: .rounded).monospacedDigit())
                            Text("ore").font(.title3).foregroundStyle(.secondary)
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            ProgressView(value: min(official.hours, Double(official.maxAbsentHours)),
                                         total: Double(Swift.max(official.maxAbsentHours, 1)))
                                .tint(tint)
                            HStack {
                                Text("\(Fmt.hours(official.hours)) / \(official.maxAbsentHours)").monospacedDigit()
                                Spacer()
                                if official.isLimitReached {
                                    Text("Limite raggiunto")
                                        .fontWeight(.semibold)
                                        .foregroundStyle(Palette.test)
                                }
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            if !official.isFromToday() {
                                Text("aggiornato il \(Fmt.shortDay(official.readAt))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    } else {
                        Text("Non disponibile")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func ring(tint: Color) -> some View {
        ZStack {
            Circle().stroke(.quaternary, lineWidth: 12)
            Circle()
                .trim(from: 0, to: min((ratio ?? 0) / AnnualHours.limitRatio, 1))
                .stroke(tint.gradient, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text(ratio.map(Fmt.percent) ?? "–")
                    .font(.system(size: 28, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(tint)
                    .contentTransition(.numericText())
                if let official {
                    Text("/ \(official.annualHours) h").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack { AbsencesView() }.previewEnvironment(section: .absences)
}
#endif
