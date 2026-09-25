import ClasseVivaKit
import SwiftUI

/// "Cosa mi serve per domani?": verifiche, consegne di Classroom, annotazioni del registro, orario.
struct TomorrowView: View {
    @Environment(AppState.self) private var state
    @Environment(\.isCompact) private var isCompact

    private let cal = CVDate.calendar

    var body: some View {
        let day = state.nextSchoolDay
        let events = state.items(on: day)
        let tests = events.filter { $0.category == .test }
        let others = events.filter { $0.category != .test }
        let tasks = state.tasks(dueOn: day)

        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                PageHeader(title: title(for: day), subtitle: subtitle(day: day, tasks: tasks, tests: tests))

                if !tests.isEmpty { TestsBanner(tests: tests) }

                if isCompact {
                    DeliveriesCard(tasks: tasks)
                    ScheduleCard(day: day, tests: tests)
                    if !others.isEmpty { RegisterCard(events: others) }
                } else {
                    HStack(alignment: .top, spacing: 18) {
                        VStack(spacing: 18) {
                            DeliveriesCard(tasks: tasks)
                            if !others.isEmpty { RegisterCard(events: others) }
                        }
                        .frame(maxWidth: .infinity)

                        ScheduleCard(day: day, tests: tests)
                            .frame(width: 340)
                    }
                }

                UpcomingDaysCard(after: day)

                StatsStrip()
            }
            .pagePadding()
        }
        .redacted(reason: state.snapshot.updatedAt == nil && state.isRefreshing ? .placeholder : [])
        .navigationTitle(title(for: day))
    }

    private func title(for day: Date) -> String {
        cal.isDateInTomorrow(day) ? "Domani" : Fmt.weekday(day)
    }

    private func subtitle(day: Date, tasks: [ClassroomTask], tests: [AgendaEvent]) -> String {
        var parts = [Fmt.long(day)]
        let pending = tasks.filter { !state.isDone($0) }.count
        if pending > 0 { parts.append(pending == 1 ? "1 consegna" : "\(pending) consegne") }
        if !tests.isEmpty { parts.append(tests.count == 1 ? "1 verifica" : "\(tests.count) verifiche") }
        if pending == 0 && tests.isEmpty { parts.append("giornata tranquilla") }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Verifiche

private struct TestsBanner: View {
    @Environment(AppState.self) private var state
    let tests: [AgendaEvent]

    var body: some View {
        Card(tint: Palette.test) {
            HStack(alignment: .top, spacing: 16) {
                Image(systemName: "pencil.and.list.clipboard")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(Palette.test.gradient, in: .rect(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 12) {
                    Text(tests.count == 1 ? "Verifica in arrivo" : "\(tests.count) verifiche in arrivo")
                        .font(.title3.weight(.semibold))
                    ForEach(tests) { AnnotationRow(event: $0, subject: state.subject(for: $0)) }
                }
            }
        }
    }
}

// MARK: - Consegne (Classroom)

private struct DeliveriesCard: View {
    @Environment(AppState.self) private var state
    let tasks: [ClassroomTask]

    var body: some View {
        let missing = state.missingTasks
        let done = tasks.filter { state.isDone($0) }.count
        Card(tint: Palette.homework) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    CardHeader(title: "Compiti da consegnare", symbol: "book.closed.fill", tint: Palette.homework)
                    if !tasks.isEmpty { ProgressRing(done: done, total: tasks.count) }
                }
                if !state.isClassroomConnected {
                    ConnectClassroomHint()
                } else if tasks.isEmpty {
                    EmptyHint(text: "Nessuna consegna su Classroom. Goditela!", symbol: "party.popper")
                } else {
                    ForEach(tasks) { task in
                        ClassroomTaskRow(task: task)
                        if task.id != tasks.last?.id { Divider().padding(.leading, 34) }
                    }
                }
                if !missing.isEmpty {
                    Divider()
                    Label(missing.count == 1 ? "1 compito scaduto non consegnato" : "\(missing.count) compiti scaduti non consegnati",
                          systemImage: "exclamationmark.circle.fill")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Palette.test)
                    ForEach(missing.prefix(3)) { ClassroomTaskRow(task: $0, showDate: true) }
                }
            }
        }
    }
}

struct ConnectClassroomHint: View {
    @Environment(AppState.self) private var state

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "link.badge.plus").font(.title2).foregroundStyle(Palette.homework)
            VStack(alignment: .leading, spacing: 2) {
                Text("Collega Google Classroom").font(.headline)
                Text("I compiti arrivano da Classroom, con scadenze e stato di consegna.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Collega…") { state.section = .homework }
                .buttonStyle(.glassProminent)
        }
    }
}

private struct ProgressRing: View {
    let done: Int
    let total: Int

    var body: some View {
        let progress = total == 0 ? 0 : Double(done) / Double(total)
        HStack(spacing: 8) {
            Text("\(done)/\(total)").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
            ZStack {
                Circle().stroke(.quaternary, lineWidth: 4)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(progress == 1 ? Color.green : Palette.homework, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                if progress == 1 {
                    Image(systemName: "checkmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(.green)
                }
            }
            .frame(width: 22, height: 22)
            .animation(.smooth, value: progress)
        }
    }
}

// MARK: - Registro

private struct RegisterCard: View {
    @Environment(AppState.self) private var state
    let events: [AgendaEvent]

    var body: some View {
        Card(tint: Palette.event) {
            VStack(alignment: .leading, spacing: 14) {
                CardHeader(title: "Dal registro", symbol: "text.book.closed.fill", tint: Palette.event)
                ForEach(events) { event in
                    AnnotationRow(event: event, subject: state.subject(for: event))
                    if event.id != events.last?.id { Divider().padding(.leading, 16) }
                }
            }
        }
    }
}

// MARK: - Orario

private struct ScheduleCard: View {
    @Environment(AppState.self) private var state
    let day: Date
    let tests: [AgendaEvent]

    var body: some View {
        let weekday = CVDate.calendar.component(.weekday, from: day)
        let slots = state.snapshot.timetable?.slots(on: weekday) ?? []
        let testSubjects = Set(tests.compactMap { state.subject(for: $0) })
        Card {
            VStack(alignment: .leading, spacing: 14) {
                CardHeader(title: "Orario", symbol: "clock.fill", tint: .indigo,
                           trailing: slots.isEmpty ? nil : "\(slots.reduce(0) { $0 + $1.span }) ore")
                if slots.isEmpty {
                    EmptyHint(text: "Orario non ancora disponibile in bacheca", symbol: "questionmark.circle")
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(slots) { slot in
                            SlotRow(slot: slot, hasTest: testSubjects.contains(SubjectNames.base(slot.subject)))
                        }
                    }
                    if let title = state.snapshot.timetable?.title, !title.isEmpty {
                        Text(title.trimmingCharacters(in: CharacterSet(charactersIn: "- ")))
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        }
    }
}

private struct SlotRow: View {
    let slot: TimetableSlot
    let hasTest: Bool

    var body: some View {
        let tint = Palette.subject(slot.subject)
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .trailing, spacing: 0) {
                Text(Fmt.minutes(slot.start)).font(.caption.weight(.semibold).monospacedDigit())
                Text(Fmt.minutes(slot.end)).font(.caption2.monospacedDigit()).foregroundStyle(.tertiary)
            }
            .frame(width: 38, alignment: .trailing)
            RoundedRectangle(cornerRadius: 3)
                .fill(tint.gradient)
                .frame(width: 5)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(slot.subject).font(.subheadline.weight(.semibold))
                    if hasTest { Pill(text: "Verifica", tint: Palette.test) }
                }
                Text([slot.teachers.map(\.localizedCapitalized).joined(separator: ", "), slot.room]
                    .compactMap { $0?.nilIfEmpty }.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: CGFloat(slot.span) * 34, alignment: .top)
        .padding(.vertical, 2)
    }
}

// MARK: - Prossimi giorni

/// I giorni di scuola dopo domani, con quello che c'è davvero: verifiche, consegne, annotazioni.
private struct UpcomingDaysCard: View {
    @Environment(AppState.self) private var state
    let after: Date

    private var days: [Date] {
        var result: [Date] = []
        var day = after
        for _ in 0..<5 {
            day = state.schoolDay(after: day)
            result.append(day)
        }
        return result
    }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 4) {
                CardHeader(title: "Prossimi giorni", symbol: "calendar", tint: Palette.event)
                    .padding(.bottom, 10)
                ForEach(days, id: \.self) { day in
                    DayLine(day: day)
                    if day != days.last { Divider() }
                }
            }
        }
    }
}

private struct DayLine: View {
    @Environment(AppState.self) private var state
    let day: Date

    var body: some View {
        let events = state.items(on: day).sorted { $0.category.order < $1.category.order }
        let tasks = state.tasks(dueOn: day)
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                Text(Fmt.weekdayShort(day)).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text(day.formatted(.dateTime.day())).font(.system(.title2, design: .rounded).weight(.bold))
            }
            .frame(width: 44, alignment: .leading)

            if events.isEmpty && tasks.isEmpty {
                Text("Niente in agenda").font(.callout).foregroundStyle(.tertiary).padding(.top, 8)
            } else {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(events) { event in
                        UpcomingItem(symbol: event.category.symbol, tint: event.category.tint,
                                     kind: event.category.title,
                                     subject: state.subject(for: event) ?? event.teacherName ?? "",
                                     text: event.firstLine)
                    }
                    ForEach(tasks) { task in
                        UpcomingItem(symbol: state.isDone(task) ? "checkmark.circle.fill" : "tray.and.arrow.up.fill",
                                     tint: state.isDone(task) ? .green : Palette.homework,
                                     kind: "Consegna", subject: task.subject, text: task.title)
                    }
                }
                .padding(.top, 4)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
    }
}

private struct UpcomingItem: View {
    let symbol: String
    let tint: Color
    let kind: String
    let subject: String
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol).font(.caption).foregroundStyle(tint).frame(width: 16)
            Text(kind).font(.callout.weight(.semibold)).foregroundStyle(tint)
            if !subject.isEmpty {
                Text(subject).font(.callout.weight(.medium)).foregroundStyle(Palette.subject(subject))
            }
            Text(text).font(.callout).foregroundStyle(.secondary).lineLimit(1)
        }
    }
}

extension AgendaEvent.Category {
    var order: Int {
        switch self {
        case .test: 0
        case .homework: 1
        case .note: 2
        }
    }
}

// MARK: - Riepilogo

/// Numeri chiave in una fila di pillole di vetro.
private struct StatsStrip: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let average = state.snapshot.grades.average
        let stats = state.absenceStats
        let unread = state.snapshot.notices.filter { !$0.isRead }.count
        let lastGrade = state.snapshot.grades.first

        GlassEffectContainer(spacing: 12) {
            TileRow(spacing: 12) {
                Stat(value: Fmt.average(average), label: "Media generale", tint: Palette.grade(average)) { state.section = .grades }
                if let lastGrade {
                    Stat(value: lastGrade.displayValue ?? "–", label: "Ultimo voto · \(lastGrade.subject)",
                         tint: Palette.grade(lastGrade.decimalValue)) { state.section = .grades }
                }
                Stat(value: "\(stats.absentHours) h", label: stats.ratioOfHeld.map { "Assenze · \(Fmt.percent($0))" } ?? "Ore di assenza",
                     tint: Palette.absenceTint(stats.ratioOfHeld)) { state.section = .absences }
                Stat(value: "\(unread)", label: "Circolari nuove", tint: unread > 0 ? .accentColor : .secondary) { state.section = .noticeboard }
            }
        }
    }

    private struct Stat: View {
        let value: String
        let label: String
        let tint: Color
        let action: () -> Void

        var body: some View {
            Button(action: action) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(value)
                        .font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(tint)
                    Text(label).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 18))
        }
    }
}
