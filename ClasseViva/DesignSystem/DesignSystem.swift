import ClasseVivaKit
import SwiftUI

// MARK: - Colori

enum Palette {
    /// Tavolozza curata per le materie: tinte distinguibili, sature ma non accese.
    private static let subjects: [Color] = [
        Color(red: 0.36, green: 0.42, blue: 0.96), // indaco
        Color(red: 0.96, green: 0.52, blue: 0.22), // arancio
        Color(red: 0.18, green: 0.70, blue: 0.56), // verde acqua
        Color(red: 0.88, green: 0.30, blue: 0.48), // lampone
        Color(red: 0.55, green: 0.38, blue: 0.92), // viola
        Color(red: 0.14, green: 0.62, blue: 0.86), // azzurro
        Color(red: 0.86, green: 0.66, blue: 0.10), // senape
        Color(red: 0.42, green: 0.66, blue: 0.24), // verde oliva
        Color(red: 0.80, green: 0.36, blue: 0.24), // terracotta
        Color(red: 0.32, green: 0.52, blue: 0.62)  // ardesia
    ]

    /// Stesso nome → stesso colore, a ogni avvio (hashValue di Swift è casuale, quindi djb2).
    static func subject(_ name: String) -> Color {
        let key = SubjectNames.base(name).lowercased().trimmingCharacters(in: .whitespaces)
        let hash = key.unicodeScalars.reduce(UInt64(5381)) { ($0 &<< 5) &+ $0 &+ UInt64($1.value) }
        return subjects[Int(hash % UInt64(subjects.count))]
    }

    static func grade(_ value: Double?) -> Color {
        guard let value else { return .secondary }
        switch value {
        case ..<5.5: return Color(red: 0.90, green: 0.26, blue: 0.27)
        case ..<6: return Color(red: 0.95, green: 0.50, blue: 0.20)
        case ..<6.5: return Color(red: 0.90, green: 0.68, blue: 0.10)
        default: return Color(red: 0.20, green: 0.70, blue: 0.40)
        }
    }

    /// Verde fino al 15% di ore perse, poi ambra, rosso oltre il 25% (limite di legge).
    static func absenceTint(_ ratio: Double?) -> Color {
        guard let ratio else { return .secondary }
        switch ratio {
        case ..<0.15: return Color(red: 0.20, green: 0.70, blue: 0.40)
        case ..<0.25: return Color(red: 0.95, green: 0.60, blue: 0.15)
        default: return Color(red: 0.90, green: 0.26, blue: 0.27)
        }
    }

    static let homework = Color(red: 0.98, green: 0.55, blue: 0.20)
    static let test = Color(red: 0.90, green: 0.30, blue: 0.40)
    static let event = Color(red: 0.36, green: 0.42, blue: 0.96)
}

// MARK: - Formattazione

enum Fmt {
    static let locale = Locale(identifier: "it_IT")

    /// Date e ore sempre in ora italiana, come le calcola ClasseViva, qualunque sia il fuso del dispositivo.
    static var date: Date.FormatStyle { Date.FormatStyle(locale: locale, timeZone: CVDate.timeZone) }

    static func long(_ date: Date) -> String {
        date.formatted(Self.date.weekday(.wide).day().month(.wide)).capitalizedFirst
    }

    static func dayMonth(_ date: Date) -> String {
        date.formatted(Self.date.day().month(.abbreviated))
    }

    static func weekday(_ date: Date) -> String {
        date.formatted(Self.date.weekday(.wide)).capitalizedFirst
    }

    /// 490 → "8:10"
    static func minutes(_ value: Int) -> String {
        String(format: "%d:%02d", value / 60, value % 60)
    }

    /// Troncata (non arrotondata) al primo decimale: 0,0349 → "3,4 %".
    static func percent(_ ratio: Double) -> String {
        let truncated = (ratio * 1000 + 1e-9).rounded(.down) / 1000
        return truncated.formatted(.percent.precision(.fractionLength(1)).locale(locale))
    }

    static func weekdayShort(_ date: Date) -> String {
        date.formatted(Self.date.weekday(.abbreviated)).capitalizedFirst
    }

    static func time(_ date: Date) -> String {
        date.formatted(Self.date.hour().minute())
    }

    /// Solo il numero del giorno: "30".
    static func dayNumber(_ date: Date) -> String {
        date.formatted(Self.date.day())
    }

    static func relativeDay(_ date: Date) -> String {
        let cal = CVDate.calendar
        if cal.isDateInToday(date) { return "Oggi" }
        if cal.isDateInTomorrow(date) { return "Domani" }
        if cal.isDateInYesterday(date) { return "Ieri" }
        return long(date)
    }

    static func average(_ value: Double?) -> String {
        guard let value else { return "–" }
        return value.formatted(.number.precision(.fractionLength(2)).locale(locale))
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

// MARK: - Piattaforma

extension EnvironmentValues {
    /// Larghezza stretta (iPhone, iPad affiancato): colonne impilate e riquadri su due righe.
    /// Su Mac è sempre falso.
    @Entry var isCompact = false
}

/// Imposta `isCompact` dalla size class orizzontale; su Mac non fa nulla.
struct CompactLayoutReader: ViewModifier {
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    func body(content: Content) -> some View {
        content.environment(\.isCompact, sizeClass == .compact)
    }
    #else
    func body(content: Content) -> some View { content }
    #endif
}

enum Clipboard {
    static func copy(_ text: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #else
        UIPasteboard.general.string = text
        #endif
    }
}

/// Margini della pagina: ampi su Mac e iPad, più stretti su iPhone.
struct PagePadding: ViewModifier {
    @Environment(\.isCompact) private var isCompact
    func body(content: Content) -> some View {
        content.padding(isCompact ? 16 : 28)
    }
}

extension View {
    func pagePadding() -> some View { modifier(PagePadding()) }

    /// Fondo dei riquadri numerici (media, assenze…). Niente vetro: su iPhone, in griglia, il contenitore del
    /// vetro fondeva i riquadri vicini e in modalità scura ne copriva il testo.
    func tileBackground() -> some View {
        background(.background.secondary, in: .rect(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.separator.opacity(0.6), lineWidth: 0.5))
    }

    /// Codici, email e Client ID: niente maiuscola automatica né correttore.
    func plainTextEntry() -> some View {
        #if os(iOS)
        textInputAutocapitalization(.never).autocorrectionDisabled()
        #else
        autocorrectionDisabled()
        #endif
    }
}

/// Riquadri affiancati su una riga, oppure in griglia a due colonne quando lo spazio è poco.
struct TileRow<Content: View>: View {
    var spacing: CGFloat = 12
    @ViewBuilder var content: Content
    @Environment(\.isCompact) private var isCompact

    var body: some View {
        if isCompact {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: spacing), GridItem(.flexible(), spacing: spacing)],
                      spacing: spacing) { content }
        } else {
            HStack(spacing: spacing) { content }
        }
    }
}

// MARK: - Superfici

struct Card<Content: View>: View {
    var tint: Color?
    var padding: CGFloat = 18
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(.background.secondary)
                    .overlay {
                        if let tint {
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .fill(tint.gradient.opacity(0.08))
                        }
                    }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(.separator.opacity(0.6), lineWidth: 0.5)
            }
    }
}

struct CardHeader: View {
    let title: String
    let symbol: String
    var tint: Color = .accentColor
    var trailing: String?

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(tint.gradient, in: .rect(cornerRadius: 7, style: .continuous))
            Text(title).font(.headline)
            Spacer()
            if let trailing {
                Text(trailing).font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
            }
        }
    }
}

// MARK: - Elementi

struct GradeBadge: View {
    let grade: Grade
    var size: CGFloat = 40

    var body: some View {
        let color = grade.countsTowardAverage ? Palette.grade(grade.decimalValue) : Color.blue
        Text(grade.displayValue ?? "–")
            .font(.system(size: size * 0.42, weight: .bold, design: .rounded))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.14), in: .rect(cornerRadius: size * 0.3, style: .continuous))
            .strikethrough(grade.canceled == true)
    }
}

struct SubjectDot: View {
    let name: String
    var body: some View {
        Circle().fill(Palette.subject(name).gradient).frame(width: 8, height: 8)
    }
}

struct Pill: View {
    let text: String
    var tint: Color = .secondary

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(tint.opacity(0.13), in: .capsule)
    }
}

extension AgendaEvent.Category {
    var title: String {
        switch self {
        case .test: "Verifica"
        case .homework: "Compito assegnato"
        case .note: "Annotazione"
        }
    }

    var symbol: String {
        switch self {
        case .test: "pencil.and.list.clipboard"
        case .homework: "book.closed.fill"
        case .note: "pin.fill"
        }
    }

    var tint: Color {
        switch self {
        case .test: Palette.test
        case .homework: Palette.homework
        case .note: Palette.event
        }
    }
}

/// Un'annotazione dell'agenda ClasseViva: tipo, materia, docente (sempre visibile) e testo completo.
struct AnnotationRow: View {
    let event: AgendaEvent
    let subject: String?
    var showDate = false

    var body: some View {
        let tint = subject.map(Palette.subject) ?? event.category.tint
        HStack(alignment: .top, spacing: 12) {
            RoundedRectangle(cornerRadius: 2).fill(tint.gradient).frame(width: 4)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Image(systemName: event.category.symbol).font(.caption).foregroundStyle(event.category.tint)
                    Text(subject ?? event.category.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(subject == nil ? AnyShapeStyle(.primary) : AnyShapeStyle(tint))
                    if event.category == .test { Pill(text: "Verifica", tint: Palette.test) }
                    Spacer(minLength: 8)
                    if showDate, let begin = event.begin {
                        Text(Fmt.relativeDay(begin)).font(.caption).foregroundStyle(.secondary)
                    } else if event.hasTime, let begin = event.begin {
                        Text(Fmt.time(begin)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
                Text(event.text)
                    .font(.body)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                if let teacher = event.teacherName {
                    Label(teacher, systemImage: "person.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

extension ClassroomTask {
    var statusTitle: String {
        switch state {
        case .turnedIn: late ? "Consegnato in ritardo" : "Consegnato"
        case .returned: grade.map { "Restituito · \($0.formatted())\(maxPoints.map { "/\($0.formatted())" } ?? "")" } ?? "Restituito"
        default: isMissing ? "Mancante" : "Da consegnare"
        }
    }

    var statusTint: Color {
        switch state {
        case .turnedIn, .returned: .green
        default: isMissing ? Palette.test : Palette.homework
        }
    }
}

/// Un compito di Classroom: materia, titolo, scadenza, stato e link.
struct ClassroomTaskRow: View {
    @Environment(AppState.self) private var state
    let task: ClassroomTask
    var showDate = false
    @State private var expanded = false

    var body: some View {
        let done = state.isDone(task)
        let tint = Palette.subject(task.subject)
        HStack(alignment: .top, spacing: 10) {
            DoneToggle(isOn: done) { withAnimation(.smooth) { state.toggleDone(task) } }
                .disabled(task.isDone)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(task.subject).font(.subheadline.weight(.semibold)).foregroundStyle(tint)
                    Pill(text: task.statusTitle, tint: task.statusTint)
                    Spacer(minLength: 8)
                    if showDate, let due = task.due {
                        Text(Fmt.relativeDay(due)).font(.caption).foregroundStyle(.secondary)
                    } else if task.hasDueTime, let due = task.due {
                        Label(Fmt.time(due), systemImage: "clock").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
                Text(task.title)
                    .font(.body.weight(.medium))
                    .strikethrough(done && !task.isDone)
                    .foregroundStyle(done ? .secondary : .primary)
                    .fixedSize(horizontal: false, vertical: true)
                if let details = task.details, !details.isEmpty {
                    Text(details)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(expanded ? nil : 2)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        .onTapGesture { withAnimation(.smooth(duration: 0.2)) { expanded.toggle() } }
                }
                HStack(spacing: 10) {
                    Text(task.courseName).font(.caption).foregroundStyle(.tertiary).lineLimit(1)
                    if let link = task.link {
                        Link(destination: link) { Label("Apri in Classroom", systemImage: "arrow.up.right.square") }
                            .font(.caption)
                    }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct DoneToggle: View {
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(isOn ? AnyShapeStyle(Color.green) : AnyShapeStyle(.tertiary))
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .help(isOn ? "Segna come da fare" : "Segna come fatto")
    }
}

struct EmptyHint: View {
    let text: String
    let symbol: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
            Text(text)
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 6)
    }
}

/// Intestazione grande in cima a ogni sezione. Su iOS il titolo è già nella barra di navigazione,
/// quindi restano sottotitolo e controlli; su iPhone i controlli vanno sotto, a tutta larghezza.
struct PageHeader<Accessory: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var accessory: Accessory
    @Environment(\.isCompact) private var isCompact

    var body: some View {
        if isCompact {
            VStack(alignment: .leading, spacing: 12) {
                if let subtitle {
                    Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                }
                accessory
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    #if os(macOS)
                    Text(title).font(.system(size: 30, weight: .bold, design: .rounded))
                    #endif
                    if let subtitle {
                        Text(subtitle).font(.title3).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                accessory
            }
        }
    }
}

extension PageHeader where Accessory == EmptyView {
    init(title: String, subtitle: String? = nil) {
        self.init(title: title, subtitle: subtitle) { EmptyView() }
    }
}

// MARK: - Anteprime

#if DEBUG
extension AppState {
    /// Stato con i dati demo, per le anteprime di Xcode: niente login, rete o Calendario.
    static func preview(section: AppSection = .tomorrow) -> AppState {
        let state = AppState(demo: true)
        state.loadDemo()
        state.section = section
        return state
    }
}

extension View {
    /// Ambiente dell'app (stato demo, layout compatto su iPhone, colore) per un `#Preview`.
    func previewEnvironment(section: AppSection = .tomorrow) -> some View {
        environment(AppState.preview(section: section))
            .modifier(CompactLayoutReader())
            .environment(\.timeZone, CVDate.timeZone)
            .tint(Palette.event)
    }
}
#endif
