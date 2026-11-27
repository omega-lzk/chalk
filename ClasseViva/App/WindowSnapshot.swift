#if os(macOS)
import AppKit
import SwiftUI

/// Screenshot della CI sul Mac: i runner di GitHub non concedono a `screencapture` di vedere le finestre,
/// quindi è l'app a salvare la propria. Solo in demo, con `-snapshot <nome.png>`: dopo qualche secondo
/// scrive la finestra in Library/Caches del proprio contenitore e si chiude.
enum WindowSnapshot {
    @MainActor static func scheduleIfRequested() {
        let args = ProcessInfo.processInfo.arguments
        guard AppState.launchedInDemo, let index = args.firstIndex(of: "-snapshot"), index + 1 < args.count else { return }
        let url = URL.cachesDirectory.appending(path: args[index + 1])
        // `-dark`: screenshot in modalità scura, il tema principale.
        if args.contains("-dark") { NSApp.appearance = NSAppearance(named: .darkAqua) }
        Task { @MainActor in
            defer { NSApp.terminate(nil) }
            NSApp.activate()
            try? await Task.sleep(for: .seconds(2))
            // Sul runner SwiftUI a volte non apre la finestra (app lanciata senza sessione attiva):
            // in quel caso se ne crea una con la stessa interfaccia e i dati demo.
            var window = NSApp.windows.first { $0.isVisible && $0.contentView != nil && $0.frame.width > 300 }
            if window == nil {
                print("snapshot: nessuna finestra SwiftUI, ne creo una")
                window = makeWindow()
            }
            try? await Task.sleep(for: .seconds(4))
            guard let window, let view = window.contentView?.superview ?? window.contentView,
                  let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
                print("snapshot: finestra non disponibile")
                return
            }
            view.cacheDisplay(in: view.bounds, to: rep)
            do {
                guard let png = rep.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
                try png.write(to: url)
                print("snapshot: \(url.path) (\(Int(view.bounds.width))×\(Int(view.bounds.height)))")
            } catch {
                print("snapshot: scrittura fallita in \(url.path): \(error)")
            }
        }
    }

    @MainActor private static func makeWindow() -> NSWindow {
        let state = AppState(demo: true)
        state.loadDemo()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1180, height: 780),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = "ClasseViva"
        window.contentView = NSHostingView(rootView: RootView().environment(state).tint(Palette.event))
        window.center()
        window.makeKeyAndOrderFront(nil)
        return window
    }
}
#endif
