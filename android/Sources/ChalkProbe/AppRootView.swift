import ClasseVivaKit
import SwiftUI

/// La vista radice dell'app Android: `RootView` dell'app, condivisa con iOS e Mac. Per ora sempre in modalità demo
/// (dati inventati); l'accesso vero arriva con le prove sul campo.
struct AppRootView: View {
    @State var state: AppState

    init() {
        let demo = AppState(demo: true)
        demo.loadDemo()
        _state = State(initialValue: demo)
    }

    var body: some View {
        RootView()
            .environment(state)
            // Tema scuro prima del chiaro (regola del progetto): per ora solo scuro, perché le varianti chiare dei colori mancano.
            .preferredColorScheme(.dark)
    }
}
