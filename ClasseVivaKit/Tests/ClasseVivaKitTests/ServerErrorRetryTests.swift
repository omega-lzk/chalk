import Foundation
import Synchronization
import Testing
@testable import ClasseVivaKit

/// Il server a volte risponde 500 a una richiesta a caso: le letture si ripetono, le scritture no.
@Suite(.serialized) struct ServerErrorRetryTests {
    private func client(_ statuses: [Int], retries: Int = 2) async throws -> ClasseVivaClient {
        StubProtocol.start(statuses)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubProtocol.self]
        let client = ClasseVivaClient(urlSession: URLSession(configuration: configuration),
                                      retryDelays: Array(repeating: .milliseconds(1), count: retries))
        let session = try JSONDecoder().decode(Session.self, from: Data(StubProtocol.login.utf8))
        await client.restore(credentials: Credentials(uid: "S1234567X", password: "finta"), session: session)
        return client
    }

    @Test func readIsRepeatedAfterTemporaryError() async throws {
        let client = try await client([500, 503, 200])
        #expect(try await client.grades().isEmpty)
        #expect(StubProtocol.count == 3)
    }

    @Test func readGivesUpAfterLastRetry() async throws {
        let client = try await client([500, 500, 500, 200])
        await #expect(throws: ClasseVivaError.http(status: 500, message: nil)) { try await client.grades() }
        #expect(StubProtocol.count == 3)
    }

    @Test func noRetryByDefaultNorOnOtherErrors() async throws {
        let plain = try await client([500, 200], retries: 0)
        await #expect(throws: ClasseVivaError.self) { try await plain.grades() }
        #expect(StubProtocol.count == 1)
        let refused = try await client([403, 200])
        await #expect(throws: ClasseVivaError.self) { try await refused.grades() }
        #expect(StubProtocol.count == 1)
    }

    @Test func writeIsNeverRepeated() async throws {
        let client = try await client([500, 200])
        await #expect(throws: ClasseVivaError.self) { try await client.rawStudentData("documents", method: "POST") }
        #expect(StubProtocol.count == 1)
    }

    @Test func expiredTokenAndTemporaryErrorTogether() async throws {
        // 401, nuovo login, 500, poi la risposta buona.
        let client = try await client([401, 200, 500, 200])
        #expect(try await client.grades().isEmpty)
        #expect(StubProtocol.count == 4)
    }
}

/// Risponde con gli stati dati, in ordine; il login riceve una sessione finta, il resto un elenco di voti vuoto.
private final class StubProtocol: URLProtocol {
    static let login = #"{"ident":"S1234567X","token":"finto","firstName":"Nome","lastName":"Finto","expire":"2099-01-01T00:00:00+01:00"}"#
    private static let state = Mutex<(statuses: [Int], count: Int)>(([], 0))

    static func start(_ statuses: [Int]) { state.withLock { $0 = (statuses, 0) } }
    static var count: Int { state.withLock { $0.count } }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let status = Self.state.withLock { state in
            state.count += 1
            return state.statuses.isEmpty ? 200 : state.statuses.removeFirst()
        }
        let url = request.url!
        let body = switch status {
        case 200: url.path.hasSuffix("auth/login") ? Self.login : #"{"grades":[]}"#
        default: "{}"
        }
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}
