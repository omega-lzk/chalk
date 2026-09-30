#if os(macOS)
import AppKit

/// Screenshot della CI sul Mac: i runner di GitHub non concedono a `screencapture` di vedere le finestre,
/// quindi è l'app a salvare la propria. Solo in demo, con `-snapshot <nome.png>`: dopo qualche secondo
/// scrive la finestra in Library/Caches del proprio contenitore e si chiude.
enum WindowSnapshot {
    @MainActor static func scheduleIfRequested() {
        let args = ProcessInfo.processInfo.arguments
        guard AppState.launchedInDemo, let index = args.firstIndex(of: "-snapshot"), index + 1 < args.count else { return }
        let url = URL.cachesDirectory.appending(path: args[index + 1])
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(5))
            if let window = NSApp.windows.first(where: { $0.isVisible && $0.contentView != nil }),
               let view = window.contentView?.superview ?? window.contentView,
               let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: url)
            }
            NSApp.terminate(nil)
        }
    }
}
#endif
