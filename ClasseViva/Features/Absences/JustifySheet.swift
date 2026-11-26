import ClasseVivaKit
import SwiftUI

/// Giustificazione dal libretto web: causale, motivo e, per ritardi e uscite, l'orario.
/// Prima dell'invio chiede conferma: finisce sul registro elettronico.
struct JustifySheet: View {
    let absence: Absence
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var causal = ""
    @State private var reason = ""
    @State private var endDate = Date.now
    @State private var time = Date.now
    @State private var pickup = ""
    @State private var otherInfo: Set<Int> = []
    @State private var isSending = false
    @State private var confirm = false
    @State private var error: String?

    private var kind: JustificationKind { JustificationKind(absence.kind) ?? .absence }
    private var config: LibrettoConfig { state.librettoConfig ?? LibrettoConfig(causals: []) }
    private var day: Date { absence.date ?? CVDate.calendar.startOfDay(for: .now) }

    private var isComplete: Bool {
        !causal.isEmpty && !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (kind != .exit || !pickup.trimmingCharacters(in: .whitespaces).isEmpty)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Evento", value: absence.kind.title)
                    LabeledContent("Data", value: Fmt.long(day))
                    if kind == .absence {
                        DatePicker("Fino al", selection: $endDate, in: day...lastDay, displayedComponents: .date)
                            .environment(\.timeZone, CVDate.timeZone)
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
                            .environment(\.timeZone, CVDate.timeZone)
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
                            .foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Giustifica")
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
        .frame(minWidth: 440, minHeight: 420)
        #endif
        .interactiveDismissDisabled(isSending)
        .onAppear(perform: prefill)
    }

    /// Le assenze di più giorni si giustificano insieme, entro il limite della scuola.
    private var lastDay: Date {
        CVDate.calendar.date(byAdding: .day, value: max(config.maxPeriodDays - 1, 0), to: day) ?? day
    }

    private func prefill() {
        endDate = day
        if config.causals.count == 1 { causal = config.causals[0].code }
        // Orario proposto: l'inizio dell'ora di lezione indicata dal registro, se c'è l'orario.
        let weekday = CVDate.calendar.component(.weekday, from: day)
        let hour = absence.evtHPos ?? (kind == .delay ? 2 : 5)
        let minutes = state.snapshot.timetable?.slots(on: weekday)
            .first { hour >= $0.hour && hour < $0.hour + $0.span }?.start ?? (8 * 60 + 10 + (hour - 1) * 60)
        time = CVDate.calendar.date(byAdding: .minute, value: minutes, to: day) ?? day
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
