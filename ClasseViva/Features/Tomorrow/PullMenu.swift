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
    /// Durante questo trascinamento è arrivato un tocco del dito (non trackpad o mouse).
    @State private var hasTouch = false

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
                    if !isInteracting {
                        isInteracting = true
                        hasTouch = false
                        tracker.begin(pull: pull)
                    }
                } else if isInteracting {
                    finish()
                }
            }
            // Il DragGesture arriva solo con il dito: senza, lo scroll viene da trackpad o mouse (iPad)
            // e il menu non si attiva, così un trackpad non cambia giorno per sbaglio.
            .simultaneousGesture(
                DragGesture(minimumDistance: 8)
                    .onChanged { value in
                        hasTouch = true
                        horizontalOffset = value.translation.width
                        if isInteracting { tracker.update(pull: pull, horizontalOffset: horizontalOffset) }
                    }
                    .onEnded { _ in if isInteracting { finish() } }
            )
            .overlay(alignment: .top) {
                bar
                    .opacity(min(1, pull / PullMenuTracker.armThreshold))
                    .scaleEffect(0.8 + 0.2 * min(1, pull / PullMenuTracker.armThreshold), anchor: .top)
                    // Più in alto del titolo grande, che scende insieme alla pagina quando la si tira.
                    .offset(y: -44)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .sensoryFeedback(.selection, trigger: hasTouch ? tracker.highlighted : nil) { _, new in new != nil }
            .accessibilityAction(named: Text(centerTitle == "Oggi" ? "Mostra oggi" : "Mostra domani"), onSwitch)
            .accessibilityAction(named: Text("Aggiorna"), onReload)
    }

    private func finish() {
        isInteracting = false
        horizontalOffset = 0
        let item = tracker.release()
        guard hasTouch else { return }
        switch item {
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
        .padding(.top, 4)
        .animation(.snappy(duration: 0.2), value: tracker.highlighted)
    }

    private func item(_ item: PullMenuItem, symbol: String, title: String) -> some View {
        let isOn = hasTouch && tracker.highlighted == item
        return VStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.title3.weight(.medium))
                .frame(width: 48, height: 48)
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
