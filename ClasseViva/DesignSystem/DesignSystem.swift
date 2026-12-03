#if canImport(QuickLook)
import QuickLook
#endif
import ClasseVivaKit
import SwiftUI

// MARK: - Colori

extension Color {
    /// Un colore con due varianti: una per il tema chiaro e una, più luminosa e meno satura, per lo scuro.
    /// Il tema scuro è quello principale: le varianti scure sono pensate per leggersi sul nero.
    init(light: (Double, Double, Double), dark: (Double, Double, Double)) {
        let l = Color(red: light.0, green: light.1, blue: light.2)
        let d = Color(red: dark.0, green: dark.1, blue: dark.2)
        #if os(iOS)
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(d) : UIColor(l) })
        #elseif os(Android)
        // Su Android, per ora, solo la variante scura (il tema principale).
        self = d
        #else
        self.init(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(d) : NSColor(l)
        })
        #endif
    }

    init(palette: PaletteColor) {
        self.init(light: palette.light, dark: palette.dark)
    }
}

enum Palette {
    /// Tavolozza delle materie, la stessa del widget (`SubjectPalette` in ClasseVivaKit).
    private static let subjects: [Color] = SubjectPalette.colors.map { Color(palette: $0) }

    /// Stesso nome → stesso colore, a ogni avvio.
    static func subject(_ name: String) -> Color {
        subjects[SubjectPalette.index(for: name)]
    }

    // Colori di stato, usati in tutta l'app al posto di quelli di sistema.
    static let positive = Color(light: (0.15, 0.62, 0.33), dark: (0.36, 0.85, 0.52))
    static let caution = Color(light: (0.80, 0.56, 0.00), dark: (1.00, 0.80, 0.27))
    static let warning = Color(light: (0.91, 0.47, 0.07), dark: (1.00, 0.65, 0.30))
    static let negative = Color(light: (0.85, 0.20, 0.23), dark: (1.00, 0.43, 0.42))
    static let info = Color(light: (0.20, 0.42, 0.92), dark: (0.47, 0.64, 1.00))

    /// Rosso sotto il 5, giallo per i voti che iniziano per 5, verde dal 6 in su.
    static func grade(_ value: Double?) -> Color {
        guard let value else { return .secondary }
        switch value {
        case ..<5: return negative
        case ..<6: return caution
        default: return positive
        }
    }

    /// Verde fino al 15% di ore perse, poi arancio, rosso oltre il 25% (limite di legge).
    static func absenceTint(_ ratio: Double?) -> Color {
        guard let ratio else { return .secondary }
        switch ratio {
        case ..<0.15: return positive
        case ..<0.25: return warning
        default: return negative
        }
    }

    static let homework = warning
    static let test = Color(palette: SubjectPalette.test)
    static let event = Color(light: (0.36, 0.42, 0.96), dark: (0.53, 0.60, 1.00))
}

// MARK: - Simboli

extension Image {
    /// Simboli disegnati apposta per l'app, nel catalogo degli asset.
    static let customSymbols: Set<String> = ["classroom"]

    /// Un SF Symbol, oppure uno dei simboli dell'app (es. "classroom"): si colorano allo stesso modo.
    static func symbol(_ name: String) -> Image {
        customSymbols.contains(name) ? Image(name) : Image(systemName: name)
    }
}

extension AppSection {
    var icon: ChalkIconView { chalkIcon(symbol) }

    /// Etichetta per barra laterale, schede e menu: stesso tipo per tutti, così le barre di sistema la riconoscono.
    var label: Label<Text, ChalkIconView> { Label { Text(title) } icon: { icon } }

    /// Come `label`, ma su iPhone e iPad la prima sezione dice "Oggi" o "Domani".
    func label(focus: FocusDay) -> Label<Text, ChalkIconView> {
        Label { Text(title(focus: focus)) } icon: { chalkIcon(symbol(focus: focus)) }
    }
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

    /// Ore di assenza ufficiali: "142" oppure "12,5" se il registro dà un decimale.
    static func hours(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)).locale(locale))
    }

    /// "27/11"
    static func shortDay(_ date: Date) -> String {
        date.formatted(Self.date.day(.twoDigits).month(.twoDigits))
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

    /// Voto arrotondato al mezzo: 5,5 → "5,5", 6 → "6".
    static func halfGrade(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)).locale(locale))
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
    var isCompact: Bool {
        get { self[IsCompactKey.self] }
        set { self[IsCompactKey.self] = newValue }
    }
}

private struct IsCompactKey: EnvironmentKey {
    static let defaultValue = false
}

/// Imposta `isCompact` dalla size class orizzontale; su Mac non fa nulla.
struct CompactLayoutReader: ViewModifier {
    #if os(iOS)
    @Environment(\.horizontalSizeClass) var sizeClass
    func body(content: Content) -> some View {
        content.environment(\.isCompact, sizeClass == .compact)
    }
    #elseif os(Android)
    func body(content: Content) -> some View { content.environment(\.isCompact, true) }
    #else
    func body(content: Content) -> some View { content }
    #endif
}

enum Clipboard {
    static func copy(_ text: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #elseif os(Android)
        UIPasteboard.general.string = text
        #else
        UIPasteboard.general.string = text
        #endif
    }
}

/// Margini della pagina: ampi su Mac e iPad, più stretti su iPhone.
struct PagePadding: ViewModifier {
    @Environment(\.isCompact) var isCompact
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
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).chalkSeparatorBorder())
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
    @Environment(\.isCompact) var isCompact

    var body: some View {
        #if os(Android)
        // Una colonna: la griglia pigra dentro la pagina che scorre non si può misurare su Android.
        VStack(spacing: spacing) { content }
        #else
        if isCompact {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: spacing), GridItem(.flexible(), spacing: spacing)],
                      spacing: spacing) { content }
        } else {
            HStack(spacing: spacing) { content }
        }
        #endif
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
                    .fill(Palette.surface)
                    .overlay {
                        if let tint {
                            #if os(Android)
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .fill(tint.opacity(0.08) as Color)
                            #else
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .fill(tint.gradient.opacity(0.08))
                            #endif
                        }
                    }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .chalkSeparatorBorder()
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
            chalkIcon(symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(tint.gradient, in: .rect(cornerRadius: 7, style: .continuous))
            Text(title).font(.headline)
            Spacer()
            if let trailing {
                Text(trailing).font(.subheadline).foregroundStyle(.secondary).chalkMonospacedDigit()
            }
        }
    }
}

// MARK: - Elementi

struct GradeBadge: View {
    let grade: Grade
    var size: CGFloat = 40

    var body: some View {
        let color = grade.countsTowardAverage ? Palette.grade(grade.decimalValue) : Palette.info
        Text(grade.displayValue ?? "–")
            .font(.system(size: size * 0.42, weight: .bold, design: .rounded))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.14), in: .rect(cornerRadius: size * 0.3, style: .continuous))
            .strikethrough(grade.canceled == true)
    }
}

/// Media di una materia arrotondata al mezzo voto, dentro un anello che si riempie fino a quel voto
/// (10 = cerchio intero, 7,5 = tre quarti) con il colore del voto.
struct GradeRing: View {
    let average: Double?
    var size: CGFloat = 44

    var body: some View {
        let rounded = average.map(GradeRounding.halfStep)
        // Un 5,6 arrotondato a 6 non è sufficiente: resta del colore del 5.
        let color = Palette.grade(rounded.map { average.map { $0 < 6 } == true ? min($0, 5.5) : $0 })
        let line = size * 0.1
        ZStack {
            // Traccia tenue: sul nero un grigio pieno pesa troppo.
            Circle().stroke(color.opacity(rounded == nil ? 0.15 : 0.2), lineWidth: line)
            if let rounded {
                Circle()
                    .trim(from: 0, to: min(max(rounded / 10, 0), 1))
                    .stroke(color, style: StrokeStyle(lineWidth: line, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            Text(rounded.map(Fmt.halfGrade) ?? "–")
                .font(.system(size: size * 0.34, weight: .bold, design: .rounded).chalkMonospacedDigit())
                .foregroundStyle(rounded == nil ? Palette.tertiary : AnyShapeStyle(color))
                .minimumScaleFactor(0.7)
                .lineLimit(1)
                .padding(line)
        }
        .frame(width: size, height: size)
        .chalkIgnoreChildren()
        .accessibilityLabel(rounded.map { "Media \(Fmt.halfGrade($0))" } ?? "Nessun voto")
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
    /// "da sabato" quando l'evento è mostrato in un giorno diverso dal suo.
    var from: String? = nil

    var body: some View {
        let tint = subject.map(Palette.subject) ?? event.category.tint
        HStack(alignment: .top, spacing: 12) {
            RoundedRectangle(cornerRadius: 2).fill(tint.gradient).frame(width: 4)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    chalkIcon(event.category.symbol).font(.caption).foregroundStyle(event.category.tint)
                    Text(subject ?? event.category.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(subject == nil ? AnyShapeStyle(.primary) : AnyShapeStyle(tint))
                    if event.category == .test { Pill(text: "Verifica", tint: Palette.test) }
                    Spacer(minLength: 8)
                    if let from {
                        Text(from).font(.caption).foregroundStyle(.secondary).fixedSize()
                    }
                    if showDate, let begin = event.begin {
                        Text(Fmt.relativeDay(begin)).font(.caption).foregroundStyle(.secondary)
                    } else if event.hasTime, let begin = event.begin {
                        Text(Fmt.time(begin)).font(Font.caption.chalkMonospacedDigit()).foregroundStyle(.secondary)
                    }
                }
                Text(event.text)
                    .font(.body)
                    .chalkSelectable()
                    .chalkWrapText()
                if let teacher = event.teacherName {
                    chalkLabel(teacher, "person.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .chalkWrapText()
                }
            }
        }
        .chalkWrapText()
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
        case .turnedIn, .returned: Palette.positive
        default: isMissing ? Palette.test : Palette.homework
        }
    }
}

/// Un compito di Classroom: materia, titolo, scadenza, stato e link.
struct ClassroomTaskRow: View {
    @Environment(AppState.self) var state
    let task: ClassroomTask
    var showDate = false
    @State var expanded = false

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
                        chalkLabel(Fmt.time(due), "clock").font(Font.caption.chalkMonospacedDigit()).foregroundStyle(.secondary)
                    }
                }
                Text(task.title)
                    .font(.body.weight(.medium))
                    .strikethrough(done && !task.isDone)
                    .foregroundStyle(done ? .secondary : .primary)
                    .chalkWrapText()
                if let details = task.details, !details.isEmpty {
                    Text(details)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(expanded ? nil : 2)
                        .chalkWrapText()
                        .chalkSelectable()
                        .onTapGesture { withAnimation(.smooth(duration: 0.2)) { expanded.toggle() } }
                }
                HStack(spacing: 10) {
                    Text(task.courseName).font(.caption).foregroundStyle(Palette.tertiary).lineLimit(1)
                    if let link = task.link {
                        Link(destination: link) { chalkLabel("Apri in Classroom", "arrow.up.right.square") }
                            .font(.caption)
                    }
                }
            }
        }
        .chalkWrapText()
    }
}

struct DoneToggle: View {
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            chalkIcon(isOn ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(isOn ? AnyShapeStyle(Palette.positive) : Palette.tertiary)
                .chalkSymbolReplace()
        }
        .buttonStyle(.plain)
        .chalkHelp(isOn ? "Segna come da fare" : "Segna come fatto")
    }
}

struct EmptyHint: View {
    let text: String
    let symbol: String

    var body: some View {
        HStack(spacing: 8) {
            chalkIcon(symbol)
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
    @Environment(\.isCompact) var isCompact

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
    /// Parte in modalità scura, il tema principale.
    func previewEnvironment(section: AppSection = .tomorrow, scheme: ColorScheme = .dark) -> some View {
        environment(AppState.preview(section: section))
            .modifier(CompactLayoutReader())
            .environment(\.timeZone, CVDate.timeZone)
            .tint(Palette.event)
            .preferredColorScheme(scheme)
    }
}
#endif

// MARK: - Compatibilità con Android (Skip): su Apple chiamano le API di sempre

extension Palette {
    static func separator(_ opacity: Double) -> AnyShapeStyle {
        #if os(Android)
        AnyShapeStyle(Color.gray.opacity(opacity * 0.6))
        #else
        AnyShapeStyle(.separator.opacity(opacity))
        #endif
    }

    /// Fondo delle carte: `.background.secondary` su Apple; su Android, dove quel colore esce chiaro, un grigio scuro fisso.
    static var surface: AnyShapeStyle {
        #if os(Android)
        AnyShapeStyle(Color(red: 0.11, green: 0.11, blue: 0.13))
        #else
        AnyShapeStyle(.background.secondary)
        #endif
    }

    static var quaternary: AnyShapeStyle {
        #if os(Android)
        AnyShapeStyle(Color.gray.opacity(0.5))
        #else
        AnyShapeStyle(.quaternary)
        #endif
    }

    static var tertiary: AnyShapeStyle {
        #if os(Android)
        AnyShapeStyle(Color.gray)
        #else
        AnyShapeStyle(.tertiary)
        #endif
    }
}

extension Font {
    /// Cifre a larghezza fissa (su Android per ora normali).
    func chalkMonospacedDigit() -> Font {
        #if os(Android)
        self
        #else
        monospacedDigit()
        #endif
    }
}

extension Text {
    func chalkMonospacedDigit() -> Text {
        #if os(Android)
        self
        #else
        monospacedDigit()
        #endif
    }
}

extension View {
    func chalkIgnoreChildren() -> some View {
        #if os(Android)
        self
        #else
        accessibilityElement(children: .ignore)
        #endif
    }

    func chalkSelectable() -> some View {
        #if os(Android)
        self
        #else
        textSelection(.enabled)
        #endif
    }

    func chalkSymbolReplace() -> some View {
        #if os(Android)
        self
        #else
        contentTransition(.symbolEffect(.replace))
        #endif
    }

    func chalkHelp(_ text: String) -> some View {
        #if os(Android)
        self
        #else
        help(text)
        #endif
    }
}

extension InsettableShape {
    /// Il bordo sottile con il colore dei separatori di sistema.
    func chalkSeparatorBorder() -> some View {
        #if os(Android)
        strokeBorder(Color.gray.opacity(0.3), lineWidth: 0.5)
        #else
        strokeBorder(.separator.opacity(0.6), lineWidth: 0.5)
        #endif
    }
}

extension View {
    /// Vetro liquido su Apple; su Android un riquadro tinta unita.
    func chalkGlass(cornerRadius: CGFloat, tint: Color? = nil) -> some View {
        #if os(Android)
        background(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill((tint ?? Color.white).opacity(0.14)))
        #else
        glassEffect(tint.map { Glass.regular.tint($0) } ?? Glass.regular, in: .rect(cornerRadius: cornerRadius))
        #endif
    }

    func chalkProminentButton() -> some View {
        #if os(Android)
        buttonStyle(.borderedProminent)
        #else
        buttonStyle(.glassProminent)
        #endif
    }

    func chalkDefaultAction() -> some View {
        #if os(Android)
        self
        #else
        keyboardShortcut(.defaultAction)
        #endif
    }

    func chalkBounceBasedOnSize() -> some View {
        #if os(Android)
        self
        #else
        scrollBounceBehavior(.basedOnSize)
        #endif
    }

    func chalkControlSize(_ size: ControlSize) -> some View {
        #if os(Android)
        self
        #else
        controlSize(size)
        #endif
    }

    /// Anteprima del file (QuickLook su Apple); su Android si apre in un visualizzatore esterno, nella fase 2 del piano.
    func chalkQuickLook(_ url: Binding<URL?>) -> some View {
        #if os(Android)
        androidDocumentPreview(self, url)
        #else
        quickLookPreview(url)
        #endif
    }

    func chalkGlassButton() -> some View {
        #if os(Android)
        buttonStyle(.bordered)
        #else
        buttonStyle(.glass)
        #endif
    }

    /// Tutta l'area (anche i vuoti) risponde al tocco.
    func chalkTapArea() -> some View {
        #if os(Android)
        self
        #else
        contentShape(.rect)
        #endif
    }

    func chalkAccessibilityLabel(_ label: String) -> some View {
        #if os(Android)
        self
        #else
        accessibilityLabel(label)
        #endif
    }
}

/// Stato vuoto: `ContentUnavailableView` su Apple, un titolo con icona e testo su Android.
struct ChalkEmptyState: View {
    let title: String
    let systemImage: String
    var description: Text?
    var searchText: String?

    init(_ title: String, systemImage: String, description: Text? = nil) {
        self.title = title
        self.systemImage = systemImage
        self.description = description
    }

    private init(searchText: String) {
        self.title = "Nessun risultato"
        self.systemImage = "magnifyingglass"
        self.searchText = searchText
    }

    static func search(text: String) -> ChalkEmptyState { ChalkEmptyState(searchText: text) }

    var body: some View {
        #if os(Android)
        VStack(spacing: 8) {
            chalkIcon(systemImage).font(.largeTitle).foregroundStyle(.secondary)
            Text(title).font(.title3.weight(.semibold))
            if let searchText {
                Text("Nessun risultato per «\(searchText)».").foregroundStyle(.secondary)
            } else if let description {
                description.foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        #else
        if let searchText {
            ContentUnavailableView.search(text: searchText)
        } else {
            ContentUnavailableView(title, systemImage: systemImage, description: description)
        }
        #endif
    }
}

/// Verticale (a sinistra) o orizzontale a seconda dello spazio: `AnyLayout` su Apple, un `if` su Android.
struct ChalkAdaptiveStack<Content: View>: View {
    let vertical: Bool
    var verticalSpacing: CGFloat = 8
    var horizontalSpacing: CGFloat = 8
    @ViewBuilder var content: Content

    var body: some View {
        #if os(Android)
        if vertical {
            VStack(alignment: .leading, spacing: verticalSpacing) { content }
        } else {
            HStack(spacing: horizontalSpacing) { content }
        }
        #else
        let layout = vertical ? AnyLayout(VStackLayout(alignment: .leading, spacing: verticalSpacing))
                              : AnyLayout(HStackLayout(spacing: horizontalSpacing))
        layout { content }
        #endif
    }
}

extension View {
    func chalkOnHover(_ action: @escaping (Bool) -> Void) -> some View {
        #if os(Android)
        self
        #else
        onHover(perform: action)
        #endif
    }
}

/// `GlassEffectContainer` su Apple; su Android il contenuto passa com'è.
struct ChalkGlassContainer<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        #if os(Android)
        content
        #else
        GlassEffectContainer { content }
        #endif
    }
}

extension View {
    func chalkHideMenuIndicator() -> some View {
        #if os(Android)
        self
        #else
        menuIndicator(.hidden)
        #endif
    }

    func chalkNumericTransition() -> some View {
        #if os(Android)
        self
        #else
        contentTransition(.numericText())
        #endif
    }

    /// Contenuto fisso in basso: `safeAreaInset` su Apple; su Android è sovrapposto al fondo.
    func chalkBottomInset<Inset: View>(@ViewBuilder _ inset: () -> Inset) -> some View {
        #if os(Android)
        overlay(alignment: .bottom) { inset() }
        #else
        safeAreaInset(edge: .bottom) { inset() }
        #endif
    }
}

extension InsettableShape {
    /// Bordo sottile di un colore con una certa opacità.
    func chalkBorder(_ color: Color, opacity: Double, lineWidth: CGFloat = 0.5) -> some View {
        strokeBorder(color.opacity(opacity), lineWidth: lineWidth)
    }

    func chalkDashedBorder(_ color: Color, opacity: Double) -> some View {
        strokeBorder(color.opacity(opacity), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
    }
}

extension View {
    func chalkGroupedForm() -> some View {
        #if os(Android)
        self
        #else
        formStyle(.grouped)
        #endif
    }

    func chalkGlassCapsule() -> some View {
        #if os(Android)
        background(Capsule().fill(Color.white.opacity(0.14)))
        #else
        glassEffect(.regular, in: .capsule)
        #endif
    }
}

extension View {
    /// Il testo va a capo e l'altezza segue il contenuto (`fixedSize` verticale su Apple; su Android è già così).
    func chalkWrapText() -> some View {
        #if os(Android)
        self
        #else
        fixedSize(horizontal: false, vertical: true)
        #endif
    }
}

/// `Label(titolo, systemImage:)` che passa da `Image.symbol`: su Android usa le icone Material dove Skip non ha il simbolo.
func chalkLabel(_ title: String, _ symbol: String) -> Label<Text, ChalkIconView> {
    Label { Text(title) } icon: { chalkIcon(symbol) }
}

/// `Button(titolo, systemImage:, role:, action:)` che passa da `Image.symbol`.
func chalkButton(_ title: String, _ symbol: String, role: ButtonRole? = nil, action: @escaping () -> Void) -> some View {
    Button(role: role, action: action) { chalkLabel(title, symbol) }
}

#if os(Android)
/// Su Android l'icona è una vista di misura fissa: le immagini degli asset non seguono il font come i simboli SF.
/// Usa l'icona Material tra le risorse (scripts/android-icons.py) o, se manca, il simbolo di Skip.
struct ChalkIcon: View {
    let name: String
    var size: CGFloat = 22

    var body: some View {
        if AndroidIcons.names.contains(name) {
            Image("sf_" + name.replacingOccurrences(of: ".", with: "_"), bundle: .module)
                .resizable()
                .renderingMode(.template)
                .scaledToFit()
                .frame(width: size, height: size)
        } else {
            Image(systemName: name)
                .frame(width: size, height: size)
        }
    }
}

typealias ChalkIconView = ChalkIcon

func chalkIcon(_ name: String) -> ChalkIcon { ChalkIcon(name: name) }
#else
typealias ChalkIconView = Image

func chalkIcon(_ name: String) -> Image { Image.symbol(name) }
#endif

extension View {
    /// Colonna di lettura larga al massimo `width` su schermi grandi; su Android (telefono) occupa tutta la larghezza.
    func chalkReadableWidth(_ width: CGFloat) -> some View {
        #if os(Android)
        self
        #else
        frame(maxWidth: width, alignment: .leading)
        #endif
    }
}
