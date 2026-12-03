#if canImport(WebKit)
import ClasseVivaKit
import SwiftUI
import WebKit

/// Accesso con CIE per il libretto web: la pagina di login vera di ClasseViva dentro l'app.
/// Quando il sito ha aperto la sessione si tengono solo i suoi cookie (nel Portachiavi), mai credenziali.
struct CIELoginSheet: View {
    @Environment(AppState.self) var state
    @Environment(\.dismiss) var dismiss
    @State var isChecking = false
    @State var error: String?

    static let loginURL = URL(string: "https://web.spaggiari.eu/home/app/default/login.php")!

    var body: some View {
        NavigationStack {
            WebLoginView(url: Self.loginURL) { session in
                Task { await finish(session) }
            }
            .ignoresSafeArea(edges: .bottom)
            .overlay {
                if isChecking {
                    ProgressView()
                        .chalkControlSize(.large)
                        .padding(24)
                        .glassEffect(.regular, in: .rect(cornerRadius: 20))
                }
            }
            .chalkBottomInset {
                if let error {
                    chalkLabel(error, "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundStyle(Palette.negative)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.regularMaterial)
                }
            }
            .navigationTitle("Accedi con CIE")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 560, minHeight: 680)
        #endif
    }

    /// Il sito ha una sessione: la si prova sul libretto. Se risponde, fatto.
    private func finish(_ session: [WebSessionCookie]) async {
        guard !isChecking else { return }
        isChecking = true
        error = nil
        await state.useCIESession(session)
        isChecking = false
        if state.librettoConfig != nil {
            dismiss()
        } else {
            error = state.librettoError ?? "Accesso riuscito, ma il libretto web non risponde."
        }
    }
}

// MARK: - Pagina web

/// WKWebView con un archivio dati separato e non persistente: i cookie di questo login non si mescolano
/// con quelli di Safari e spariscono chiudendo la pagina (si conserva solo la sessione finale).
private struct WebLoginView {
    let url: URL
    let onSession: ([WebSessionCookie]) -> Void

    @MainActor
    static func makeWebView(url: URL, coordinator: Coordinator) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = coordinator
        webView.uiDelegate = coordinator
        webView.load(URLRequest(url: url))
        return webView
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        let onSession: ([WebSessionCookie]) -> Void
        private var delivered = false

        init(onSession: @escaping ([WebSessionCookie]) -> Void) { self.onSession = onSession }

        /// Arrivati in una pagina di ClasseViva che non è il login: la sessione dovrebbe esserci.
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard !delivered, let url = webView.url, url.host()?.hasSuffix("spaggiari.eu") == true else { return }
            let path = url.path().lowercased()
            guard !path.contains("login"), !path.contains("auth") else { return }
            let store = webView.configuration.websiteDataStore.httpCookieStore
            Task {
                let cookies = await store.allCookies()
                guard !delivered, let session = WebSessionCookie.session(from: cookies) else { return }
                delivered = true
                onSession(session)
            }
        }

        /// Link che aprono un'altra app (es. CIE ID): li apre il sistema.
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard let url = action.request.url, let scheme = url.scheme?.lowercased(),
                  !["http", "https", "about", "blob", "data"].contains(scheme) else { return .allow }
            #if os(iOS)
            await UIApplication.shared.open(url)
            #else
            NSWorkspace.shared.open(url)
            #endif
            return .cancel
        }

        /// Pagine aperte "in una nuova finestra": restano qui.
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if action.targetFrame == nil { webView.load(action.request) }
            return nil
        }
    }
}

#if os(iOS)
extension WebLoginView: UIViewRepresentable {
    func makeCoordinator() -> Coordinator { Coordinator(onSession: onSession) }
    func makeUIView(context: Context) -> WKWebView { Self.makeWebView(url: url, coordinator: context.coordinator) }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
#else
extension WebLoginView: NSViewRepresentable {
    func makeCoordinator() -> Coordinator { Coordinator(onSession: onSession) }
    func makeNSView(context: Context) -> WKWebView { Self.makeWebView(url: url, coordinator: context.coordinator) }
    func updateNSView(_ nsView: WKWebView, context: Context) {}
}
#endif
#else
import ClasseVivaKit
import SwiftUI

/// Accesso con CIE per il libretto web (Android): la pagina di login vera di ClasseViva in una WebView.
struct CIELoginSheet: View {
    @Environment(AppState.self) var state
    @Environment(\.dismiss) var dismiss
    @State var isChecking = false
    @State var error: String?

    static let loginURL = URL(string: "https://web.spaggiari.eu/home/app/default/login.php")!

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                AndroidCIELoginView(url: Self.loginURL) { session in
                    Task { await finish(session) }
                }
                if isChecking { ProgressView().padding(12) }
                if let error {
                    chalkLabel(error, "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundStyle(Palette.negative)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .navigationTitle("Accedi con CIE")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
            }
        }
    }

    /// Il sito ha una sessione: la si prova sul libretto. Se risponde, fatto.
    private func finish(_ session: [WebSessionCookie]) async {
        guard !isChecking else { return }
        isChecking = true
        error = nil
        await state.useCIESession(session)
        isChecking = false
        if state.librettoConfig != nil {
            dismiss()
        } else {
            error = state.librettoError ?? "Accesso riuscito, ma il libretto web non risponde."
        }
    }
}
#endif
