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
        case .absence: Color(red: 0.90, green: 0.30, blue: 0.35)
        case .delay, .shortDelay: Color(red: 0.95, green: 0.60, blue: 0.15)
        case .exit: Color(red: 0.35, green: 0.45, blue: 0.95)
        case .other: .secondary
        }
    }
}

struct AbsencesView: View {
    @Environment(AppState.self) private var state
    @Environment(\.isCompact) private var isCompact

    var body: some View {
        let absences = state.snapshot.absences
        let stats = state.absenceStats
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                PageHeader(title: "Assenze", subtitle: "Anno scolastico in corso")

                HoursCard(stats: stats)

                TileRow(spacing: 14) {
                    tile(absences.filter { $0.kind == .absence }.count, "Giorni di assenza", kind: .absence)
                    tile(absences.filter { $0.kind == .delay || $0.kind == .shortDelay }.count, "Ritardi", kind: .delay)
                    tile(absences.filter { $0.kind == .exit }.count, "Uscite", kind: .exit)
                    let pending = absences.filter { $0.isJustified == false }.count
                    Card(tint: pending > 0 ? .orange : nil) {
                        VStack(alignment: .leading, spacing: 4) {
                            Image(systemName: pending > 0 ? "exclamationmark.bubble.fill" : "checkmark.bubble.fill")
                                .foregroundStyle(pending > 0 ? .orange : .green)
                            Text("\(pending)").font(.system(size: 30, weight: .bold, design: .rounded))
                            Text("Da giustificare").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }

                if absences.isEmpty {
                    ContentUnavailableView("Presenza perfetta", systemImage: "hand.thumbsup",
                                           description: Text("Nessuna assenza, ritardo o uscita registrati."))
                        .padding(.top, 40)
                } else {
                    Card(padding: 6) {
                        VStack(spacing: 0) {
                            ForEach(absences) { absence in
                                row(absence, hours: stats.hoursByAbsence[absence.evtId] ?? 0)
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
    }

    private func tile(_ count: Int, _ label: String, kind: Absence.Kind) -> some View {
        Card(tint: kind.tint) {
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: kind.symbol).foregroundStyle(kind.tint)
                Text("\(count)").font(.system(size: 30, weight: .bold, design: .rounded))
                Text(label).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func row(_ absence: Absence, hours: Int) -> some View {
        HStack(spacing: 14) {
            Image(systemName: absence.kind.symbol)
                .foregroundStyle(absence.kind.tint)
                .frame(width: 34, height: 34)
                .background(absence.kind.tint.opacity(0.13), in: .rect(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(absence.kind.title).font(.headline)
                Text(absence.date.map(Fmt.long) ?? absence.evtDate).font(.caption).foregroundStyle(.secondary)
                // Su iPhone lo stato va sotto la data, altrimenti la riga non entra.
                if isCompact { justification(absence).padding(.top, 2) }
            }
            Spacer()
            Text(hours == 0 ? "0 ore" : hours == 1 ? "1 ora" : "\(hours) ore")
                .font(.callout.monospacedDigit().weight(.medium))
                .foregroundStyle(hours == 0 ? .tertiary : .secondary)
                .frame(width: 60, alignment: .trailing)
            if !isCompact { justification(absence) }
        }
        .padding(12)
    }

    @ViewBuilder private func justification(_ absence: Absence) -> some View {
        if absence.isJustified == true {
            Pill(text: absence.justifReasonDesc?.capitalizedFirst ?? "Giustificata", tint: .green)
        } else {
            Pill(text: "Da giustificare", tint: .orange)
        }
    }
}

/// Ore perse, percentuale sulle ore svolte e distanza dal limite del 25% del monte ore.
private struct HoursCard: View {
    let stats: AbsenceStats
    @Environment(\.isCompact) private var isCompact

    var body: some View {
        let ratio = stats.ratioOfHeld ?? 0
        let tint = Palette.absenceTint(stats.ratioOfHeld)
        let layout = isCompact ? AnyLayout(VStackLayout(alignment: .leading, spacing: 20))
                               : AnyLayout(HStackLayout(alignment: .center, spacing: 28))
        Card(tint: tint) {
            layout {
                ZStack {
                    Circle().stroke(.quaternary, lineWidth: 12)
                    Circle()
                        .trim(from: 0, to: min(ratio / AbsenceStats.limitRatio, 1))
                        .stroke(tint.gradient, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text(stats.ratioOfHeld.map(Fmt.percent) ?? "–")
                            .font(.system(size: 30, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(tint)
                        Text("delle ore svolte").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 130, height: 130)
                .frame(maxWidth: isCompact ? .infinity : nil)
                .help("L'anello è pieno al 25%, il limite oltre il quale l'anno non è valido")

                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(stats.absentHours)")
                            .font(.system(size: 44, weight: .bold, design: .rounded).monospacedDigit())
                        Text("ore di assenza").font(.title3).foregroundStyle(.secondary)
                    }
                    Text("su \(stats.heldHours) ore di lezione svolte finora")
                        .foregroundStyle(.secondary)

                    if let annual = stats.annualHours, let max = stats.maxAbsentHours, let remaining = stats.remainingHours {
                        VStack(alignment: .leading, spacing: 6) {
                            ProgressView(value: Double(min(stats.absentHours, max)), total: Double(Swift.max(max, 1)))
                                .tint(tint)
                            HStack {
                                Text("\(stats.absentHours) di \(max) ore consentite (25% di \(annual))")
                                Spacer()
                                Text(remaining == 0 ? "Limite raggiunto" : "Ne restano \(remaining)")
                                    .fontWeight(.semibold)
                                    .foregroundStyle(remaining == 0 ? Palette.test : .primary)
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}
