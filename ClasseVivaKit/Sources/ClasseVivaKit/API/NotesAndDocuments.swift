import Foundation

// MARK: - Note disciplinari

/// Una nota del registro: annotazione del docente, nota disciplinare, richiamo o sanzione.
public struct DisciplinaryNote: Codable, Sendable, Hashable, Identifiable {
    public let evtId: Int
    public let evtDate: String?
    public var evtText: String?
    public let authorName: String?
    public var readStatus: Bool?
    public let warningType: String?
    /// Chiave del gruppo nella risposta di ClasseViva (NTTE, NTCL, NTWN, NTST): non è nel singolo elemento.
    public var category: String?

    public var id: Int { evtId }
    public var date: Date? { CVDate.day(evtDate) ?? CVDate.dateTime(evtDate) }
    public var isRead: Bool { readStatus ?? false }
    public var text: String { evtText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }
    public var teacherName: String? { authorName?.nonEmpty?.localizedCapitalized }

    public enum Kind: String, Sendable, CaseIterable {
        case teacher = "NTTE", disciplinary = "NTCL", warning = "NTWN", sanction = "NTST"
    }

    public var kind: Kind? { category.flatMap(Kind.init(rawValue:)) }
}

struct NoteReadEnvelope: Decodable {
    let event: DisciplinaryNote?
}

// MARK: - Documenti e pagelle

/// Un documento scaricabile dall'app (di solito la pagella): si apre con il suo `hash`.
public struct SchoolDocument: Codable, Sendable, Hashable, Identifiable {
    public let hash: String
    public let desc: String?
    public var id: String { hash }
    public var title: String { desc?.nonEmpty ?? "Documento" }
}

/// Esito dello scrutinio pubblicato sul sito: si apre nel browser (serve l'accesso a ClasseViva web).
public struct SchoolReport: Codable, Sendable, Hashable, Identifiable {
    public let desc: String?
    public let confirmLink: String?
    public let viewLink: String?
    public var id: String { (viewLink ?? "") + (desc ?? "") }
    public var title: String { desc?.nonEmpty ?? "Scrutinio" }
    public var url: URL? { viewLink.flatMap(URL.init(string:)) }
}

struct DocumentsEnvelope: Decodable {
    let documents: [SchoolDocument]?
    let schoolReports: [SchoolReport]?
}

extension ClasseVivaClient {
    /// Tutte le note, con la categoria presa dal gruppo. Gruppi sconosciuti o malformati si saltano.
    public func notes() async throws -> [DisciplinaryNote] {
        let data = try await rawStudentData("notes/all")
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        var result: [DisciplinaryNote] = []
        for (key, value) in object {
            guard let list = value as? [Any], let json = try? JSONSerialization.data(withJSONObject: list),
                  var notes = try? JSONDecoder().decode([DisciplinaryNote].self, from: json) else { continue }
            for index in notes.indices { notes[index].category = key }
            result += notes
        }
        return result.sorted { ($0.evtDate ?? "") > ($1.evtDate ?? "") }
    }

    /// Apre la nota sul registro (risulta letta) e ne restituisce il testo, se il server lo manda.
    public func read(_ note: DisciplinaryNote) async throws -> String? {
        guard let category = note.category else { return nil }
        let data = try await rawStudentData("notes/\(category)/read/\(note.evtId)", method: "POST")
        return (try? JSONDecoder().decode(NoteReadEnvelope.self, from: data))?.event?.evtText?.nonEmpty
    }

    public func documents() async throws -> (documents: [SchoolDocument], reports: [SchoolReport]) {
        let data = try await rawStudentData("documents", method: "POST")
        let envelope = try JSONDecoder().decode(DocumentsEnvelope.self, from: data)
        return (envelope.documents ?? [], envelope.schoolReports ?? [])
    }

    /// Il file del documento (di solito un PDF).
    public func file(of document: SchoolDocument) async throws -> Data {
        _ = try? await rawStudentData("documents/check/\(document.hash)", method: "POST")
        return try await rawStudentData("documents/read/\(document.hash)", method: "POST")
    }
}
