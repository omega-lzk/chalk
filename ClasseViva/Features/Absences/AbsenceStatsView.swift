#if os(iOS)
import ClasseVivaKit
import SwiftUI

/// Statistiche delle assenze: un riquadro per mese, un punto per giorno di scuola (verde presenza, arancione ritardo,
/// azzurro uscita, rosso assenza, grigio giorni che devono ancora venire). Toccando il mese si vedono i suoi eventi.
struct AbsenceStatsView: View {
    @Environment(AppState.self) var state
    @State var expanded: Set<Date> = []

    private static let dotsPerRow = 15

    var body: some View {
        let months = AbsenceMonths.months(absences: state.snapshot.absences, lessons: state.snapshot.yearLessons, today: .now,
                                          weekdays: state.schoolWeekdays)
            .filter { !$0.days.isEmpty }
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                legend
                ForEach(months) { month in
                    monthCard(month)
                }
            }
            .pagePadding()
        }
        .navigationTitle("Statistiche")
    }

    private var legend: some View {
        HStack(spacing: 14) {
            legendItem("Presenza", Palette.positive)
            legendItem("Ritardo", Palette.warning)
            legendItem("Uscita", Palette.info)
            legendItem("Assenza", Palette.negative)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private func legendItem(_ title: String, _ color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(title)
        }
    }

    private func color(_ state: AbsenceDayState) -> Color {
        switch state {
        case .present: Palette.positive
        case .delay: Palette.warning
        case .exit: Palette.info
        case .absence: Palette.negative
        case .future: Color.gray.opacity(0.35)
        }
    }

    private func name(_ month: AbsenceMonth) -> String {
        month.start.formatted(.dateTime.month(.wide).locale(Fmt.locale)).capitalizedFirst
    }

    private func monthCard(_ month: AbsenceMonth) -> some View {
        let events = month.days.filter { !$0.events.isEmpty }
        let isOpen = expanded.contains(month.start)
        return Card(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                Button {
                    guard !events.isEmpty else { return }
                    if isOpen { expanded.remove(month.start) } else { expanded.insert(month.start) }
                } label: {
                    HStack {
                        Text(name(month)).font(.headline)
                        Spacer()
                        if !events.isEmpty {
                            Image(systemName: isOpen ? "chevron.up" : "chevron.down").foregroundStyle(.secondary)
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)

                dots(month)

                if isOpen {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(events) { day in
                            ForEach(day.events) { event in
                                HStack(spacing: 10) {
                                    Circle().fill(event.kind.tint).frame(width: 8, height: 8)
                                    Text(Fmt.dayMonth(day.date)).font(.subheadline.weight(.medium))
                                    Text(event.kind.title).font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func dots(_ month: AbsenceMonth) -> some View {
        let rows = stride(from: 0, to: month.days.count, by: Self.dotsPerRow).map {
            Array(month.days[$0..<min($0 + Self.dotsPerRow, month.days.count)])
        }
        return VStack(alignment: .leading, spacing: 6) {
            ForEach(rows.indices, id: \.self) { index in
                HStack(spacing: 6) {
                    ForEach(rows[index]) { day in
                        Circle().fill(color(day.state)).frame(width: 12, height: 12)
                    }
                }
            }
        }
    }
}
#endif
