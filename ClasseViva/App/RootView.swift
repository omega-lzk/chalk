import ClasseVivaKit
import SwiftUI

struct RootView: View {
    @Environment(AppState.self) var state

    var body: some View {
        Group {
            switch state.phase {
            case .launching:
                ProgressView().chalkControlSize(.large)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .loggedOut:
                LoginView()
            case .calendarOnboarding:
                CalendarOnboardingView()
            case .ready:
                MainView()
            }
        }
        .animation(.smooth(duration: 0.35), value: state.phase)
        .modifier(CompactLayoutReader())
        .environment(\.timeZone, CVDate.timeZone)
    }
}

struct MainView: View {
    @Environment(AppState.self) var state

    var body: some View {
        content
            .overlay(alignment: Self.bannerEdge == .top ? .top : .bottom) {
                if let error = state.lastError {
                    ErrorBanner(message: error) { state.lastError = nil }
                        .padding(20)
                        .transition(.move(edge: Self.bannerEdge).combined(with: .opacity))
                }
            }
            .animation(.smooth, value: state.lastError)
    }

    #if os(macOS)
    private static let bannerEdge = Edge.bottom

    @ViewBuilder private var content: some View {
        @Bindable var state = state
        NavigationSplitView {
            List(selection: Binding($state.section)) {
                Section {
                    ForEach(AppSection.allCases) { section in
                        section.label
                            .badge(badge(for: section))
                            .tag(section)
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 280)
            .chalkBottomInset { SidebarFooter() }
        } detail: {
            NavigationStack {
                detail
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        Task { await state.refresh() }
                    } label: {
                        if state.isRefreshing {
                            ProgressView().chalkControlSize(.small)
                        } else {
                            chalkLabel("Aggiorna", "arrow.clockwise")
                        }
                    }
                    .chalkHelp("Aggiorna da ClasseViva e sincronizza il Calendario (⌘R)")
                }
            }
        }
    }

    @ViewBuilder private var detail: some View {
        SectionView(section: state.section)
    }
    #elseif os(Android)
    // Android: barra Material in basso con le stesse schede dell'iPhone; "Altro" raccoglie il resto.
    private static let bannerEdge = Edge.top
    @Environment(UpdateModel.self) var updates: UpdateModel?
    @State var showSettings = false
    @State var phoneTab: PhoneTab = .section(.tomorrow)
    @State var morePath: [AppSection] = []

    enum PhoneTab: Hashable {
        case section(AppSection)
        case more
    }

    private static let phoneSections: [AppSection] = [.tomorrow, .agenda, .homework, .grades]
    private static let moreSections = AppSection.allCases.filter { !phoneSections.contains($0) }

    @ViewBuilder private var content: some View {
        TabView(selection: $phoneTab) {
            ForEach(Self.phoneSections) { section in
                stack { SectionView(section: section) }
                    .tabItem { section.label(focus: state.focusDay) }
                    .tag(PhoneTab.section(section))
            }
            moreStack
                .tabItem { chalkLabel("Altro", "ellipsis") }
                .tag(PhoneTab.more)
        }
        .onChange(of: state.section, initial: true) { _, section in
            if Self.phoneSections.contains(section) {
                phoneTab = .section(section)
            } else {
                phoneTab = .more
                morePath = [section]
            }
        }
        .onChange(of: phoneTab) { _, tab in
            if case .section(let section) = tab { state.section = section }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
    }

    private var moreStack: some View {
        NavigationStack(path: $morePath) {
            List {
                ForEach(Self.moreSections) { section in
                    NavigationLink(value: section) {
                        section.label
                    }
                }
                Section {
                    Button { showSettings = true } label: {
                        chalkLabel("Impostazioni", "gearshape")
                    }
                }
            }
            .navigationTitle("Altro")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: AppSection.self) { section in
                SectionView(section: section)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
    }

    private func stack(@ViewBuilder _ content: () -> some View) -> some View {
        NavigationStack {
            content()
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { Task { await state.refresh() } } label: { chalkLabel("Aggiorna", "arrow.clockwise") }
                            .disabled(state.isRefreshing)
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showSettings = true } label: { chalkLabel("Impostazioni", "gearshape") }
                    }
                }
        }
        .refreshable { await state.refresh() }
    }
    #else
    /// In basso c'è la barra delle schede.
    private static let bannerEdge = Edge.top
    @Environment(\.isCompact) var isCompact
    @Environment(UpdateModel.self) var updates: UpdateModel?
    @State var showSettings = false
    @State var phoneTab: PhoneTab = .section(.tomorrow)
    @State var morePath: [AppSection] = []

    enum PhoneTab: Hashable {
        case section(AppSection)
        case more
    }

    /// Su iPhone al massimo cinque schede: le ultime sezioni stanno in "Altro".
    private static let phoneSections: [AppSection] = [.tomorrow, .agenda, .homework, .grades]
    private static let moreSections = AppSection.allCases.filter { !phoneSections.contains($0) }

    @ViewBuilder private var content: some View {
        Group {
            if isCompact { phoneTabs } else { padTabs }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
    }

    /// iPad: tutte le sezioni, come barra laterale o schede in alto.
    private var padTabs: some View {
        @Bindable var state = state
        return TabView(selection: $state.section) {
            ForEach(AppSection.allCases) { section in
                Tab(value: section) {
                    stack(refreshable: section != .tomorrow) { SectionView(section: section) }
                } label: { section.label(focus: state.focusDay) }
                .badge(badge(for: section))
            }
        }
        .tabViewStyle(.sidebarAdaptable)
    }

    private var phoneTabs: some View {
        TabView(selection: $phoneTab) {
            ForEach(Self.phoneSections) { section in
                Tab(value: PhoneTab.section(section)) {
                    stack(refreshable: section != .tomorrow) { SectionView(section: section) }
                } label: { section.label(focus: state.focusDay) }
                .badge(badge(for: section))
            }
            Tab("Altro", systemImage: "ellipsis", value: PhoneTab.more) {
                NavigationStack(path: $morePath) {
                    List {
                        ForEach(Self.moreSections) { section in
                            NavigationLink(value: section) {
                                section.label
                            }
                            .badge(badge(for: section))
                        }
                        Section {
                            Button { showSettings = true } label: {
                                SettingsLabel()
                            }
                        }
                    }
                    .navigationTitle("Altro")
                    .navigationDestination(for: AppSection.self) { section in
                        SectionView(section: section)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    }
                }
                .refreshable { await state.refresh() }
            }
            .badge(Self.moreSections.reduce(0) { $0 + badge(for: $1) } + (updates?.available != nil ? 1 : 0))
        }
        // Le scorciatoie (es. i riquadri di "Domani") cambiano `state.section`: si apre la scheda giusta.
        .onChange(of: state.section, initial: true) { _, section in
            if Self.phoneSections.contains(section) {
                phoneTab = .section(section)
            } else {
                phoneTab = .more
                morePath = [section]
            }
        }
        .onChange(of: phoneTab) { _, tab in
            if case .section(let section) = tab { state.section = section }
        }
    }

    /// Su Oggi il trascinamento verso il basso apre il menu a tendina, quindi niente `.refreshable`.
    private func stack(refreshable: Bool = true, @ViewBuilder _ content: () -> some View) -> some View {
        NavigationStack {
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showSettings = true } label: { SettingsLabel() }
                    }
                }
        }
        .refreshable(isEnabled: refreshable) { await state.refresh() }
    }
    #endif

    private func badge(for section: AppSection) -> Int {
        switch section {
        case .homework:
            return state.tasks(dueOn: state.nextSchoolDay).filter { !state.isDone($0) }.count + state.missingTasks.count
        #if os(macOS)
        case .tomorrow:
            return state.items(on: state.shownDay).filter { $0.category == .test }.count
        #endif
        case .notes:
            return state.unreadNotes
        case .noticeboard:
            return state.snapshot.notices.filter { !$0.isRead || state.needsConfirmation($0) }.count
        default:
            return 0
        }
    }
}

struct SectionView: View {
    let section: AppSection

    var body: some View {
        switch section {
        case .tomorrow: TomorrowView()
        case .agenda: AgendaView()
        case .homework: HomeworkView()
        case .grades: GradesView()
        case .absences: AbsencesView()
        case .notes: NotesView()
        case .documents: DocumentsView()
        case .noticeboard: NoticeboardView()
        }
    }
}

#if os(macOS)
private extension Binding where Value == AppSection? {
    /// `List(selection:)` vuole un Optional.
    init(_ source: Binding<AppSection>) {
        self.init(get: { source.wrappedValue }, set: { if let v = $0 { source.wrappedValue = v } })
    }
}

struct SidebarFooter: View {
    @Environment(AppState.self) var state

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let report = state.lastSyncReport {
                chalkLabel(report.summary, "calendar.badge.checkmark")
                    .foregroundStyle(.secondary)
            } else if state.calendarError != nil {
                chalkLabel("Calendario non sincronizzato", "calendar.badge.exclamationmark")
                    .foregroundStyle(Palette.warning)
            }
            if let updated = state.snapshot.updatedAt {
                Text("Aggiornato \(updated.formatted(.relative(presentation: .named).locale(Fmt.locale)))")
                    .foregroundStyle(Palette.tertiary)
            }
        }
        .font(.caption)
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}
#endif

#if os(iOS)
private extension View {
    @ViewBuilder func refreshable(isEnabled: Bool, action: @escaping @Sendable () async -> Void) -> some View {
        if isEnabled { refreshable(action: action) } else { self }
    }
}
#endif

struct ErrorBanner: View {
    let message: String
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            chalkIcon("exclamationmark.triangle.fill").foregroundStyle(Palette.warning)
            Text(message).font(.callout)
            chalkButton("Chiudi", "xmark", action: dismiss)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .chalkGlassCapsule()
    }
}

#if DEBUG && !os(Android)
#Preview("App") {
    RootView().previewEnvironment()
}
#endif
