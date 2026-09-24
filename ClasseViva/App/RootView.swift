import ClasseVivaKit
import SwiftUI

struct RootView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Group {
            switch state.phase {
            case .launching:
                ProgressView().controlSize(.large)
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
    }
}

struct MainView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        NavigationSplitView {
            List(selection: Binding($state.section)) {
                Section {
                    ForEach(AppSection.allCases) { section in
                        Label(section.title, systemImage: section.symbol)
                            .badge(badge(for: section))
                            .tag(section)
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 280)
            .safeAreaInset(edge: .bottom) { SidebarFooter() }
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
                            ProgressView().controlSize(.small)
                        } else {
                            Label("Aggiorna", systemImage: "arrow.clockwise")
                        }
                    }
                    .help("Aggiorna da ClasseViva e sincronizza il Calendario (⌘R)")
                }
            }
        }
        .overlay(alignment: .bottom) {
            if let error = state.lastError {
                ErrorBanner(message: error) { state.lastError = nil }
                    .padding(20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.smooth, value: state.lastError)
    }

    @ViewBuilder private var detail: some View {
        switch state.section {
        case .tomorrow: TomorrowView()
        case .agenda: AgendaView()
        case .homework: HomeworkView()
        case .grades: GradesView()
        case .absences: AbsencesView()
        case .noticeboard: NoticeboardView()
        }
    }

    private func badge(for section: AppSection) -> Int {
        switch section {
        case .homework:
            return state.tasks(dueOn: state.nextSchoolDay).filter { !state.isDone($0) }.count + state.missingTasks.count
        case .tomorrow:
            return state.items(on: state.nextSchoolDay).filter { $0.category == .test }.count
        case .noticeboard:
            return state.snapshot.notices.filter { !$0.isRead }.count
        default:
            return 0
        }
    }
}

private extension Binding where Value == AppSection? {
    /// `List(selection:)` vuole un Optional.
    init(_ source: Binding<AppSection>) {
        self.init(get: { source.wrappedValue }, set: { if let v = $0 { source.wrappedValue = v } })
    }
}

private struct SidebarFooter: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let report = state.lastSyncReport {
                Label(report.summary, systemImage: "calendar.badge.checkmark")
                    .foregroundStyle(.secondary)
            } else if state.calendarError != nil {
                Label("Calendario non sincronizzato", systemImage: "calendar.badge.exclamationmark")
                    .foregroundStyle(.orange)
            }
            if let updated = state.snapshot.updatedAt {
                Text("Aggiornato \(updated.formatted(.relative(presentation: .named).locale(Fmt.locale)))")
                    .foregroundStyle(.tertiary)
            }
        }
        .font(.caption)
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

private struct ErrorBanner: View {
    let message: String
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text(message).font(.callout)
            Button("Chiudi", systemImage: "xmark", action: dismiss)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .glassEffect(.regular, in: .capsule)
    }
}
