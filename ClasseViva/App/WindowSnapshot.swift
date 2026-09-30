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
            defer { NSApp.terminate(nil) }
            let windows = NSApp.windows.filter { $0.isVisible && $0.contentView != nil }
            guard let window = windows.max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }),
                  let view = window.contentView?.superview ?? window.contentView,
                  let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
                print("snapshot: nessuna finestra (\(NSApp.windows.count) in totale)")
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
}
#endif
