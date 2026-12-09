import Foundation
import Testing
@testable import NimboCore

struct UpdateCheckTests {
    let main = String(repeating: "a", count: 40)
    let local = String(repeating: "b", count: 40)

    @Test func parsesLatestMainRun() throws {
        let json = #"""
        {"total_count":40,"workflow_runs":[{"id":48328789275,
         "head_sha":"2cd03956e84e42ed585f3fb86f66842a37c81fa2",
         "display_title":"Merge pull request #10","created_at":"2026-12-09T14:50:29Z"}]}
        """#
        let build = try #require(try UpdateCheck.parseLatestRun(Data(json.utf8)))
        #expect(build.runID == 48328789275)
        #expect(build.shortCommit == "2cd0395")
        #expect(build.title == "Merge pull request #10")
        #expect(build.date != nil)
    }

    @Test func noRunsOrBadCommitMeansNoBuild() throws {
        #expect(try UpdateCheck.parseLatestRun(Data(#"{"workflow_runs":[]}"#.utf8)) == nil)
        let bad = #"{"workflow_runs":[{"id":1,"head_sha":"../../etc"}]}"#
        #expect(try UpdateCheck.parseLatestRun(Data(bad.utf8)) == nil)
    }

    @Test func comparesInstalledWithMain() throws {
        func status(_ value: String, ahead: Int = 0, behind: Int = 0) throws -> UpdateCheck.Status {
            try UpdateCheck.parseCompare(Data(#"{"status":"\#(value)","ahead_by":\#(ahead),"behind_by":\#(behind)}"#.utf8))
        }
        #expect(try status("identical") == .upToDate)
        #expect(try status("ahead", ahead: 6) == .available(commits: 6))
        #expect(try status("behind", behind: 2) == .localChanges(missing: 0))
        #expect(try status("diverged", ahead: 3, behind: 1) == .localChanges(missing: 3))
    }

    @Test func quickStatusBeforeAskingGitHub() {
        let build = UpdateCheck.Build(runID: 1, commit: main)
        #expect(UpdateCheck.status(installed: main.uppercased(), latest: build) == .upToDate)
        #expect(UpdateCheck.status(installed: nil, latest: build) == .unknown)
        #expect(UpdateCheck.status(installed: "dev", latest: build) == .unknown)
        #expect(UpdateCheck.status(installed: local, latest: build) == nil)
    }

    @Test func apiPathsStayOnTheRepository() {
        #expect(UpdateCheck.latestRunPath.hasPrefix("repos/lancaabruno/nimbo/actions/workflows/build.yml/runs?"))
        #expect(UpdateCheck.latestRunPath.contains("branch=main"))
        #expect(UpdateCheck.latestRunPath.contains("event=push"))
        #expect(UpdateCheck.comparePath(installed: local, latest: main) == "repos/lancaabruno/nimbo/compare/\(local)...\(main)")
    }
}
