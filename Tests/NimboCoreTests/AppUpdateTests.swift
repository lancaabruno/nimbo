import Foundation
import Testing
@testable import NimboCore

@Suite("Atualizações")
struct AppUpdateTests {
    private func release(tag: String, draft: Bool = false, prerelease: Bool = false,
                         asset: String = "Nimbo.zip") throws -> GitHubRelease {
        let json = """
        {"tag_name": "\(tag)", "name": "Nimbo", "body": "  Novidades  ",
         "html_url": "https://github.com/lancaabruno/nimbo/releases/tag/\(tag)",
         "draft": \(draft), "prerelease": \(prerelease), "published_at": "2026-12-09T17:00:00Z",
         "assets": [{"id": 7, "name": "\(asset)", "size": 1500000,
                     "url": "https://api.github.com/repos/lancaabruno/nimbo/releases/assets/7"}]}
        """
        return try GitHubRelease.decode(Data(json.utf8))
    }

    @Test("Lê versões com e sem v")
    func parses() {
        #expect(AppVersion("v0.4.0")?.description == "0.4.0")
        #expect(AppVersion("1.2")?.description == "1.2")
        #expect(AppVersion("1.2.3-beta")?.description == "1.2.3")
        #expect(AppVersion("dev") == nil)
        #expect(AppVersion("1..2") == nil)
    }

    @Test("Compara número a número, não como texto")
    func compares() throws {
        let v = { (s: String) in AppVersion(s)! }
        #expect(v("0.10.0") > v("0.9.9"))
        #expect(v("1.0") == v("1.0.0"))
        #expect(v("0.3.0") < v("0.3.1"))
        #expect(!(v("0.4.0") < v("0.4.0")))
    }

    @Test("Oferece só release mais nova, publicada e com o ZIP")
    func offers() throws {
        let current = AppVersion("0.3.0")!
        let offer = try #require(UpdateOffer.evaluate(release(tag: "v0.4.0"), current: current))
        #expect(offer.version.description == "0.4.0")
        #expect(offer.assetURL.absoluteString.hasSuffix("/assets/7"))
        #expect(offer.notes == "Novidades")
        #expect(UpdateOffer.evaluate(try release(tag: "v0.3.0"), current: current) == nil)
        #expect(UpdateOffer.evaluate(try release(tag: "v0.2.9"), current: current) == nil)
        #expect(UpdateOffer.evaluate(try release(tag: "v0.4.0", draft: true), current: current) == nil)
        #expect(UpdateOffer.evaluate(try release(tag: "v0.4.0", prerelease: true), current: current) == nil)
        #expect(UpdateOffer.evaluate(try release(tag: "v0.4.0", asset: "Outro.zip"), current: current) == nil)
    }
}
