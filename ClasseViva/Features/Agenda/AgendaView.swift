import ClasseVivaKit
import SwiftUI

/// Mac: settimana scolastica a colonne, come un diario aperto.
/// iOS: un giorno per pagina, si scorre di lato; in alto i cinque giorni della settimana.
struct AgendaView: View {
    @Environment(AppState.self) var state
    @State var weekStart = CVDate.calendar.dateInterval(of: .weekOfYear, for: .now)!.start
    @State var filter: Filter = .all
    #if os(iOS) || os(Android)
    @State var selectedDay = AgendaView.defaultDay()
    #endif

    enum Filter: String, CaseIterable, Identifiable {
        case all = "Tutto", tests = "Verifiche", homework = "Compiti assegnati", notes = "Annotazioni"
        var id: Self { self }
    }

    private let cal = CVDate.calendar

    private var days: [Date] {
        (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: weekStart) }.filter { day in
            state.schoolWeekdays.contains(cal.component(.weekday, from: day)) || !state.items(on: day).isEmpty
        }
    }

    var body: some View {
        #if os(iOS) || os(Android)
        pager
        #else
        columns
        #endif
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: "Agenda") {
                ChalkGlassContainer {
                    HStack(spacing: 0) {
                        Button("Settimana precedente", systemImage: "chevron.left") { move(-1) }
                        Button("Oggi") { withAnimation(.smooth) { weekStart = cal.dateInterval(of: .weekOfYear, for: .now)!.start } }
                        Button("Settimana successiva", systemImage: "chevron.right") { move(1) }
                    }
                    .labelStyle(.iconOnly)
                    .chalkGlassButton()
                }
            }

            Picker("Mostra", selection: $filter) {
                ForEach(Filter.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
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
                            DayColumn(day: day, lessons: state.lessons(on: day), events: events(on: day), tasks: tasks(on: day))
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
        // Stato delle giustificazioni e pulsante Giustifica vengono dal libretto web: si carica una volta.
        .task { if state.librettoConfig == nil { await state.loadLibretto() } }
    }

    #if os(iOS) || os(Android)
    /// Lunedì–venerdì dell'anno scolastico (dai 30 giorni scorsi in poi), una pagina ciascuno.
    private static let pageWeekdays = 2...6

    /// Quattro settimane indietro e dieci avanti: abbastanza per sfogliare, poche pagine da preparare.
    private static func pageDays() -> [Date] {
        let cal = CVDate.calendar
        let range = CVDate.agendaRange()
        let today = cal.startOfDay(for: .now)
        let first = max(cal.startOfDay(for: range.start), cal.date(byAdding: .day, value: -28, to: today)!)
        let last = min(range.end, cal.date(byAdding: .day, value: 70, to: today)!)
        var days: [Date] = []
        var day = first
        while day <= last {
            if pageWeekdays.contains(cal.component(.weekday, from: day)) { days.append(day) }
            day = cal.date(byAdding: .day, value: 1, to: day)!
        }
        return days
    }

    /// Oggi, oppure il lunedì successivo nel fine settimana.
    private static func defaultDay() -> Date {
        let cal = CVDate.calendar
        var day = cal.startOfDay(for: .now)
        while !pageWeekdays.contains(cal.component(.weekday, from: day)) {
            day = cal.date(byAdding: .day, value: 1, to: day)!
        }
        return day
    }

    private func weekDays(of day: Date) -> [Date] {
        let monday = cal.dateInterval(of: .weekOfYear, for: day)!.start
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: monday) }
            .filter { Self.pageWeekdays.contains(cal.component(.weekday, from: $0)) }
    }

    private var pager: some View {
        let days = Self.pageDays()
        let available = Set(days)
        return VStack(spacing: 0) {
            WeekStrip(days: weekDays(of: selectedDay), selection: $selectedDay, available: available)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)

            TabView(selection: $selectedDay) {
                ForEach(days, id: \.self) { day in
                    ScrollView {
                        DayPage(day: day, absences: state.absences(on: day), grades: state.grades(on: day), lessons: state.lessons(on: day), events: events(on: day), tasks: tasks(on: day))
                            .padding(16)
                    }
                    .tag(day)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
        }
        .navigationTitle("Agenda")
        // Stato delle giustificazioni e pulsante Giustifica vengono dal libretto web: si carica una volta.
        .task { if state.librettoConfig == nil { await state.loadLibretto() } }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Oggi") { withAnimation(.smooth) { selectedDay = Self.defaultDay() } }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Mostra", selection: $filter) {
                        ForEach(Filter.allCases) { Text($0.rawValue).tag($0) }
                    }
                } label: {
                    Label("Filtro", systemImage: filter == .all ? "line.3.horizontal.decrease.circle"
                                                                : "line.3.horizontal.decrease.circle.fill")
                }
            }
        }
        .onAppear {
            // Fuori dall'anno scolastico (es. d'estate) si parte dal giorno più vicino.
            if !available.contains(selectedDay), let nearest = days.min(by: {
                abs($0.timeIntervalSince(selectedDay)) < abs($1.timeIntervalSince(selectedDay))
            }) {
                selectedDay = nearest
            }
        }
    }
    #endif

    private func move(_ weeks: Int) {
        withAnimation(.smooth) { weekStart = cal.date(byAdding: .weekOfYear, value: weeks, to: weekStart)! }
    }

    private func events(on day: Date) -> [AgendaEvent] {
        // Su iOS le pagine sono lun–ven: il lunedì raccoglie anche gli eventi del weekend.
        #if os(iOS) || os(Android)
        let items = state.items(on: day, shownWeekdays: Array(Self.pageWeekdays))
        #else
        let items = state.items(on: day)
        #endif
        return items
            .filter {
                switch filter {
                case .all: true
                case .tests: $0.category == .test
                case .homework: $0.category == .homework
                case .notes: $0.category == .note
                }
            }
            .sorted { first, second in
                if first.category.order != second.category.order { return first.category.order < second.category.order }
                return (first.begin ?? .distantPast) < (second.begin ?? .distantPast)
            }
    }

    private func tasks(on day: Date) -> [ClassroomTask] {
        filter == .all || filter == .homework ? state.tasks(dueOn: day) : []
    }
}

struct DayColumn: View {
    @Environment(AppState.self) var state
    let day: Date
    let lessons: [DayLesson]
    let events: [AgendaEvent]
    let tasks: [ClassroomTask]

    private var isToday: Bool { CVDate.calendar.isDateInToday(day) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Fmt.weekday(day)).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                Text(Fmt.dayNumber(day))
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(isToday ? .white : .primary)
                    .padding(.horizontal, isToday ? 7 : 0)
                    .background { if isToday { Capsule().fill(Color.accentColor.gradient) } }
            }
            .padding(.bottom, 2)

            ForEach(state.absences(on: day)) { AbsenceBanner(absence: $0, compact: true) }
            if !lessons.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(lessons) { LessonRow(lesson: $0, compact: true) }
                }
                .padding(.bottom, 4)
                Divider()
            }

            if events.isEmpty && tasks.isEmpty {
                Text("Niente in agenda").font(.callout).foregroundStyle(Palette.tertiary)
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
                .fill(isToday ? AnyShapeStyle(Color.accentColor.opacity(0.07)) : Palette.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                #if os(Android)
                .chalkBorder(isToday ? Color.accentColor : Color.gray, opacity: isToday ? 0.35 : 0.3, lineWidth: isToday ? 1 : 0.5)
                #else
                .strokeBorder(isToday ? AnyShapeStyle(Color.accentColor.opacity(0.35)) : Palette.separator(0.5),
                              lineWidth: isToday ? 1 : 0.5)
                #endif
        )
    }
}

#if os(iOS) || os(Android)
/// La riga in alto: "Lun 29" … "Ven 3", il giorno scelto evidenziato.
struct WeekStrip: View {
    let days: [Date]
    @Binding var selection: Date
    let available: Set<Date>

    var body: some View {
        HStack(spacing: 6) {
            ForEach(days, id: \.self) { day in
                let isSelected = day == selection
                let isToday = CVDate.calendar.isDateInToday(day)
                Button {
                    withAnimation(.smooth) { selection = day }
                } label: {
                    Text("\(Fmt.weekdayShort(day)) \(Fmt.dayNumber(day))")
                        .font(.subheadline.weight(isSelected || isToday ? .semibold : .regular).chalkMonospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(isSelected ? AnyShapeStyle(Color.white) : isToday ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.primary))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background {
                            if isSelected { Capsule().fill(Color.accentColor.gradient) }
                        }
                        .chalkTapArea()
                }
                .buttonStyle(.plain)
                .disabled(!available.contains(day))
            }
        }
        .padding(4)
        .chalkGlassCapsule()
    }
}

/// Il contenuto di un giorno, a tutta larghezza: prima le ore di lezione, poi i compiti.
struct DayPage: View {
    @Environment(AppState.self) var state
    let day: Date
    let absences: [Absence]
    let grades: [Grade]
    let lessons: [DayLesson]
    let events: [AgendaEvent]
    let tasks: [ClassroomTask]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if absences.isEmpty && grades.isEmpty && lessons.isEmpty && events.isEmpty && tasks.isEmpty {
                ChalkEmptyState("Niente in agenda", systemImage: "calendar")
                    .padding(.top, 60)
            }
            ForEach(absences) { AbsenceBanner(absence: $0, compact: false) }
            // I voti del giorno: sotto assenze, ritardi e uscite, sopra le lezioni.
            if !grades.isEmpty {
                SectionLabel(title: grades.count == 1 ? "Voto" : "Voti")
                DayGradesList(grades: grades)
                    .padding(.horizontal, 12)
                    .tileBackground()
            }
            if !lessons.isEmpty {
                SectionLabel(title: "Lezioni")
                VStack(spacing: 0) {
                    ForEach(lessons) { lesson in
                        LessonRow(lesson: lesson, compact: false)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                        if lesson.id != lessons.last?.id { Divider().padding(.leading, 66) }
                    }
                }
                .tileBackground()
            }
            if !lessons.isEmpty && !(events.isEmpty && tasks.isEmpty) {
                SectionLabel(title: "Compiti").padding(.top, 10)
            }
            ForEach(events) { event in
                EventTile(event: event, subject: state.subject(for: event), from: state.fromLabel(for: event, on: day))
                    .contextMenu {
                        Button("Copia testo", systemImage: "doc.on.doc") { Clipboard.copy(event.text) }
                    }
            }
            ForEach(tasks) { task in
                TaskTile(task: task)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

/// Titolo piccolo di una parte della pagina ("Lezioni", "Compiti").
struct SectionLabel: View {
    let title: String
    var body: some View {
        Text(title)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary)
            .textCase(.uppercase)
            .padding(.leading, 4)
    }
}
#endif

/// Assenza, ritardo o uscita del giorno, sopra le ore di lezione: per i ritardi l'ora di entrata,
/// per le uscite quella di uscita, più lo stato della giustificazione.
struct AbsenceBanner: View {
    @Environment(AppState.self) var state
    let absence: Absence
    let compact: Bool
    @State var justifying = false

    private var title: String {
        let hour = absence.evtHPos.map { "\($0)ª ora" }
        switch absence.kind {
        case .absence: return "Assente"
        case .delay: return hour.map { "Entrata alla \($0)" } ?? "Entrata in ritardo"
        case .shortDelay: return hour.map { "Ritardo breve, \($0)" } ?? "Ritardo breve"
        case .exit:
            // Con la giustificazione si sa l'ora esatta; senza, l'ora di lezione dal registro.
            if let time = state.exitTime(of: absence) { return "Uscita alle \(time)" }
            return hour.map { "Uscita alla \($0)" } ?? "Uscita anticipata"
        case .other: return absence.kind.title
        }
    }

    private var status: (String, Color)? {
        switch state.justificationState(absence) {
        case .justified: absence.kind == .shortDelay ? nil : ("Giustificata", Palette.positive)
        case .pending: ("In attesa", Palette.info)
        case .rejected: ("Rifiutata", Palette.negative)
        case .toJustify: ("Da giustificare", Palette.warning)
        }
    }

    var body: some View {
        let tint = absence.kind.tint
        HStack(spacing: 10) {
            Image(systemName: absence.kind.symbol)
                .font(compact ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: compact ? 18 : 24)
            Text(title)
                .font(compact ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            // Da giustificare (o rifiutata) e il libretto lo consente: si giustifica da qui, come in Assenze.
            if state.canJustify(absence) {
                Button("Giustifica") { justifying = true }
                    .buttonStyle(.borderedProminent)
                    .tint(Palette.warning)
                    .chalkControlSize(.small)
            } else if let status {
                Pill(text: status.0, tint: status.1)
            }
        }
        .padding(.horizontal, compact ? 8 : 12)
        .padding(.vertical, compact ? 6 : 10)
        .background { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(tint.opacity(0.14)) }
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).chalkBorder(tint, opacity: 0.35))
        .sheet(isPresented: $justifying) { JustifySheet(absence: absence) }
    }
}

/// Un'ora di lezione: ora e orario, materia, argomento, docenti. Grigia se è solo prevista dall'orario.
struct LessonRow: View {
    let lesson: DayLesson
    /// Colonna stretta del Mac: ora e materia sulla stessa riga.
    let compact: Bool
    @State var expanded = false

    private var tint: Color { lesson.isPlanned ? .secondary : Palette.subject(lesson.subject) }
    private var topic: String { lesson.topics.joined(separator: "\n") }
    private var isLong: Bool { topic.count > 90 || lesson.topics.count > 1 }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(lesson.hoursLabel)
                    .font(.subheadline.weight(.semibold).chalkMonospacedDigit())
                    .foregroundStyle(lesson.isPlanned ? .secondary : .primary)
                if let start = lesson.start, !compact {
                    Text(Fmt.minutes(start)).font(.caption2.chalkMonospacedDigit()).foregroundStyle(.secondary)
                }
            }
            .frame(width: compact ? 38 : 44, alignment: .leading)

            RoundedRectangle(cornerRadius: 1.5)
                .fill(lesson.isPlanned ? Palette.quaternary : AnyShapeStyle(tint.gradient))
                .frame(width: 3)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(lesson.subject)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(tint)
                        .lineLimit(1)
                    if let kind = lesson.kind { Pill(text: kind, tint: lesson.isPlanned ? .secondary : tint) }
                    Spacer(minLength: 0)
                    if compact, let start = lesson.start {
                        Text(Fmt.minutes(start)).font(.caption2.chalkMonospacedDigit()).foregroundStyle(.secondary)
                    }
                }
                if !topic.isEmpty {
                    Text(topic)
                        .font(.callout)
                        .foregroundStyle(lesson.isPlanned ? .secondary : .primary)
                        .lineLimit(expanded ? nil : 2)
                        .chalkWrapText()
                        .chalkSelectable()
                }
                if !lesson.teachers.isEmpty {
                    Text(lesson.teachers.joined(separator: ", "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .chalkWrapText()
        .chalkTapArea()
        .onTapGesture { if isLong { withAnimation(.smooth(duration: 0.25)) { expanded.toggle() } } }
        .contextMenu {
            if !topic.isEmpty { Button("Copia argomento", systemImage: "doc.on.doc") { Clipboard.copy(topic) } }
        }
    }
}

struct EventTile: View {
    let event: AgendaEvent
    let subject: String?
    /// "da sabato" quando l'evento è mostrato in un giorno diverso dal suo.
    var from: String? = nil
    @State var expanded = false

    /// Oltre questa lunghezza il testo parte chiuso e si espande con un clic.
    private var isLong: Bool { event.text.count > 160 || event.text.filter(\.isNewline).count > 3 }

    var body: some View {
        let tint = subject.map(Palette.subject) ?? event.category.tint
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: event.category.symbol).font(.caption2)
                Text(subject ?? event.category.title).lineLimit(1)
                Spacer(minLength: 4)
                if let from {
                    Text(from).font(.caption).foregroundStyle(.secondary).fixedSize()
                }
                if event.hasTime, let begin = event.begin {
                    Text(Fmt.time(begin)).chalkMonospacedDigit()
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
                .chalkWrapText()
                .chalkSelectable()

            HStack(spacing: 4) {
                if let teacher = event.teacherName {
                    Label(teacher, systemImage: "person.fill")
                        .chalkWrapText()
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
        .chalkTapArea()
        .onTapGesture { if isLong { withAnimation(.smooth(duration: 0.25)) { expanded.toggle() } } }
    }
}

struct TaskTile: View {
    @Environment(AppState.self) var state
    @Environment(\.openURL) var openURL
    let task: ClassroomTask

    var body: some View {
        let tint = Palette.subject(task.subject)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image.symbol("classroom").font(.caption2)
                Text(task.subject).lineLimit(1)
                Spacer(minLength: 4)
                if task.hasDueTime, let due = task.due { Text(Fmt.time(due)).chalkMonospacedDigit() }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(tint)
            Text(task.title)
                .font(.body)
                .strikethrough(state.isDone(task))
                .chalkWrapText()
            Pill(text: task.statusTitle, tint: task.statusTint)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(tint.opacity(0.08) as Color) }
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).chalkDashedBorder(tint, opacity: 0.3))
        .onTapGesture { if let link = task.link { openURL(link) } }
        .chalkHelp("Consegna su Google Classroom")
    }
}

#if DEBUG && !os(Android)
#Preview {
    NavigationStack { AgendaView() }.previewEnvironment(section: .agenda)
}
#endif
