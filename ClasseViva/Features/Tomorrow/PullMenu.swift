#if os(iOS)
import ClasseVivaKit
import SwiftUI

extension View {
    /// Tirando giù la pagina dalla cima compare la barra ↻ · giorno · ↻, come in Chrome per iOS:
    /// rilasciando al centro si cambia giorno, spostandosi a sinistra o a destra si ricarica.
    func pullMenu(centerTitle: String, centerSymbol: String,
                  onSwitch: @escaping () -> Void, onReload: @escaping () -> Void) -> some View {
        modifier(PullMenuModifier(centerTitle: centerTitle, centerSymbol: centerSymbol,
                                  onSwitch: onSwitch, onReload: onReload))
    }
}

private struct PullMenuModifier: ViewModifier {
    let centerTitle: String
    let centerSymbol: String
    let onSwitch: () -> Void
    let onReload: () -> Void

    @State private var tracker = PullMenuTracker()
    /// Quanto la pagina è tirata oltre la cima, anche durante il rimbalzo (per far sparire la barra).
    @State private var pull: Double = 0
    @State private var horizontalOffset: Double = 0
    /// Il dito è sulla pagina: solo in questo caso il tracker segue il trascinamento.
    @State private var isInteracting = false

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Double.self) { geometry in
                max(0, -(geometry.contentOffset.y + geometry.contentInsets.top))
            } action: { _, newPull in
                pull = newPull
                if isInteracting { tracker.update(pull: newPull, horizontalOffset: horizontalOffset) }
            }
            // La fine del trascinamento si legge dalla fase dello scroll: il DragGesture può essere
            // annullato quando lo ScrollView prende il controllo, e allora `onEnded` non arriva.
            .onScrollPhaseChange { _, phase in
                if phase == .interacting {
                    isInteracting = true
                } else if isInteracting {
                    finish()
                }
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 8)
                    .onChanged { value in
                        horizontalOffset = value.translation.width
                        if isInteracting { tracker.update(pull: pull, horizontalOffset: horizontalOffset) }
                    }
                    .onEnded { _ in if isInteracting { finish() } }
            )
            .overlay(alignment: .top) {
                bar
                    .opacity(min(1, pull / PullMenuTracker.armThreshold))
                    .scaleEffect(0.8 + 0.2 * min(1, pull / PullMenuTracker.armThreshold), anchor: .top)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .sensoryFeedback(.selection, trigger: tracker.highlighted) { _, new in new != nil }
            .accessibilityAction(named: Text(centerTitle == "Oggi" ? "Mostra oggi" : "Mostra domani"), onSwitch)
            .accessibilityAction(named: Text("Aggiorna"), onReload)
    }

    private func finish() {
        isInteracting = false
        horizontalOffset = 0
        switch tracker.release() {
        case .switchDay: onSwitch()
        case .reloadLeft, .reloadRight: onReload()
        case nil: break
        }
    }

    private var bar: some View {
        HStack(spacing: 0) {
            item(.reloadLeft, symbol: "arrow.clockwise", title: "Aggiorna")
            item(.switchDay, symbol: centerSymbol, title: centerTitle)
            item(.reloadRight, symbol: "arrow.clockwise", title: "Aggiorna")
        }
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
        .animation(.snappy(duration: 0.2), value: tracker.highlighted)
    }

    private func item(_ item: PullMenuItem, symbol: String, title: String) -> some View {
        let isOn = tracker.highlighted == item
        return VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.title2.weight(.medium))
                .frame(width: 56, height: 56)
                .glassEffect(isOn ? .regular : .identity, in: .circle)
            // Come in Chrome il nome si vede sotto il bottone evidenziato; il centro lo mostra sempre.
            Text(title)
                .font(.footnote)
                .opacity(isOn || item == .switchDay ? 1 : 0)
        }
        .foregroundStyle(isOn ? .primary : .secondary)
        .frame(maxWidth: .infinity)
    }
}
#endif
