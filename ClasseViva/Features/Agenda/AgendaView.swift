import ClasseVivaKit
import SwiftUI

/// Settimana scolastica a colonne, come un diario aperto.
struct AgendaView: View {
    @Environment(AppState.self) private var state
    @State private var weekStart = CVDate.calendar.dateInterval(of: .weekOfYear, for: .now)!.start
    @State private var filter: Filter = .all
    @Environment(\.isCompact) private var isCompact

    enum Filter: String, CaseIterable, Identifiable {
        case all = "Tutto", tests = "Verifiche", homework = "Compiti assegnati", notes = "Annotazioni"
        var id: Self { self }

        /// Per il selettore su iPhone, dove le etichette lunghe non entrano.
        var shortTitle: String {
            switch self {
            case .all: "Tutto"
            case .tests: "Verifiche"
            case .homework: "Compiti"
            case .notes: "Note"
            }
        }
    }

    private let cal = CVDate.calendar

    private var days: [Date] {
        (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: weekStart) }.filter { day in
            state.schoolWeekdays.contains(cal.component(.weekday, from: day)) || !state.items(on: day).isEmpty
        }
    }

    var body: some View {
        if isCompact {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    ForEach(days, id: \.self) { day in
                        DayColumn(day: day, events: events(on: day), tasks: tasks(on: day))
                    }
                }
                .pagePadding()
            }
            .navigationTitle("Agenda")
        } else {
            columns
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: "Agenda", subtitle: weekTitle) {
                GlassEffectContainer {
                    HStack(spacing: 0) {
                        Button("Settimana precedente", systemImage: "chevron.left") { move(-1) }
                        Button("Oggi") { withAnimation(.smooth) { weekStart = cal.dateInterval(of: .weekOfYear, for: .now)!.start } }
                        Button("Settimana successiva", systemImage: "chevron.right") { move(1) }
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
                }
            }

            Picker("Mostra", selection: $filter) {
                ForEach(Filter.allCases) { Text(isCompact ? $0.shortTitle : $0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize(horizontal: !isCompact, vertical: false)
        }
    }

    /// Mac e iPad: la settimana a colonne affiancate.
    private var columns: some View {
        VStack(alignment: .leading, spacing: 18) {
            header

            GeometryReader { proxy in
                let spacing: CGFloat = 12
                let count = CGFloat(max(days.count, 1))
                let width = max(230, (proxy.size.width - spacing * (count - 1)) / count)
                ScrollView([.horizontal, .vertical]) {
                    HStack(alignment: .top, spacing: spacing) {
                        ForEach(days, id: \.self) { day in
                            DayColumn(day: day, events: events(on: day), tasks: tasks(on: day))
                                .frame(width: width)
                        }
                    }
                    .padding(.bottom, 20)
                }
                .scrollIndicators(.automatic)
            }
        }
        .pagePadding()
        .navigationTitle("Agenda")
    }

    private var weekTitle: String {
        let end = days.last ?? weekStart
        return "\(Fmt.dayMonth(weekStart)) – \(Fmt.dayMonth(end)) \(cal.component(.year, from: end))"
    }

    private func move(_ weeks: Int) {
        withAnimation(.smooth) { weekStart = cal.date(byAdding: .weekOfYear, value: weeks, to: weekStart)! }
    }

    private func events(on day: Date) -> [AgendaEvent] {
        state.items(on: day)
            .filter {
                switch filter {
                case .all: true
                case .tests: $0.category == .test
                case .homework: $0.category == .homework
                case .notes: $0.category == .note
                }
            }
            .sorted { ($0.category.order, $0.begin ?? .distantPast) < ($1.category.order, $1.begin ?? .distantPast) }
    }

    private func tasks(on day: Date) -> [ClassroomTask] {
        filter == .all || filter == .homework ? state.tasks(dueOn: day) : []
    }
}

private struct DayColumn: View {
    @Environment(AppState.self) private var state
    let day: Date
    let events: [AgendaEvent]
    let tasks: [ClassroomTask]

    private var isToday: Bool { CVDate.calendar.isDateInToday(day) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Fmt.weekday(day)).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                Text(day.formatted(.dateTime.day()))
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(isToday ? .white : .primary)
                    .padding(.horizontal, isToday ? 7 : 0)
                    .background { if isToday { Capsule().fill(Color.accentColor.gradient) } }
            }
            .padding(.bottom, 2)

            if events.isEmpty && tasks.isEmpty {
                Text("Niente in agenda").font(.callout).foregroundStyle(.tertiary)
            }
            ForEach(events) { event in
                EventTile(event: event, subject: state.subject(for: event))
                    .contextMenu {
                        Button("Copia testo", systemImage: "doc.on.doc") { Clipboard.copy(event.text) }
                    }
            }
            ForEach(tasks) { task in
                TaskTile(task: task)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(isToday ? AnyShapeStyle(Color.accentColor.opacity(0.07)) : AnyShapeStyle(.background.secondary))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(isToday ? AnyShapeStyle(Color.accentColor.opacity(0.35)) : AnyShapeStyle(.separator.opacity(0.5)),
                              lineWidth: isToday ? 1 : 0.5)
        )
    }
}

private struct EventTile: View {
    let event: AgendaEvent
    let subject: String?
    @State private var expanded = false

    /// Oltre questa lunghezza il testo parte chiuso e si espande con un clic.
    private var isLong: Bool { event.text.count > 160 || event.text.filter(\.isNewline).count > 3 }

    var body: some View {
        let tint = subject.map(Palette.subject) ?? event.category.tint
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: event.category.symbol).font(.caption2)
                Text(subject ?? event.category.title).lineLimit(1)
                Spacer(minLength: 4)
                if event.hasTime, let begin = event.begin {
                    Text(Fmt.time(begin)).monospacedDigit()
                }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(tint)

            if event.category == .test {
                Pill(text: "Verifica", tint: Palette.test)
            }

            Text(event.text)
                .font(.body)
                .lineLimit(expanded || !isLong ? nil : 5)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)

            HStack(spacing: 4) {
                if let teacher = event.teacherName {
                    Label(teacher, systemImage: "person.fill")
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if isLong {
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.11), in: .rect(cornerRadius: 12, style: .continuous))
        .contentShape(.rect)
        .onTapGesture { if isLong { withAnimation(.smooth(duration: 0.25)) { expanded.toggle() } } }
    }
}

private struct TaskTile: View {
    @Environment(AppState.self) private var state
    @Environment(\.openURL) private var openURL
    let task: ClassroomTask

    var body: some View {
        let tint = Palette.subject(task.subject)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "tray.and.arrow.up.fill").font(.caption2)
                Text(task.subject).lineLimit(1)
                Spacer(minLength: 4)
                if task.hasDueTime, let due = task.due { Text(Fmt.time(due)).monospacedDigit() }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(tint)
            Text(task.title)
                .font(.body)
                .strikethrough(state.isDone(task))
                .fixedSize(horizontal: false, vertical: true)
            Pill(text: task.statusTitle, tint: task.statusTint)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.08), in: .rect(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(tint.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
        .onTapGesture { if let link = task.link { openURL(link) } }
        .help("Consegna su Google Classroom")
    }
}
