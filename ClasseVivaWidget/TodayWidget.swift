import ClasseVivaKit
import SwiftUI
import WidgetKit

/// Oggi/Domani: le prossime ore e le verifiche del giorno, come la prima pagina dell'app.
struct TodayWidget: Widget {
    let kind = "ClasseVivaOggi"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TodayProvider()) { entry in
            TodayWidgetView(entry: entry)
        }
        .configurationDisplayName("Oggi")
        .description("Le prossime ore e le verifiche.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

struct TodayEntry: TimelineEntry {
    let date: Date
    /// nil: l'app non ha ancora salvato niente (primo avvio, nessun accesso, nessun contenitore condiviso).
    let feed: WidgetFeed?
}

/// I dati li prepara l'app (`WidgetFeedStore`): qui si calcolano solo i momenti in cui il widget cambia,
/// cioè inizio e fine di ogni ora, fine dell'ultima ora e mezzanotte.
struct TodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayEntry {
        TodayEntry(date: .now, feed: SampleFeed.make(now: .now))
    }

    func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
        let now = Date.now
        let feed = WidgetFeedStore.load() ?? (context.isPreview ? SampleFeed.make(now: now) : nil)
        completion(TodayEntry(date: now, feed: feed))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        let now = Date.now
        guard let feed = WidgetFeedStore.load() else {
            // Quando l'app salva i dati chiede lei di ricaricare il widget.
            completion(Timeline(entries: [TodayEntry(date: now, feed: nil)], policy: .after(now.addingTimeInterval(6 * 3600))))
            return
        }
        let dates = [now] + feed.timelineDates(after: now)
        completion(Timeline(entries: dates.map { TodayEntry(date: $0, feed: feed) }, policy: .atEnd))
    }
}

/// Dati inventati per l'anteprima nella galleria dei widget.
enum SampleFeed {
    static func make(now: Date) -> WidgetFeed {
        let calendar = CVDate.calendar
        let today = calendar.startOfDay(for: now)
        let lessons = [
            WidgetLesson(hour: 1, span: 1, subject: "Italiano", start: 490, end: 550, hasTest: false),
            WidgetLesson(hour: 2, span: 1, subject: "Matematica", start: 550, end: 610, hasTest: true),
            WidgetLesson(hour: 3, span: 2, subject: "Informatica", start: 610, end: 730, hasTest: false),
            WidgetLesson(hour: 5, span: 1, subject: "Inglese", start: 730, end: 790, hasTest: false)
        ]
        let tests = [WidgetTest(subject: "Matematica", text: "Verifica sulle derivate")]
        let days = (0..<7).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: today).map { WidgetDay(date: $0, lessons: lessons, tests: tests) }
        }
        return WidgetFeed(generatedAt: now, updatedAt: now, weekdays: Array(1...7), days: days)
    }
}
