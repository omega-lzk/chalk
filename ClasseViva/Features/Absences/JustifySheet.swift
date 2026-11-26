import ClasseVivaKit
import SwiftUI

extension JustificationKind {
    var title: String {
        switch self {
        case .absence: "Assenza"
        case .delay: "Entrata in ritardo"
        case .exit: "Uscita anticipata"
        }
    }

    var absenceKind: Absence.Kind {
        switch self {
        case .absence: .absence
        case .delay: .delay
        case .exit: .exit
        }
    }
}

/// Giustificazione dal libretto web: causale, motivo e, per ritardi e uscite, l'orario.
/// Con un evento del registro è già compilata; senza (tasto +) si sceglie tipo e data, anche futura.
/// Prima dell'invio chiede conferma: finisce sul registro elettronico.
struct JustifySheet: View {
    /// L'evento da giustificare; nil per una giustificazione nuova, anche in anticipo.
    let absence: Absence?
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var kind: JustificationKind = .absence
    @State private var day = CVDate.calendar.startOfDay(for: .now)
    @State private var causal = ""
    @State private var reason = ""
    @State private var endDate = Date.now
    @State private var time = Date.now
    @State private var pickup = ""
    @State private var otherInfo: Set<Int> = []
    @State private var isSending = false
    @State private var confirm = false
    @State private var error: String?

    private let cal = CVDate.calendar
    private var config: LibrettoConfig { state.librettoConfig ?? LibrettoConfig(causals: []) }
    private var allowedKinds: [JustificationKind] { JustificationKind.allCases.filter(config.allows) }

    private var isComplete: Bool {
        !causal.isEmpty && !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (kind != .exit || !pickup.trimmingCharacters(in: .whitespaces).isEmpty)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let absence {
                        LabeledContent("Evento", value: absence.kind.title)
                        LabeledContent("Data", value: Fmt.long(day))
                    } else {
                        Picker("Tipo", selection: $kind) {
                            ForEach(allowedKinds, id: \.self) { Text($0.title).tag($0) }
                        }
                        DatePicker(kind == .absence ? "Dal" : "Data", selection: $day, in: dayRange, displayedComponents: .date)
                    }
                    if kind == .absence {
                        DatePicker(absence == nil ? "Al" : "Fino al", selection: $endDate, in: day...lastDay,
                                   displayedComponents: .date)
                    }
                }

                Section {
                    Picker("Causale", selection: $causal) {
                        if causal.isEmpty { Text("Scegli").tag("") }
                        ForEach(config.causals) { Text($0.title).tag($0.code) }
                    }
                    TextField("Motivo", text: $reason, axis: .vertical)
                        .lineLimit(2...5)
                }

                if kind != .absence {
                    Section {
                        DatePicker(kind == .delay ? "Ora di ingresso" : "Ora di uscita", selection: $time,
                                   displayedComponents: .hourAndMinute)
                        if kind == .exit {
                            TextField("Ritirato da", text: $pickup)
                        }
                    }
                }

                if !config.otherInfo.isEmpty {
                    Section {
                        ForEach(config.otherInfo) { info in
                            Toggle(info.desc ?? "Voce \(info.id)", isOn: Binding(
                                get: { otherInfo.contains(info.id) },
                                set: { if $0 { otherInfo.insert(info.id) } else { otherInfo.remove(info.id) } }))
                        }
                    }
                }

                if let error {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(Palette.negative)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .formStyle(.grouped)
            .environment(\.timeZone, CVDate.timeZone)
            .navigationTitle(absence == nil ? "Nuova giustificazione" : "Giustifica")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSending {
                        ProgressView().controlSize(.small)
                    } else {
                        Button("Invia") { confirm = true }.disabled(!isComplete)
                    }
                }
            }
            .confirmationDialog("Inviare la giustificazione?", isPresented: $confirm) {
                Button("Invia") { Task { await send() } }
            } message: {
                Text("Viene registrata sul registro elettronico.")
            }
        }
        #if os(macOS)
        .frame(minWidth: 440, minHeight: 440)
        #endif
        .interactiveDismissDisabled(isSending)
        .onAppear(perform: prefill)
        .onChange(of: day) { _, newDay in
            if endDate < newDay || endDate > lastDay { endDate = newDay }
            proposeTime()
        }
        .onChange(of: kind) { proposeTime() }
    }

    /// Giustificazioni nuove: dagli ultimi 30 giorni a quanti giorni avanti consente la scuola.
    private var dayRange: ClosedRange<Date> {
        let today = cal.startOfDay(for: .now)
        let past = cal.date(byAdding: .day, value: -30, to: today)!
        let future = cal.date(byAdding: .day, value: max(config.maxDaysFuture ?? 30, 0), to: today)!
        return past...future
    }

    /// Le assenze di più giorni si giustificano insieme, entro il limite della scuola.
    private var lastDay: Date {
        cal.date(byAdding: .day, value: max(config.maxPeriodDays - 1, 0), to: day) ?? day
    }

    private func prefill() {
        if let absence {
            kind = JustificationKind(absence.kind) ?? .absence
            day = absence.date ?? cal.startOfDay(for: .now)
        } else if let first = allowedKinds.first, !allowedKinds.contains(kind) {
            kind = first
        }
        endDate = day
        if config.causals.count == 1 { causal = config.causals[0].code }
        proposeTime()
    }

    /// Orario proposto: l'inizio dell'ora indicata dal registro, oppure la 2ª ora per i ritardi e la 5ª per le uscite.
    private func proposeTime() {
        let weekday = cal.component(.weekday, from: day)
        let hour = absence?.evtHPos ?? (kind == .delay ? 2 : 5)
        let minutes = state.snapshot.timetable?.slots(on: weekday)
            .first { hour >= $0.hour && hour < $0.hour + $0.span }?.start ?? (8 * 60 + 10 + (hour - 1) * 60)
        time = cal.date(byAdding: .minute, value: minutes, to: cal.startOfDay(for: day)) ?? day
    }

    private func send() async {
        isSending = true
        error = nil
        defer { isSending = false }
        let request = JustificationRequest(kind: kind, causalCode: causal, start: day, end: endDate, reason: reason,
                                           otherInfo: Array(otherInfo).sorted(), time: time, pickup: pickup)
        do {
            try await state.submitJustification(request)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
