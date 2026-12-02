#if canImport(Charts)
import Charts
#endif
import ClasseVivaKit
import SwiftUI

struct SubjectSummary: Identifiable, Hashable {
    let name: String
    let grades: [Grade] // dal più recente
    var id: String { name }
    var average: Double? { grades.average }
    var color: Color { Palette.subject(name) }
}

/// Voti: riepilogo in alto, materie a sinistra, dettaglio della materia a destra.
struct GradesView: View {
    @Environment(AppState.self) var state
    @State var periodPos: Int? = nil
    @State var selection: String?
    @Environment(\.isCompact) var isCompact
    #if os(iOS) || os(Android)
    /// La materia aperta dall'esterno (iPhone: pagina a tutto schermo).
    @State var openedSubject: SubjectSummary?
    #endif

    private var filtered: [Grade] {
        state.grades.filter { periodPos == nil || $0.periodPos == periodPos }
    }

    /// Tutte le materie della classe (dall'orario), anche senza voti, più quelle che compaiono nei voti.
    private var subjects: [SubjectSummary] {
        let byName = Dictionary(grouping: filtered) { SubjectNames.base($0.subject) }
        var names = Set(byName.keys)
        for slot in state.snapshot.timetable?.slots ?? [] { names.insert(SubjectNames.base(slot.subject)) }
        names.subtract(["Supplenza", "Sostegno"])
        names = names.filter { !SubjectNames.isReligion($0) }
        return names.map { SubjectSummary(name: $0, grades: byName[$0] ?? []) }
            .sorted { a, b in
                if a.grades.isEmpty != b.grades.isEmpty { return !a.grades.isEmpty }
                return a.name.localizedCompare(b.name) == .orderedAscending
            }
    }

    var body: some View {
        Group {
            if isCompact { compactBody } else { regularBody }
        }
        #if os(iOS) || os(Android)
        // Un voto in Agenda o in Oggi chiede di aprire la sua materia: sull'iPhone la pagina della materia, sull'iPad la si seleziona.
        .onChange(of: state.pendingGradesSubject, initial: true) { _, name in
            guard let name else { return }
            state.pendingGradesSubject = nil
            guard let summary = subjects.first(where: { $0.name == name }) else { return }
            if isCompact { openedSubject = summary } else { selection = summary.name }
        }
        .navigationDestination(item: $openedSubject) { subject in
            SubjectDetail(subject: subject).navigationTitle(subject.name)
        }
        #endif
    }

    private var header: some View {
        PageHeader(title: "Voti") {
            if !state.snapshot.periods.isEmpty {
                Picker("Periodo", selection: $periodPos) {
                    Text(isCompact ? "Anno" : "Tutto l'anno").tag(Int?.none)
                    ForEach(state.snapshot.periods.filter { $0.isFinal != true }) { period in
                        Text(isCompact ? period.shortTitle : period.title).tag(Int?.some(period.periodPos))
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize(horizontal: !isCompact, vertical: false)
            }
        }
    }

    /// iPhone: elenco delle materie; il dettaglio si apre a tutto schermo.
    private var compactBody: some View {
        let subjects = subjects
        return ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                SummaryStrip(grades: filtered, subjects: subjects)
                GeneralGradesChart(grades: filtered, subjects: subjects)
                if subjects.isEmpty {
                    ChalkEmptyState("Nessun voto", systemImage: "star",
                                           description: Text("I voti compariranno qui appena i docenti li registrano."))
                } else {
                    Card(padding: 6) {
                        VStack(spacing: 0) {
                            ForEach(subjects) { subject in
                                NavigationLink {
                                    SubjectDetail(subject: subject)
                                        .navigationTitle(subject.name)
                                } label: {
                                    SubjectRow(subject: subject, isSelected: false)
                                }
                                .buttonStyle(.plain)
                                if subject.id != subjects.last?.id { Divider().padding(.leading, 26) }
                            }
                        }
                    }
                }
            }
            .pagePadding()
        }
        .navigationTitle("Voti")
    }

    /// Mac e iPad: materie a sinistra, dettaglio a destra.
    private var regularBody: some View {
        let subjects = subjects
        let selected = subjects.first { $0.name == selection } ?? subjects.first { !$0.grades.isEmpty } ?? subjects.first
        return ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 18) {
                header

                SummaryStrip(grades: filtered, subjects: subjects)
                GeneralGradesChart(grades: filtered, subjects: subjects)

                if subjects.isEmpty {
                    ChalkEmptyState("Nessun voto", systemImage: "star",
                                           description: Text("I voti compariranno qui appena i docenti li registrano."))
                } else {
                    HStack(alignment: .top, spacing: 18) {
                        SubjectList(subjects: subjects, selection: selected?.name) { name in
                            withAnimation(.smooth(duration: 0.25)) { selection = name }
                        }
                        .frame(width: 300)
                        .frame(minHeight: 520, maxHeight: 520)

                        if let selected {
                            SubjectDetail(subject: selected)
                                .id(selected.name)
                                .frame(minHeight: 520)
                                .transition(.opacity)
                        }
                    }
                    .frame(minHeight: 520, alignment: .top)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .pagePadding()
        .scrollIndicators(.visible)
        .navigationTitle("Voti")
    }
}

// MARK: - Riepilogo

struct SummaryStrip: View {
    let grades: [Grade]
    let subjects: [SubjectSummary]

    var body: some View {
        let overall = grades.generalAverage
        let graded = subjects.filter { $0.average != nil }
        #if os(iOS) || os(Android)
        // Solo le materie con almeno 3 voti: un solo 10 non basta per essere la migliore.
        let best = BestSubject.index(in: graded.map(\.grades)).map { graded[$0] }
        #else
        let best = graded.max { ($0.average ?? 0) < ($1.average ?? 0) }
        #endif
        let below = graded.filter { ($0.average ?? 10) < 6 }
        let last = grades.first
        Group {
            TileRow(spacing: 12) {
                tile(Fmt.average(overall), "Media generale", tint: Palette.grade(overall))
                tile(best.map { Fmt.average($0.average) } ?? "–", best.map { "Migliore · \($0.name)" } ?? "Migliore materia",
                     tint: Palette.grade(best?.average))
                tile("\(below.count)", below.isEmpty ? "Nessuna insufficienza" : "Sotto il 6",
                     tint: below.isEmpty ? Palette.grade(7) : Palette.grade(5))
                tile(last?.displayValue ?? "–", last.map { "Ultimo · \($0.subject)" } ?? "Ultimo voto",
                     tint: Palette.grade(last?.decimalValue))
            }
        }
    }

    private func tile(_ value: String, _ label: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 26, weight: .bold, design: .rounded).chalkMonospacedDigit())
                .foregroundStyle(tint)
            Text(label).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .tileBackground()
    }
}

// MARK: - Andamento generale

private struct GradePlotPoint: Identifiable {
    let grade: Grade
    let subject: String

    var id: Int { grade.id }
}

private struct OverallTrendPoint: Identifiable {
    let date: Date
    let average: Double
    let index: Int

    var id: Int { index }
}

struct GeneralGradesChart: View {
    let grades: [Grade]
    let subjects: [SubjectSummary]
    @Environment(\.isCompact) var isCompact
    @Environment(\.colorScheme) var colorScheme

    private var points: [GradePlotPoint] {
        grades
            .filter { $0.decimalValue != nil && $0.canceled != true && $0.date != nil }
            .map { GradePlotPoint(grade: $0, subject: SubjectNames.base($0.subject)) }
            .sorted { ($0.grade.date ?? .distantPast) < ($1.grade.date ?? .distantPast) }
    }

    /// Come la "Media generale" in alto: a ogni voto, la media delle medie delle materie fino a quel giorno.
    private var trend: [OverallTrendPoint] {
        let counted = points.filter(\.grade.countsTowardAverage)
        return counted.indices.compactMap { index in
            guard let date = counted[index].grade.date,
                  let average = counted[...index].map(\.grade).generalAverage else { return nil }
            return OverallTrendPoint(date: date, average: average, index: index)
        }
    }

    #if os(Android)
    /// Una linea per materia e la media generale, più spessa e sopra le altre.
    private func androidSeries(trendColor: Color) -> [ChartSeries] {
        var result: [ChartSeries] = []
        var order: [String] = []
        for point in points where !order.contains(point.subject) { order.append(point.subject) }
        for name in order {
            let own = points.filter { $0.subject == name }
            let plotted = own.compactMap { point -> ChartPoint? in
                guard let date = point.grade.date, let value = point.grade.decimalValue else { return nil }
                return ChartPoint(id: point.id, x: date.timeIntervalSince1970, y: value)
            }
            result.append(ChartSeries(id: name, color: Palette.subject(name), points: plotted))
        }
        let average = trend.map { ChartPoint(id: $0.index, x: $0.date.timeIntervalSince1970, y: $0.average) }
        result.append(ChartSeries(id: "Media generale", color: trendColor, lineWidth: 3, points: average, showsPoints: false))
        return result
    }
    #endif

    var body: some View {
        if points.isEmpty {
            EmptyView()
        } else {
            let trendColor = colorScheme == .dark ? Color.white : Color.black
            Card(tint: Palette.grade(trend.last?.average), padding: 14) {
                VStack(alignment: .leading, spacing: 12) {
                    #if os(Android)
                    PortableLineChart(series: androidSeries(trendColor: trendColor))
                        .frame(height: isCompact ? 230 : 270)
                    #else
                    Chart {
                        RuleMark(y: .value("Sufficienza", 6))
                            .foregroundStyle(.secondary.opacity(0.45))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))

                        ForEach(points) { point in
                            if let date = point.grade.date, let value = point.grade.decimalValue {
                                LineMark(
                                    x: .value("Data", date),
                                    y: .value("Voto", value),
                                    series: .value("Materia", point.subject)
                                )
                                .interpolationMethod(.monotone)
                                .foregroundStyle(Palette.subject(point.subject).opacity(0.72))
                                .lineStyle(StrokeStyle(lineWidth: 1.5))

                                PointMark(
                                    x: .value("Data", date),
                                    y: .value("Voto", value)
                                )
                                .foregroundStyle(Palette.subject(point.subject))
                                .symbolSize(38)
                            }
                        }

                        // Disegnata per ultima: resta visivamente sopra alle serie delle materie.
                        ForEach(trend) { point in
                            LineMark(
                                x: .value("Data", point.date),
                                y: .value("Media generale", point.average),
                                series: .value("Serie", "Media generale")
                            )
                            .interpolationMethod(.monotone)
                            .foregroundStyle(trendColor)
                            .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))

                            #if os(macOS)
                            PointMark(
                                x: .value("Data", point.date),
                                y: .value("Media generale", point.average)
                            )
                            .foregroundStyle(trendColor)
                            .symbolSize(48)
                            #endif
                        }
                    }
                    .chartYScale(domain: 0...10)
                    .chartYAxis { AxisMarks(values: [0, 2, 4, 6, 8, 10]) }
                    .chartLegend(.hidden)
                    .frame(height: isCompact ? 230 : 270)
                    #endif

                    ScrollView(.horizontal) {
                        HStack(spacing: 12) {
                            legendDot("Media generale", color: trendColor)
                            ForEach(subjects.filter { subject in
                                points.contains(where: { $0.subject == subject.name })
                            }) { subject in
                                legendDot(subject.name, color: subject.color)
                            }
                        }
                    }
                    .scrollIndicators(.never)
                }
            }
        }
    }

    private func legendDot(_ title: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }
}

// MARK: - Materie

struct SubjectList: View {
    let subjects: [SubjectSummary]
    let selection: String?
    let select: (String) -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 4) {
                ForEach(subjects) { subject in
                    SubjectRow(subject: subject, isSelected: subject.name == selection)
                        .onTapGesture { select(subject.name) }
                }
            }
            .padding(6)
        }
        .scrollIndicators(.never)
        .background(.background.secondary, in: .rect(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).chalkSeparatorBorder())
    }
}

struct SubjectRow: View {
    let subject: SubjectSummary
    let isSelected: Bool
    @State var hovering = false

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 2).fill(subject.color.gradient).frame(width: 4, height: 34)
            VStack(alignment: .leading, spacing: 4) {
                Text(subject.name).font(.body.weight(.medium)).lineLimit(1)
                if subject.grades.isEmpty {
                    Text("Nessun voto").font(.caption).foregroundStyle(Palette.tertiary)
                } else {
                    HStack(spacing: 4) {
                        ForEach(subject.grades.prefix(4)) { GradeBadge(grade: $0, size: 22) }
                    }
                }
            }
            Spacer(minLength: 4)
            GradeRing(average: subject.average, size: 44)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isSelected ? AnyShapeStyle(subject.color.opacity(0.16)) : AnyShapeStyle(hovering ? Color.primary.opacity(0.05) : .clear))
        }
        .chalkTapArea()
        .chalkOnHover { hovering = $0 }
    }
}

// MARK: - Dettaglio

struct SubjectDetail: View {
    let subject: SubjectSummary
    @Environment(\.isCompact) var isCompact

    var body: some View {
        let chronological = Array(subject.grades.filter { $0.countsTowardAverage && $0.date != nil }.reversed())
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        // Su iPhone il nome è già il titolo della pagina.
                        if !isCompact {
                            Text(subject.name).font(.system(size: 24, weight: .bold, design: .rounded))
                        }
                        Text(subject.grades.isEmpty ? "Ancora nessun voto"
                             : "\(subject.grades.count) \(subject.grades.count == 1 ? "voto" : "voti")")
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(Fmt.average(subject.average))
                            .font(.system(size: 40, weight: .bold, design: .rounded).chalkMonospacedDigit())
                            .foregroundStyle(Palette.grade(subject.average).gradient)
                        Text("media").font(.caption).foregroundStyle(.secondary)
                    }
                }

                if chronological.count >= 2 {
                    Card(tint: subject.color) {
                        #if os(Android)
                        PortableLineChart(series: [ChartSeries(
                            id: subject.name, color: subject.color, lineWidth: 2.5,
                            points: chronological.enumerated().compactMap { index, grade in
                                guard let date = grade.date else { return nil }
                                return ChartPoint(id: index, x: date.timeIntervalSince1970, y: grade.decimalValue ?? 0,
                                                  color: Palette.grade(grade.decimalValue))
                            },
                            fillsArea: true)])
                            .frame(height: 200)
                        #else
                        Chart {
                            RuleMark(y: .value("Sufficienza", 6))
                                .foregroundStyle(.secondary.opacity(0.5))
                                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                                .annotation(position: .top, alignment: .leading) {
                                    Text("6").font(.caption2).foregroundStyle(.secondary)
                                }
                            ForEach(chronological) { grade in
                                AreaMark(x: .value("Data", grade.date!), yStart: .value("Base", 0), yEnd: .value("Voto", grade.decimalValue ?? 0))
                                    .interpolationMethod(.monotone)
                                    .foregroundStyle(subject.color.opacity(0.12).gradient)
                                LineMark(x: .value("Data", grade.date!), y: .value("Voto", grade.decimalValue ?? 0))
                                    .interpolationMethod(.monotone)
                                    .foregroundStyle(subject.color)
                                    .lineStyle(StrokeStyle(lineWidth: 2.5))
                                PointMark(x: .value("Data", grade.date!), y: .value("Voto", grade.decimalValue ?? 0))
                                    .foregroundStyle(Palette.grade(grade.decimalValue))
                                    .symbolSize(80)
                            }
                        }
                        .chartYScale(domain: 0...10)
                        .chartYAxis { AxisMarks(values: [0, 2, 4, 6, 8, 10]) }
                        .frame(height: 200)
                        #endif
                    }
                }

                if subject.grades.isEmpty {
                    ChalkEmptyState("Nessun voto in \(subject.name)", systemImage: "star",
                                           description: Text("Comparirà qui appena il docente lo registra."))
                } else {
                    Card(padding: 6) {
                        VStack(spacing: 0) {
                            ForEach(subject.grades) { grade in
                                GradeLine(grade: grade)
                                if grade.id != subject.grades.last?.id { Divider().padding(.leading, 70) }
                            }
                        }
                    }
                }

                #if os(iOS) || os(Android)
                if let target = subject.grades.targetGrade {
                    Text(target.text)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
                #endif
            }
            .padding(isCompact ? 16 : 0)
        }
        .scrollIndicators(.never)
        .frame(maxWidth: .infinity)
    }
}

struct GradeLine: View {
    let grade: Grade

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            GradeBadge(grade: grade, size: 44)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(grade.componentDesc?.capitalizedFirst ?? "Valutazione").font(.headline)
                    if !grade.countsTowardAverage { Pill(text: "Non fa media", tint: Palette.info) }
                }
                if let date = grade.date {
                    Text(Fmt.long(date)).font(.caption).foregroundStyle(.secondary)
                }
                if let notes = grade.notesForFamily, !notes.isEmpty {
                    Text(notes)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .chalkWrapText()
                        .chalkSelectable()
                }
            }
            Spacer()
        }
        .padding(12)
    }
}

#if DEBUG && !os(Android)
#Preview {
    NavigationStack { GradesView() }.previewEnvironment(section: .grades)
}
#endif
