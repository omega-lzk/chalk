import ClasseVivaKit
import SwiftUI

/// "Cosa mi serve per domani?": verifiche, consegne di Classroom, annotazioni del registro, orario.
/// Su iPhone e iPad mostra Oggi oppure il prossimo giorno di scuola (`AppState.focusDay`); su Mac sempre il secondo.
struct TomorrowView: View {
    @Environment(AppState.self) var state

    var body: some View {
        let day = state.shownDay

        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                PageHeader(title: state.focusTitle)

                // Al cambio di giorno la pagina scorre di lato: Oggi sta a sinistra, Domani a destra.
                // Nello ZStack i due giorni si sovrappongono durante l'animazione invece di impilarsi;
                // la direzione dipende solo da quale giorno è la vista, così entrata e uscita vanno d'accordo.
                #if os(Android)
                dayContent(day)
                #else
                ZStack(alignment: .top) {
                    dayContent(day)
                        .id(state.focusDay)
                        .transition(.move(edge: state.focusDay == .today ? .leading : .trailing).combined(with: .opacity))
                }
                .clipped()
                #endif

                StatsStrip()
            }
            .pagePadding()
        }
        .redacted(reason: state.snapshot.updatedAt == nil && state.isRefreshing ? .placeholder : [])
        .navigationTitle(state.focusTitle)
        #if os(Android)
        // Su Android il passaggio Oggi ↔ Domani è un pulsante in alto (su iPhone è il menu a tendina).
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(state.focusDay == .today ? state.nextSchoolDayTitle : "Oggi") { state.toggleFocusDay() }
            }
        }
        #endif
        #if os(iOS)
        .pullMenu(centerTitle: state.focusDay == .today ? state.nextSchoolDayTitle : "Oggi",
                  centerSymbol: state.focusDay == .today ? "sunrise" : "sun.max",
                  onSwitch: { withAnimation(.smooth) { state.toggleFocusDay() } },
                  onReload: {
                      guard !state.isRefreshing else { return }
                      Task { await state.refresh() }
                  })
        .toolbar {
            // Senza `.refreshable` qui non c'è lo spinner di sistema: lo mostra la barra in alto.
            if state.isRefreshing {
                ToolbarItem(placement: .topBarLeading) { ProgressView() }
            }
        }
        #endif
    }

    @ViewBuilder private func dayContent(_ day: Date) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            if state.focusDay == .today && !state.isSchoolDayToday {
                ChalkEmptyState("Oggi niente lezioni", systemImage: "sun.max")
            } else {
                DayCards(day: day)
            }

            UpcomingDaysCard(after: day)
        }
    }
}

/// Verifiche, consegne, orario e annotazioni di un giorno.
struct DayCards: View {
    let day: Date
    @Environment(AppState.self) var state
    @Environment(\.isCompact) var isCompact

    var body: some View {
        let events = state.focusItems(on: day)
        let tests = events.filter { $0.category == .test }
        let others = events.filter { $0.category != .test }
        // Una verifica del weekend non segna "Verifica" sulle ore del lunedì.
        let ownTests = tests.filter { state.fromLabel(for: $0, on: day) == nil }
        let tasks = state.tasks(dueOn: day)

        if !tests.isEmpty { TestsBanner(day: day, tests: tests) }

        #if os(iOS) || os(Android)
        // I voti presi oggi: solo nella pagina Oggi, non in Domani.
        if state.focusDay == .today {
            let grades = state.grades(on: day)
            if !grades.isEmpty { GradesTodayCard(grades: grades) }
        }
        #endif

        if isCompact {
            DeliveriesCard(tasks: tasks)
            ScheduleCard(day: day, tests: ownTests)
            if !others.isEmpty { RegisterCard(day: day, events: others) }
        } else {
            HStack(alignment: .top, spacing: 18) {
                VStack(spacing: 18) {
                    DeliveriesCard(tasks: tasks)
                    if !others.isEmpty { RegisterCard(day: day, events: others) }
                }
                .frame(maxWidth: .infinity)

                ScheduleCard(day: day, tests: ownTests)
                    .frame(width: 340)
            }
        }
    }
}

#if os(iOS) || os(Android)
struct GradesTodayCard: View {
    let grades: [Grade]

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                CardHeader(title: grades.count == 1 ? "Voto di oggi" : "Voti di oggi", symbol: "star.fill", tint: Palette.event)
                DayGradesList(grades: grades)
            }
        }
    }
}
#endif

// MARK: - Verifiche

struct TestsBanner: View {
    @Environment(AppState.self) var state
    let day: Date
    let tests: [AgendaEvent]

    var body: some View {
        Card(tint: Palette.test) {
            HStack(alignment: .top, spacing: 16) {
                chalkIcon("pencil.and.list.clipboard")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(Palette.test.gradient, in: .rect(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 12) {
                    Text(tests.count == 1 ? "Verifica in arrivo" : "\(tests.count) verifiche in arrivo")
                        .font(.title3.weight(.semibold))
                    ForEach(tests) {
                        AnnotationRow(event: $0, subject: state.subject(for: $0), from: state.fromLabel(for: $0, on: day))
                    }
                }
            }
        }
    }
}

// MARK: - Consegne (Classroom)

struct DeliveriesCard: View {
    @Environment(AppState.self) var state
    let tasks: [ClassroomTask]

    var body: some View {
        let missing = state.missingTasks
        let done = tasks.filter { state.isDone($0) }.count
        Card(tint: Palette.homework) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    CardHeader(title: "Classroom", symbol: "classroom", tint: Palette.homework)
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
                    chalkLabel(missing.count == 1 ? "1 compito scaduto non consegnato" : "\(missing.count) compiti scaduti non consegnati", "exclamationmark.circle.fill")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Palette.test)
                    ForEach(missing.prefix(3)) { ClassroomTaskRow(task: $0, showDate: true) }
                }
            }
        }
    }
}

struct ConnectClassroomHint: View {
    @Environment(AppState.self) var state

    var body: some View {
        HStack(spacing: 12) {
            chalkIcon("link.badge.plus").font(.title2).foregroundStyle(Palette.homework)
            Text("Collega Google Classroom").font(.headline)
            Spacer()
            Button("Collega…") { state.section = .homework }
                .chalkProminentButton()
        }
    }
}

struct ProgressRing: View {
    let done: Int
    let total: Int

    var body: some View {
        let progress = total == 0 ? 0 : Double(done) / Double(total)
        HStack(spacing: 8) {
            Text("\(done)/\(total)").font(.subheadline.chalkMonospacedDigit()).foregroundStyle(.secondary)
            ZStack {
                Circle().stroke(Palette.quaternary, lineWidth: 4)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(progress == 1 ? Palette.positive : Palette.homework, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                if progress == 1 {
                    chalkIcon("checkmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(Palette.positive)
                }
            }
            .frame(width: 22, height: 22)
            .animation(.smooth, value: progress)
        }
    }
}

// MARK: - Registro

struct RegisterCard: View {
    @Environment(AppState.self) var state
    let day: Date
    let events: [AgendaEvent]

    var body: some View {
        Card(tint: Palette.event) {
            VStack(alignment: .leading, spacing: 14) {
                CardHeader(title: "Dal registro", symbol: "text.book.closed.fill", tint: Palette.event)
                ForEach(events) { event in
                    AnnotationRow(event: event, subject: state.subject(for: event),
                                  from: state.fromLabel(for: event, on: day))
                    if event.id != events.last?.id { Divider().padding(.leading, 16) }
                }
            }
        }
    }
}

// MARK: - Orario

struct ScheduleCard: View {
    @Environment(AppState.self) var state
    let day: Date
    let tests: [AgendaEvent]
    #if os(iOS) || os(Android)
    @State var choosingClass = false
    #endif

    /// Perché la scheda è vuota: giorno senza lezioni, oppure orario che manca e il motivo.
    private var emptyText: String {
        if state.snapshot.timetable != nil { return "Nessuna lezione in orario" }
        return state.snapshot.timetableStatus?.message ?? "Orario non ancora disponibile in bacheca"
    }

    var body: some View {
        let weekday = CVDate.calendar.component(.weekday, from: day)
        let slots = state.snapshot.timetable?.slots(on: weekday) ?? []
        let testSubjects = Set(tests.compactMap { state.subject(for: $0) })
        Card {
            VStack(alignment: .leading, spacing: 14) {
                CardHeader(title: "Orario", symbol: "clock.fill", tint: .indigo,
                           trailing: slots.isEmpty ? nil : "\(slots.reduce(0) { $0 + $1.span }) ore")
                if slots.isEmpty {
                    EmptyHint(text: emptyText, symbol: "questionmark.circle")
                    #if os(iOS) || os(Android)
                    if state.snapshot.timetable == nil, state.snapshot.timetableStatus?.needsChoice == true {
                        Button("Scegli la classe") { choosingClass = true }
                            .buttonStyle(.bordered)
                    }
                    #endif
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(slots) { slot in
                            SlotRow(slot: slot, hasTest: testSubjects.contains(SubjectNames.base(slot.subject)))
                        }
                    }
                }
            }
        }
        #if os(iOS) || os(Android)
        .sheet(isPresented: $choosingClass) {
            TimetableClassSheet()
        }
        #endif
    }
}

struct SlotRow: View {
    let slot: TimetableSlot
    let hasTest: Bool

    var body: some View {
        let tint = Palette.subject(slot.subject)
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .trailing, spacing: 0) {
                Text(Fmt.minutes(slot.start)).font(.caption.weight(.semibold).chalkMonospacedDigit())
                Text(Fmt.minutes(slot.end)).font(.caption2.chalkMonospacedDigit()).foregroundStyle(Palette.tertiary)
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
struct UpcomingDaysCard: View {
    @Environment(AppState.self) var state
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

struct DayLine: View {
    @Environment(AppState.self) var state
    let day: Date

    var body: some View {
        let events = state.focusItems(on: day).sorted { $0.category.order < $1.category.order }
        let tasks = state.tasks(dueOn: day)
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                Text(Fmt.weekdayShort(day)).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text(Fmt.dayNumber(day)).font(.system(.title2, design: .rounded).weight(.bold))
            }
            .frame(width: 44, alignment: .leading)

            if events.isEmpty && tasks.isEmpty {
                Text("Niente in agenda").font(.callout).foregroundStyle(Palette.tertiary).padding(.top, 8)
            } else {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(events) { event in
                        UpcomingItem(symbol: event.category.symbol, tint: event.category.tint,
                                     kind: event.category.title,
                                     subject: state.subject(for: event) ?? event.teacherName ?? "",
                                     text: event.firstLine, from: state.fromLabel(for: event, on: day))
                    }
                    ForEach(tasks) { task in
                        UpcomingItem(symbol: state.isDone(task) ? "checkmark.circle.fill" : "tray.and.arrow.up.fill",
                                     tint: state.isDone(task) ? Palette.positive : Palette.homework,
                                     kind: "Consegna", subject: task.subject, text: task.title)
                    }
                }
                .padding(.top, 4)
                #if os(iOS)
                .layoutPriority(1)
                #endif
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
    }
}

struct UpcomingItem: View {
    let symbol: String
    let tint: Color
    let kind: String
    let subject: String
    let text: String
    var from: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            // Solo l'icona distingue verifica, compiti e annotazioni: il testo lascia spazio a materia e argomento.
            chalkIcon(symbol).font(.callout).foregroundStyle(tint).frame(width: 20)
                .chalkAccessibilityLabel(kind)
            if !subject.isEmpty {
                Text(subject).font(.callout.weight(.medium)).foregroundStyle(Palette.subject(subject))
            }
            Text(text).font(.callout).foregroundStyle(.secondary).lineLimit(1)
            if let from {
                Spacer(minLength: 8)
                Text(from).font(.caption).foregroundStyle(.secondary).fixedSize()
            }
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
struct StatsStrip: View {
    @Environment(AppState.self) var state

    var body: some View {
        let average = state.grades.generalAverage
        let official = state.officialAbsence
        let unread = state.snapshot.notices.filter { !$0.isRead }.count
        let lastGrade = state.grades.first

        Group {
            TileRow(spacing: 12) {
                Stat(value: Fmt.average(average), label: "Media generale", tint: Palette.grade(average)) { state.section = .grades }
                if let lastGrade {
                    Stat(value: lastGrade.displayValue ?? "–", label: "Ultimo voto · \(lastGrade.subject)",
                         tint: Palette.grade(lastGrade.decimalValue)) { state.section = .grades }
                }
                Stat(value: official.map { Fmt.percent($0.ratio) } ?? "–", label: "Assenze",
                     tint: Palette.absenceTint(official?.ratio)) { state.section = .absences }
                Stat(value: "\(unread)", label: "Circolari nuove", tint: unread > 0 ? .accentColor : .secondary) { state.section = .noticeboard }
            }
        }
    }

    struct Stat: View {
        let value: String
        let label: String
        let tint: Color
        let action: () -> Void

        var body: some View {
            Button(action: action) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(value)
                        .font(.system(size: 24, weight: .bold, design: .rounded).chalkMonospacedDigit())
                        .foregroundStyle(tint)
                    Text(label).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .chalkTapArea()
            }
            .buttonStyle(.plain)
            .tileBackground()
        }
    }
}

#if DEBUG && !os(Android)
#Preview {
    NavigationStack { TomorrowView() }.previewEnvironment()
}
#endif
