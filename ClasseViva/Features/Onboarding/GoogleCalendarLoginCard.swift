#if os(iOS)
import AuthenticationServices
import ClasseVivaKit
import SwiftUI

/// Accesso a Google per il Calendario (e per Classroom, se è tra le `features`): Client ID, guida e "Accedi con Google".
/// Come `ClassroomSetupCard` (condivisa con il Mac, che non si tocca), con in più il passo di Google Calendar API.
/// A login fatto mostra l'account collegato.
struct GoogleCalendarLoginCard: View {
    let features: Set<GoogleFeature>
    var onConnected: () -> Void = {}

    @Environment(AppState.self) private var state
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @AppStorage(Prefs.googleClientID) private var clientID = ""
    @AppStorage(Prefs.googleClientSecret) private var clientSecret = ""
    @State private var isConnecting = false
    @State private var error: String?
    @State private var showGuide = false

    var body: some View {
        Card(tint: Palette.event) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) {
                    Image(systemName: "calendar")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .background(Palette.event.gradient, in: .rect(cornerRadius: 14, style: .continuous))
                    Text(state.isGoogleCalendarConnected ? "Google Calendar" : "Collega Google Calendar")
                        .font(.title3.weight(.semibold))
                }

                if state.isGoogleCalendarConnected {
                    Label(connectedTitle, systemImage: "checkmark.circle.fill")
                        .font(.callout)
                        .foregroundStyle(Palette.positive)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    clientFields
                }

                if let message = error ?? state.googleError {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundStyle(Palette.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !state.isGoogleCalendarConnected {
                    Button {
                        Task { await connect() }
                    } label: {
                        if isConnecting { ProgressView().controlSize(.small) } else { Text("Accedi con Google") }
                    }
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)
                    .disabled(clientID.trimmingCharacters(in: .whitespaces).isEmpty || isConnecting)
                }
            }
        }
    }

    private var connectedTitle: String {
        guard let email = state.googleEmail else { return "Collegato" }
        return "Collegato come \(email)"
    }

    /// Il token è uno solo: con Classroom già collegato il Client ID non si cambia.
    private var clientFields: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Client ID di Google").font(.subheadline.weight(.medium))
            TextField("123456789-abc….apps.googleusercontent.com", text: $clientID)
                .textFieldStyle(.roundedBorder)
                .font(.body.monospaced())
                .plainTextEntry()
                .disabled(state.isClassroomConnected)
            SecureField("Client secret (solo se Google lo chiede)", text: $clientSecret)
                .textFieldStyle(.roundedBorder)
                .font(.body.monospaced())
                .disabled(state.isClassroomConnected)
            DisclosureGroup("Come ottenerlo (5 minuti, una volta sola)", isExpanded: $showGuide) {
                VStack(alignment: .leading, spacing: 6) {
                    step(1, "Apri console.cloud.google.com con un tuo account Google e crea un progetto.")
                    step(2, "In “API e servizi › Libreria” attiva **Google Classroom API**.")
                    step(3, "Nello stesso modo attiva anche **Google Calendar API**.")
                    step(4, "In “Schermata consenso OAuth” scegli *Esterno*, compila nome ed email, poi premi **Pubblica app** (non serve la verifica): in modalità “Test” Google scollega l'accesso ogni 7 giorni.")
                    step(5, "In “Credenziali › Crea credenziali › ID client OAuth” scegli tipo **iOS** e come Bundle ID scrivi `me.eurus.newreg`. Se usi un ID client di tipo *App desktop*, incolla anche il suo client secret.")
                    step(6, "Copia l'ID client qui sopra e premi **Accedi con Google**.")
                    Link("Apri Google Cloud Console", destination: URL(string: "https://console.cloud.google.com/apis/credentials")!)
                        .padding(.top, 4)
                }
                .padding(.top, 8)
            }
            .font(.callout)
        }
    }

    private func step(_ n: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(n)").font(.caption.weight(.bold)).foregroundStyle(.white)
                .frame(width: 18, height: 18)
                .background(Palette.event, in: .circle)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func connect() async {
        error = nil
        isConnecting = true
        defer { isConnecting = false }
        do {
            let request = try state.googleLoginRequest(features: features)
            let callback = try await webAuthenticationSession.authenticate(
                using: request.url,
                callbackURLScheme: request.callbackScheme,
                preferredBrowserSession: .shared)
            await state.finishGoogleLogin(callback: callback, request: request)
            if state.isGoogleCalendarConnected { onConnected() }
        } catch let authError as ASWebAuthenticationSessionError where authError.code == .canceledLogin {
            // L'utente ha chiuso la finestra: niente da segnalare.
        } catch {
            self.error = error.localizedDescription
        }
    }
}
#endif
