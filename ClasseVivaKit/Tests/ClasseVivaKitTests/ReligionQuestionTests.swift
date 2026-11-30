import Foundation
import Testing
@testable import ClasseVivaKit

@Suite("Domanda sulla religione")
struct ReligionQuestionTests {
    private func freshDefaults() -> UserDefaults {
        let name = "ReligionQuestionTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func cleanInstallAsksEvenIfAppWritesDefaultChoice() {
        let defaults = freshDefaults()
        // Primo avvio: l'app migra (chiave assente), poi scrive da sola il valore predefinito.
        ReligionQuestion.migrate(defaults)
        defaults.set("attends", forKey: ReligionQuestion.choiceKey)
        #expect(ReligionQuestion.needsAsking(defaults))
        // Avvio successivo senza aver risposto: la domanda c'è ancora.
        ReligionQuestion.migrate(defaults)
        #expect(ReligionQuestion.needsAsking(defaults))
        // Dopo la risposta non compare più.
        ReligionQuestion.markAsked(defaults)
        #expect(!ReligionQuestion.needsAsking(defaults))
    }

    @Test func existingInstallWithSavedChoiceIsNotAsked() {
        let defaults = freshDefaults()
        defaults.set("leaves", forKey: ReligionQuestion.choiceKey)
        ReligionQuestion.migrate(defaults)
        #expect(!ReligionQuestion.needsAsking(defaults))
        #expect(defaults.string(forKey: ReligionQuestion.choiceKey) == "leaves")
    }
}
