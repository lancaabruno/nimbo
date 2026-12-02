import Foundation
import Testing
@testable import NimboCore

struct FocusSessionTests {
    let start = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func pausesAndResumesWithoutLosingTime() {
        var session = FocusSession(minutes: 25)
        session.start(at: start)
        session.pause(at: start.addingTimeInterval(90))
        #expect(session.status == .paused)
        #expect(session.remaining(at: start.addingTimeInterval(999)) == 1410)
        session.start(at: start.addingTimeInterval(1000))
        #expect(session.remaining(at: start.addingTimeInterval(1030)) == 1380)
    }

    @Test func catchesUpAfterSleepAndCompletesExactlyOnce() {
        var session = FocusSession(minutes: 1)
        session.start(at: start)
        let firstCompletion = session.finishIfNeeded(at: start.addingTimeInterval(600))
        let secondCompletion = session.finishIfNeeded(at: start.addingTimeInterval(601))
        #expect(firstCompletion)
        #expect(!secondCompletion)
        #expect(session.remaining(at: start.addingTimeInterval(600)) == 0)
        #expect(session.progress(at: start.addingTimeInterval(600)) == 1)
    }

    @Test func restoredSessionKeepsOriginalDeadline() throws {
        var session = FocusSession(minutes: 25)
        session.start(at: start)
        let data = try JSONEncoder().encode(session)
        let restored = try JSONDecoder().decode(FocusSession.self, from: data)
        #expect(restored.remaining(at: start.addingTimeInterval(450)) == 1050)
        #expect(restored.status == .running)
    }

    @Test func pausingAnExpiredTimerCompletesIt() {
        var session = FocusSession(minutes: 1)
        session.start(at: start)
        session.pause(at: start.addingTimeInterval(61))
        #expect(session.status == .completed)
    }

    @Test func resetAndRestartGiveFullDuration() {
        var session = FocusSession(minutes: 1)
        session.start(at: start)
        session.finishIfNeeded(at: start.addingTimeInterval(60))
        session.start(at: start.addingTimeInterval(90))
        #expect(session.remaining(at: start.addingTimeInterval(90)) == 60)
        session.reset(minutes: 50)
        #expect(session.status == .ready)
        #expect(session.remaining(at: start) == 3000)
    }

    @Test func formattingRoundsUpAndClampsAtZero() {
        var session = FocusSession(minutes: 1)
        session.start(at: start)
        #expect(session.formattedRemaining(at: start.addingTimeInterval(0.1)) == "01:00")
        #expect(session.formattedRemaining(at: start.addingTimeInterval(61)) == "00:00")
    }

    @Test func geometryLeavesSpaceForCameraAndFitsScreen() {
        let notch = NotchGeometry(screenWidth: 1512, cameraWidth: 180, cameraHeight: 32)
        #expect(notch.collapsedWidth > notch.cameraWidth)
        #expect(notch.headerHeight >= 32)
        #expect(notch.expandedHeight == 320)
        #expect(notch.bodyHeight == notch.expandedHeight - notch.headerHeight)
        let external = NotchGeometry(screenWidth: 1920, cameraWidth: 0, cameraHeight: 0)
        #expect(external.collapsedWidth == 230)
        #expect(external.expandedWidth == 480)
    }
}
