import Foundation
import Testing
@testable import ClasseVivaKit

@Suite("Aggiornamenti: il file giusto per piattaforma")
struct UpdateAssetTests {
    private func release(assets: [String]) -> Data {
        let list = assets.map { #"{"name":"\#($0)","browser_download_url":"https://example.org/\#($0)"}"# }.joined(separator: ",")
        return Data(#"{"tag_name":"b58","name":"Chalk 0.2.0","body":"Note","published_at":"2026-12-03T10:00:00Z","html_url":"https://example.org/release","assets":[\#(list)]}"#.utf8)
    }

    @Test func choosesAssetByPlatform() throws {
        let data = release(assets: ["Chalk.ipa", "Chalk.apk"])
        #expect(try UpdateChecker.latest(in: data)?.downloadURL.lastPathComponent == "Chalk.ipa")
        #expect(try UpdateChecker.latest(in: data, assetSuffix: ".apk")?.downloadURL.lastPathComponent == "Chalk.apk")
    }

    @Test func fallsBackToTheReleasePageWhenThePlatformFileIsMissing() throws {
        let data = release(assets: ["Chalk.ipa"])
        #expect(try UpdateChecker.latest(in: data, assetSuffix: ".apk")?.downloadURL.absoluteString == "https://example.org/release")
    }
}
