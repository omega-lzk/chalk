import ClasseVivaKit
import SkipWeb
import SwiftUI

/// Pagina di login vera di ClasseViva dentro l'app, per l'accesso con CIE. Quando il sito ha aperto la sessione
/// si consegnano solo i cookie di spaggiari.eu (come su iPhone), mai credenziali.
struct AndroidCIELoginView: View {
    let url: URL
    let onSession: ([WebSessionCookie]) -> Void

    @State var configuration = WebEngineConfiguration()
    @State var navigator: WebViewNavigator
    @State var state = WebViewState()
    @State var delivered = false
    @Environment(\.openURL) var openURL

    init(url: URL, onSession: @escaping ([WebSessionCookie]) -> Void) {
        self.url = url
        self.onSession = onSession
        _navigator = State(initialValue: WebViewNavigator())
    }

    var body: some View {
        WebView(configuration: configuration, navigator: navigator, state: $state,
                onNavigationFinished: { Task { await checkSession() } },
                shouldOverrideUrlLoading: { link, _ in
                    // Link che aprono un'altra app (es. CIE ID): li apre il sistema.
                    guard let scheme = link.scheme?.lowercased(), !["http", "https", "about", "blob", "data"].contains(scheme) else { return false }
                    openURL(link)
                    return true
                })
            // I vecchi WebView non hanno profili temporanei: si parte da cookie vuoti e si ripuliscono alla fine.
            .task {
                await navigator.clearCookies()
                navigator.load(url: url)
            }
    }

    /// Arrivati in una pagina di ClasseViva che non è il login: la sessione dovrebbe esserci.
    private func checkSession() async {
        guard !delivered, let page = state.url, page.host?.hasSuffix("spaggiari.eu") == true else { return }
        let path = page.path.lowercased()
        guard !path.contains("login"), !path.contains("auth") else { return }
        let cookies = await navigator.cookies(for: page)
        guard cookies.contains(where: { $0.name == "PHPSESSID" }) else { return }
        delivered = true
        let session = cookies.map {
            WebSessionCookie(name: $0.name, value: $0.value, domain: $0.domain ?? "web.spaggiari.eu", path: $0.path ?? "/")
        }
        await navigator.clearCookies()
        onSession(session)
    }
}
