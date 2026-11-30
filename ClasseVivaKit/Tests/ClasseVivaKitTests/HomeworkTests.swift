import Foundation
import Testing
@testable import ClasseVivaKit

@Suite("Compiti assegnati")
struct HomeworkTests {
    // Dati inventati, nel formato di `homeworks`.
    let json = #"""
    {"items":[
      {"evtId":1,"evtCode":"NEWDC","assignmentDate":"2026-11-26","assignmentTime":null,"expiryDate":"2026-12-01",
       "expiryTime":null,"homeworkDesc":"ricerca su IPv6","homeworkDone":false,"subjectDesc":"SISTEMI E RETI",
       "teacherName":"ROSSI MARIA","newMessages":true,"studentFiles":[]},
      {"evtId":2,"expiryDate":null,"homeworkDesc":"senza data","subjectDesc":"STORIA"}
    ]}
    """#

    @Test func becomesHomeworkAgendaEvent() throws {
        let items = try JSONDecoder().decode(HomeworksEnvelope.self, from: Data(json.utf8)).items
        let events = items.compactMap(\.agendaEvent)
        #expect(events.count == 1) // senza data di scadenza non si mostra
        let event = try #require(events.first)
        #expect(event.category == .homework)
        #expect(event.begin == CVDate.day("2026-12-01"))
        #expect(!event.hasTime)
        #expect(event.text == "ricerca su IPv6")
        #expect(event.teacherName == "Rossi Maria")
        #expect(SubjectResolver(timetable: nil, lessons: []).subject(for: event) == "Sistemi e reti")
    }
}
