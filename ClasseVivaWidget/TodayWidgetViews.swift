import ClasseVivaKit
import SwiftUI
import WidgetKit

struct TodayWidgetView: View {
    let entry: TodayEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        content
            .containerBackground(.background, for: .widget)
    }

    @ViewBuilder
    private var content: some View {
        if let feed = entry.feed, let focus = feed.focus(at: entry.date) {
            let stale = feed.isStale(at: entry.date)
            switch family {
            case .accessoryRectangular:
                RectangularView(focus: focus, isStale: stale)
            case .systemMedium:
                MediumView(focus: focus, isStale: stale)
            default:
                SmallView(focus: focus, isStale: stale)
            }
        } else {
            OpenAppView(compact: family == .accessoryRectangular)
        }
    }
}

// MARK: - Taglie

private struct SmallView: View {
    let focus: WidgetFocus
    let isStale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Header(title: focus.title, isStale: isStale)
            if focus.lessons.isEmpty {
                if focus.day.tests.isEmpty {
                    NoLessons()
                } else {
                    ForEach(Array(focus.day.tests.prefix(3).enumerated()), id: \.offset) { _, test in
                        TestRow(test: test, lineLimit: 1)
                    }
                }
            } else {
                ForEach(Array(focus.lessons.prefix(4).enumerated()), id: \.offset) { _, lesson in
                    LessonRow(lesson: lesson, isCurrent: lesson.hour == focus.currentHour, compact: true)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct MediumView: View {
    let focus: WidgetFocus
    let isStale: Bool

    var body: some View {
        let lessons = Array(focus.lessons.prefix(focus.day.tests.isEmpty ? 8 : 4))
        VStack(alignment: .leading, spacing: 5) {
            Header(title: focus.title, isStale: isStale)
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    if lessons.isEmpty { NoLessons() }
                    ForEach(Array(lessons.prefix(4).enumerated()), id: \.offset) { _, lesson in
                        LessonRow(lesson: lesson, isCurrent: lesson.hour == focus.currentHour, compact: false)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 6) {
                    if focus.day.tests.isEmpty {
                        ForEach(Array(lessons.dropFirst(4).enumerated()), id: \.offset) { _, lesson in
                            LessonRow(lesson: lesson, isCurrent: lesson.hour == focus.currentHour, compact: false)
                        }
                    } else {
                        ForEach(Array(focus.day.tests.prefix(3).enumerated()), id: \.offset) { _, test in
                            TestRow(test: test, lineLimit: focus.day.tests.count == 1 ? 3 : 1)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// Schermata di blocco: titolo e le prossime due ore, senza colori (li decide il sistema).
private struct RectangularView: View {
    let focus: WidgetFocus
    let isStale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                Text(focus.title).font(.headline).widgetAccentable()
                if !focus.day.tests.isEmpty {
                    Image(systemName: "pencil")
                    if focus.day.tests.count > 1 { Text("\(focus.day.tests.count)") }
                }
                if isStale { Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(.secondary) }
            }
            .font(.caption.weight(.semibold))
            if focus.lessons.isEmpty {
                if let test = focus.day.tests.first {
                    Text([test.subject, test.text].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption)
                        .lineLimit(2)
                } else {
                    Text("Nessuna lezione").font(.caption).foregroundStyle(.secondary)
                }
            } else {
                ForEach(Array(focus.lessons.prefix(2).enumerated()), id: \.offset) { _, lesson in
                    HStack(spacing: 4) {
                        Text("\(lesson.hour)ª").fontWeight(.semibold)
                        if let start = lesson.start { Text(ClockText.make(start)).monospacedDigit().foregroundStyle(.secondary) }
                        Text(lesson.subject).lineLimit(1)
                        if lesson.hasTest { Image(systemName: "pencil") }
                    }
                    .font(.caption)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Senza dati: icona dell'app e un invito ad aprirla.
private struct OpenAppView: View {
    let compact: Bool

    var body: some View {
        if compact {
            HStack(spacing: 6) {
                Image("AppLogo")
                    .resizable()
                    .widgetAccentedRenderingMode(.fullColor)
                    .frame(width: 24, height: 24)
                    .clipShape(.rect(cornerRadius: 6, style: .continuous))
                Text("Apri ClasseViva").font(.caption.weight(.semibold))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(spacing: 8) {
                Image("AppLogo")
                    .resizable()
                    .widgetAccentedRenderingMode(.fullColor)
                    .frame(width: 44, height: 44)
                    .clipShape(.rect(cornerRadius: 10, style: .continuous))
                Text("Apri ClasseViva").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

// MARK: - Righe

private struct Header: View {
    let title: String
    let isStale: Bool

    var body: some View {
        HStack(spacing: 4) {
            Text(title).font(.headline).lineLimit(1)
            Spacer(minLength: 0)
            if isStale {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityLabel("Dati non aggiornati")
            }
        }
    }
}

private struct LessonRow: View {
    let lesson: WidgetLesson
    let isCurrent: Bool
    /// Nel widget piccolo solo la prima ora del blocco ("3ª" invece di "3ª–4ª").
    let compact: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let tint = SubjectPalette.color(for: lesson.subject).color(scheme)
        HStack(spacing: 5) {
            Capsule()
                .fill(tint)
                .frame(width: 3, height: 13)
            Text(compact ? "\(lesson.hour)ª" : lesson.hoursLabel)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            if let start = lesson.start {
                Text(ClockText.make(start))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Text(lesson.subject)
                .font((compact ? Font.caption : Font.footnote).weight(isCurrent ? .bold : .medium))
                .foregroundStyle(tint)
                .lineLimit(1)
            if lesson.hasTest {
                Image(systemName: "pencil")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(SubjectPalette.test.color(scheme))
                    .accessibilityLabel("Verifica")
            }
            Spacer(minLength: 0)
        }
    }
}

private struct TestRow: View {
    let test: WidgetTest
    let lineLimit: Int
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Image(systemName: "pencil")
                .font(.caption2.weight(.bold))
                .foregroundStyle(SubjectPalette.test.color(scheme))
                .accessibilityLabel("Verifica")
            VStack(alignment: .leading, spacing: 1) {
                if let subject = test.subject {
                    Text(subject)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(SubjectPalette.color(for: subject).color(scheme))
                        .lineLimit(1)
                }
                Text(test.text)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(lineLimit)
            }
        }
    }
}

private struct NoLessons: View {
    var body: some View {
        Text("Nessuna lezione").font(.caption).foregroundStyle(.secondary)
    }
}

// MARK: - Supporto

enum ClockText {
    /// 490 → "8:10"
    static func make(_ minutes: Int) -> String {
        "\(minutes / 60):" + (minutes % 60 < 10 ? "0" : "") + "\(minutes % 60)"
    }
}

extension PaletteColor {
    /// La variante scura è quella principale: la chiara solo con il tema chiaro.
    func color(_ scheme: ColorScheme) -> Color {
        let rgb = scheme == .light ? light : dark
        return Color(red: rgb.0, green: rgb.1, blue: rgb.2)
    }
}
