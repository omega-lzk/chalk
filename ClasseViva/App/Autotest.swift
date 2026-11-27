import ClasseVivaKit
import Foundation

/// Controlla da un thread a parte che il thread principale risponda: ogni volta che resta bloccato
/// più di `threshold` lo annota, con il passo dell'autotest in corso.
final class HangMonitor: @unchecked Sendable {
    struct Hang { let milliseconds: Int; let step: String }

    private let lock = NSLock()
    private var hangs: [Hang] = []
    private var step = "avvio"
    private var running = true
    private let threshold: TimeInterval = 0.25

    func start() {
        let thread = Thread { [self] in
            while isRunning {
                let sent = Date.now
                let answered = DispatchSemaphore(value: 0)
                DispatchQueue.main.async { answered.signal() }
                answered.wait()
                let blocked = Date.now.timeIntervalSince(sent)
                if blocked > threshold { record(Hang(milliseconds: Int(blocked * 1000), step: currentStep)) }
                Thread.sleep(forTimeInterval: 0.05)
            }
        }
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    func enter(_ step: String) { lock.withLock { self.step = step } }
    func stop() { lock.withLock { running = false } }
    var all: [Hang] { lock.withLock { hangs } }

    private var isRunning: Bool { lock.withLock { running } }
    private var currentStep: String { lock.withLock { step } }
    private func record(_ hang: Hang) { lock.withLock { hangs.append(hang) } }
}

/// Autotest della CI (`-autotest` sul simulatore): percorso completo come al primo accesso, con dati di
/// un anno intero, salvataggio e sincronizzazione del Calendario veri. Stampa il resoconto e chiude l'app:
/// codice 1 se l'interfaccia si è bloccata più di un secondo. Il simulatore della CI gira su Mac virtuali
/// senza accelerazione grafica: il primo disegno di una schermata costa lì molto più che su un iPhone,
/// quindi i rallentamenti tra 250 ms e 1 s vengono riportati ma non fanno fallire la build.
@MainActor
enum Autotest {
    static let limitMilliseconds = 1000

    static func run(_ state: AppState) async {
        let monitor = HangMonitor()
        monitor.start()
        func step(_ name: String, seconds: Double = 2) async {
            monitor.enter(name)
            log("passo: \(name)")
            try? await Task.sleep(for: .seconds(seconds))
        }

        await step("schermata Calendario")
        monitor.enter("sincronizzazione Calendario")
        await state.finishCalendarOnboarding(enableSync: true)
        log("calendario: \(state.lastSyncReport?.summary ?? state.calendarError ?? "non sincronizzato")")
        await step("dopo la sincronizzazione")

        monitor.enter("salvataggio")
        state.saveSnapshot()
        await step("dopo il salvataggio", seconds: 1)

        for section in AppSection.allCases {
            state.section = section
            await step("sezione \(section.title)", seconds: 2.5)
        }

        // Il cambio Oggi ↔ Domani del menu a tendina (su Mac non cambia niente).
        state.section = .tomorrow
        state.toggleFocusDay()
        await step("prima pagina: \(state.focusTitle)")
        state.toggleFocusDay()
        await step("prima pagina: \(state.focusTitle)")

        monitor.enter("libretto web")
        await state.loadLibretto()
        state.section = .absences
        await step("Assenze con libretto")

        monitor.enter("seconda sincronizzazione")
        await state.syncCalendar()
        await step("fine", seconds: 1)

        monitor.stop()
        let hangs = monitor.all
        let worst = hangs.map(\.milliseconds).max() ?? 0
        for hang in hangs { log("BLOCCO \(hang.milliseconds) ms durante: \(hang.step)") }
        let ok = worst <= limitMilliseconds
        log("AUTOTEST \(ok ? "OK" : "FALLITO"): blocco massimo \(worst) ms (limite \(limitMilliseconds) ms), \(hangs.count) blocchi oltre 250 ms")
        log("AUTOTEST FINE")
        exit(ok ? 0 : 1)
    }

    private static func log(_ text: String) {
        FileHandle.standardOutput.write(Data((text + "\n").utf8))
    }
}
