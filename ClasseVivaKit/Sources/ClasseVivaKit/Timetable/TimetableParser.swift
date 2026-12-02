import Foundation
#if canImport(PDFKit)
import PDFKit
#endif

/// Una lezione dell'orario settimanale.
public struct TimetableSlot: Codable, Sendable, Hashable, Identifiable {
    /// 2 = lunedì … 7 = sabato (come `Calendar.component(.weekday)`).
    public let weekday: Int
    /// 1ª, 2ª… ora.
    public let hour: Int
    /// Quante ore consecutive dura (celle unite nel PDF).
    public let span: Int
    /// Sigla come nel PDF: "INF", "L.SIS.RETI", "Sc.Mot."…
    public let code: String
    public let teachers: [String]
    public let room: String?
    /// Minuti dalla mezzanotte.
    public let start: Int
    public let end: Int

    public var id: String { "\(weekday)-\(hour)" }
    public var subject: String { SubjectNames.name(forCode: code) }
    public var isLab: Bool { code.hasPrefix("L.") || code.hasPrefix("L ") }
}

public struct Timetable: Codable, Sendable, Equatable {
    public let className: String
    public let title: String
    public let slots: [TimetableSlot]

    public func slots(on weekday: Int) -> [TimetableSlot] {
        slots.filter { $0.weekday == weekday }.sorted { $0.hour < $1.hour }
    }

    /// Ore di lezione a settimana: coppie (giorno, ora) distinte (vedi `occupiedHours`).
    public var weeklyHours: Int { occupiedHours().count }

    public var weekdays: [Int] { Array(Set(slots.map(\.weekday))).sorted() }

    /// Lezione in corso a una certa ora di un certo giorno.
    public func slot(weekday: Int, minutes: Int) -> TimetableSlot? {
        slots(on: weekday).first { minutes >= $0.start && minutes < $0.end }
    }
}

/// Legge i PDF d'orario esportati da Index Education (EDT): una griglia con le classi sulle righe
/// e giorni × ore sulle colonne; le lezioni di più ore sono celle unite.
public enum TimetableParser {
    public enum ParseError: Error { case unreadable }

    /// "4C INFORMATICA" → "4C" (vedi `ClassCode.parse`).
    public static func classCode(from classDesc: String) -> String {
        ClassCode.parse(classDesc) ?? classDesc.trimmingCharacters(in: .whitespaces).uppercased()
    }

    #if canImport(PDFKit)
    /// Legge tutte le pagine del PDF: etichette delle classi e griglie. La classe si sceglie dopo.
    public static func read(url: URL) throws -> TimetableDocument {
        guard let document = PDFDocument(url: url) else { throw ParseError.unreadable }
        var pages: [[TextRun]] = []
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index) else { continue }
            pages.append(TextRun.extract(from: page))
        }
        return TimetableDocument(pages: pages)
    }
    #else
    /// Dove non c'è PDFKit (Android) si usa il lettore in Swift puro.
    public static func read(url: URL) throws -> TimetableDocument { try readPortable(url: url) }
    #endif

    /// Lettore in Swift puro (`PortablePDF`): lo stesso su ogni piattaforma; su Apple resta come confronto per PDFKit.
    public static func readPortable(url: URL) throws -> TimetableDocument {
        guard let data = try? Data(contentsOf: url), let pages = try? PortablePDF.pages(of: data) else { throw ParseError.unreadable }
        return TimetableDocument(pages: pages)
    }
}

/// Esito della ricerca della classe in un PDF d'orario.
public enum TimetableLookup: Sendable, Equatable {
    case found(Timetable)
    /// `code` è la classe cercata ("4C").
    case notFound(code: String)
    /// Più etichette possibili per la stessa classe ("5AI", "5AT" per "5A"): nessuna scelta silenziosa.
    case ambiguous([String])
}

/// Un PDF d'orario già letto: le pagine con una griglia riconosciuta e le etichette delle classi.
public struct TimetableDocument: Sendable {
    struct Page: Sendable {
        let grid: Grid
        let runs: [TextRun]
        /// Etichette delle classi dall'alto in basso.
        let labels: [TextRun]
        let title: String
    }

    let pages: [Page]

    /// Testo di ogni pagina (pezzi con posizione); le pagine senza griglia vengono ignorate.
    init(pages: [[TextRun]]) {
        self.pages = pages.compactMap { runs in
            guard let grid = Grid(runs: runs) else { return nil }
            let title = runs.first { $0.text.localizedCaseInsensitiveContains("orario dal") }?.text ?? ""
            return Page(grid: grid, runs: runs, labels: grid.classLabels(runs: runs), title: title)
        }
    }

    /// C'è almeno una griglia d'orario.
    public var hasGrid: Bool { !pages.isEmpty }

    /// Tutte le etichette delle classi, nell'ordine del PDF e senza doppioni.
    public var labels: [String] {
        var seen = Set<String>()
        return pages.flatMap(\.labels).map(\.text).filter { seen.insert(ClassCode.normalize($0)).inserted }
    }

    /// Orario della riga con questa etichetta (confronto su lettere e cifre, maiuscole).
    public func timetable(forLabel label: String) -> Timetable? {
        let wanted = ClassCode.normalize(label)
        guard !wanted.isEmpty else { return nil }
        for page in pages {
            guard let index = page.labels.firstIndex(where: { ClassCode.normalize($0.text) == wanted }) else { continue }
            let slots = page.grid.slots(row: index, labels: page.labels, runs: page.runs)
            return Timetable(className: wanted, title: page.title, slots: slots)
        }
        return nil
    }

    /// La classe dello studente: prima l'etichetta scelta a mano (se c'è in questo PDF), poi l'abbinamento automatico.
    public func lookup(classDesc: String, choice: String?) -> TimetableLookup {
        if let choice, let timetable = timetable(forLabel: choice) { return .found(timetable) }
        let code = TimetableParser.classCode(from: classDesc)
        switch ClassCode.match(classDesc: classDesc, labels: labels) {
        case .found(let label):
            guard let timetable = timetable(forLabel: label) else { return .notFound(code: code) }
            return .found(timetable)
        case .notFound:
            return .notFound(code: code)
        case .ambiguous(let candidates):
            return .ambiguous(candidates)
        }
    }
}

// MARK: - Testo con posizione

/// Un pezzo di testo su una sola riga con il suo rettangolo (coordinate PDF, y verso l'alto).
struct TextRun: Sendable {
    var text: String
    var rect: CGRect

    var midX: CGFloat { rect.midX }
    var midY: CGFloat { rect.midY }

    #if canImport(PDFKit)
    /// Le righe di testo di PDFKit hanno posizioni affidabili (i singoli caratteri, in questi PDF, no).
    /// Frammenti attaccati sulla stessa riga ("B", "_", "20") vengono riuniti.
    static func extract(from page: PDFPage) -> [TextRun] {
        guard let all = page.selection(for: page.bounds(for: .mediaBox)) else { return [] }
        let pieces = all.selectionsByLine().compactMap { line -> TextRun? in
            let text = (line.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let rect = line.bounds(for: page)
            guard !text.isEmpty, !rect.isEmpty else { return nil }
            return TextRun(text: text, rect: rect)
        }
        return normalize(pieces)
    }
    #endif

    /// Dall'alto in basso e da sinistra a destra.
    static func order(_ runs: [TextRun]) -> [TextRun] {
        runs.sorted { abs($0.midY - $1.midY) > 1 ? $0.midY > $1.midY : $0.rect.minX < $1.rect.minX }
    }

    /// Toglie i testi disegnati due volte (es. il titolo), ordina dall'alto in basso e da sinistra a destra, e riunisce i
    /// frammenti attaccati sulla stessa riga ("B", "_", "20" → "B_20").
    /// `joinWords`: unisce anche pezzi separati da uno spazio (fino a `joinFactor` volte il corpo; 0,4 e 0,5 punti per mettere uno
    /// spazio sono valori tarati su un orario vero, vedi `docs/tecnica/android-fase0.md`), come fa PDFKit; serve al lettore portabile,
    /// che dà un pezzo per ogni operazione di testo.
    static func normalize(_ input: [TextRun], joinWords: Bool = false, joinFactor: CGFloat = 0.4) -> [TextRun] {
        var seen = Set<String>()
        let pieces = order(input.filter { seen.insert("\($0.text)@\(Int($0.rect.minX)),\(Int($0.rect.minY))").inserted })

        var runs: [TextRun] = []
        for piece in pieces {
            if var last = runs.last, abs(last.midY - piece.midY) <= 1,
               piece.rect.minX - last.rect.maxX < (joinWords ? max(1.5, joinFactor * last.rect.height) : 1.5), piece.rect.minX >= last.rect.minX {
                let spaced = joinWords && piece.rect.minX - last.rect.maxX > 0.5 && !last.text.hasSuffix(" ") && !piece.text.hasPrefix(" ")
                last.text += spaced ? " " + piece.text : piece.text
                last.rect = last.rect.union(piece.rect)
                runs[runs.count - 1] = last
            } else {
                runs.append(piece)
            }
        }
        if joinWords { runs = runs.map { TextRun(text: $0.text.trimmingCharacters(in: .whitespacesAndNewlines), rect: $0.rect) } }
        return runs
    }
}

// MARK: - Griglia

struct Grid: Sendable {
    struct Column: Sendable {
        let weekday: Int
        let hour: Int
        let minX: CGFloat
        let maxX: CGFloat
        let start: Int
        let end: Int
        var midX: CGFloat { (minX + maxX) / 2 }
    }

    let columns: [Column]
    let headerY: CGFloat

    private static let dayNames = ["lunedì": 2, "martedì": 3, "mercoledì": 4, "giovedì": 5, "venerdì": 6, "sabato": 7]

    /// "8h10" → 490
    static func minutes(_ text: String) -> Int? {
        let parts = text.lowercased().split(separator: "h")
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]), (0..<24).contains(h) else { return nil }
        return h * 60 + m
    }

    init?(runs: [TextRun]) {
        // Etichette orarie dell'intestazione, raggruppate per riga (la più alta con più etichette).
        let labels = runs.compactMap { run -> (TextRun, Int)? in
            // "9h00 9h50" può arrivare come un unico pezzo: si separa.
            guard let m = Grid.minutes(run.text) else { return nil }
            return (run, m)
        }
        guard labels.count >= 6 else { return nil }
        let byRow = Dictionary(grouping: labels) { Int(($0.0.midY / 3).rounded()) }
        guard let (rowKey, rowLabels) = byRow.max(by: { $0.value.count < $1.value.count }), rowLabels.count >= 6 else { return nil }
        _ = rowKey
        let sorted = rowLabels.sorted { $0.0.rect.minX < $1.0.rect.minX }

        // Un'etichetta attaccata alla successiva (es. "9h50" subito prima di "10h00") segna la fine
        // dell'ora precedente, non l'inizio di una nuova colonna.
        struct Mark { let x: CGFloat; let minutes: Int; let isEnd: Bool }
        var marks: [Mark] = []
        for (i, (run, m)) in sorted.enumerated() {
            let next = i + 1 < sorted.count ? sorted[i + 1].0 : nil
            let isEnd = next.map { $0.rect.minX - run.rect.maxX < 3.5 } ?? true
            marks.append(Mark(x: run.rect.minX, minutes: m, isEnd: isEnd))
        }
        let rightEdge = sorted.last!.0.rect.maxX

        // Giorni: un nuovo giorno comincia quando l'orario torna indietro.
        let dayRuns = runs.filter { Grid.dayNames[$0.text.lowercased()] != nil }.sorted { $0.midX < $1.midX }
        var columns: [Column] = []
        var dayIndex = 0
        var hour = 0
        var lastStart = -1
        let starts = marks.enumerated().filter { !$0.element.isEnd }
        for (n, (i, mark)) in starts.enumerated() {
            if mark.minutes <= lastStart { dayIndex += 1; hour = 0 }
            lastStart = mark.minutes
            hour += 1
            let nextStartX = n + 1 < starts.count ? starts[n + 1].element.x : rightEdge
            // Fine dell'ora: marcatore di fine subito dopo, altrimenti inizio della successiva.
            let endMark = i + 1 < marks.count && marks[i + 1].isEnd ? marks[i + 1].minutes : nil
            let nextStart = n + 1 < starts.count ? starts[n + 1].element.minutes : nil
            let end = endMark ?? (nextStart.flatMap { $0 > mark.minutes ? $0 : nil } ?? mark.minutes + 50)
            let weekday = dayIndex < dayRuns.count ? Grid.dayNames[dayRuns[dayIndex].text.lowercased()]! : 2 + dayIndex
            columns.append(Column(weekday: weekday, hour: hour, minX: mark.x - 1, maxX: nextStartX - 1,
                                  start: mark.minutes, end: end))
        }
        guard columns.count >= 5 else { return nil }
        self.columns = columns
        self.headerY = rowLabels.map(\.0.rect.minY).min()!
    }

    private var gridMinX: CGFloat { columns.map(\.minX).min()! }

    /// Etichette delle classi: a sinistra della griglia, sotto l'intestazione, dall'alto in basso.
    func classLabels(runs: [TextRun]) -> [TextRun] {
        runs
            .filter { $0.rect.maxX < gridMinX && $0.midY < headerY && $0.text.first?.isNumber == true }
            .sorted { $0.midY > $1.midY }
    }

    /// Lezioni della riga dell'etichetta `labels[index]`.
    func slots(row index: Int, labels: [TextRun], runs: [TextRun]) -> [TimetableSlot] {
        // La riga va a metà strada dalle etichette vicine.
        let label = labels[index]
        let rowHeight = labels.count > 1
            ? abs(labels[min(index + 1, labels.count - 1)].midY - labels[max(index - 1, 0)].midY) / CGFloat(index == 0 || index == labels.count - 1 ? 1 : 2)
            : 60
        let top = label.midY + rowHeight / 2
        let bottom = label.midY - rowHeight / 2

        let cellRuns = runs.filter { $0.midY < top && $0.midY > bottom && $0.rect.minX >= gridMinX - 2 }
        // Ogni cella ha le righe centrate sulla stessa x: si raggruppa per centro.
        var clusters: [[TextRun]] = []
        for run in cellRuns.sorted(by: { $0.midX < $1.midX }) {
            if let i = clusters.firstIndex(where: { abs(($0.map(\.midX).reduce(0, +) / CGFloat($0.count)) - run.midX) < 6 }) {
                clusters[i].append(run)
            } else {
                clusters.append([run])
            }
        }

        var slots: [TimetableSlot] = []
        for cluster in clusters {
            let lines = cluster.sorted { $0.midY > $1.midY }.map(\.text)
            guard let first = lines.first else { continue }
            let centerX = cluster.map(\.midX).reduce(0, +) / CGFloat(cluster.count)
            guard let covered = coveredColumns(centerX: centerX) else { continue }
            let room = lines.count > 1 && Self.looksLikeRoom(lines.last!) ? lines.last : nil
            let teacherLines = lines.dropFirst().dropLast(room == nil ? 0 : 1)
            let teachers = teacherLines
                .flatMap { $0.split(separator: ",") }
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            slots.append(TimetableSlot(
                weekday: covered.first!.weekday, hour: covered.first!.hour, span: covered.count,
                code: first, teachers: teachers, room: room,
                start: covered.first!.start, end: covered.last!.end))
        }
        return slots.sorted { ($0.weekday, $0.hour) < ($1.weekday, $1.hour) }
    }

    /// Una cella di un'ora ha il testo al centro della colonna; una di due ore sul bordo tra le due.
    private func coveredColumns(centerX: CGFloat) -> [Column]? {
        guard let i = columns.firstIndex(where: { centerX >= $0.minX && centerX < $0.maxX }) else { return nil }
        let column = columns[i]
        let width = column.maxX - column.minX
        let offset = centerX - column.minX
        if offset < width * 0.2, i > 0, columns[i - 1].weekday == column.weekday {
            return [columns[i - 1], column]
        }
        if offset > width * 0.8, i + 1 < columns.count, columns[i + 1].weekday == column.weekday {
            return [column, columns[i + 1]]
        }
        return [column]
    }

    /// Aule: "2_33", "A_RIC", "LIG", "LaE", "Pal2", "ZZ_27_Lab_ELT1"…
    static func looksLikeRoom(_ text: String) -> Bool {
        guard !text.contains(" "), text.count <= 16 else { return false }
        if text.contains("_") { return true }
        let hasLower = text.contains { $0.isLowercase }
        let hasUpper = text.contains { $0.isUppercase }
        return (hasLower && hasUpper) || (text.count <= 4 && text.allSatisfy { $0.isUppercase })
    }
}
