import Foundation
import Testing
@testable import OrielModel

struct FocusClockTests {
    let start = Date(timeIntervalSinceReferenceDate: 0)

    @Test func countsDownFromTheEndDate() {
        let clock = FocusClock(minutes: 15, start: start)
        #expect(clock.remaining(at: start.addingTimeInterval(60)) == 14 * 60)
        #expect(clock.progress(at: start.addingTimeInterval(450)) == 0.5)
        #expect(clock.isFinished(at: start.addingTimeInterval(15 * 60)))
    }

    @Test func pauseFreezesTimeLeft() {
        var clock = FocusClock(minutes: 10, start: start)
        clock.pause(at: start.addingTimeInterval(120))
        #expect(clock.remaining(at: start.addingTimeInterval(3_000)) == 480)
        #expect(!clock.isFinished(at: start.addingTimeInterval(3_000)))
        clock.resume(at: start.addingTimeInterval(3_000))
        #expect(clock.remaining(at: start.addingTimeInterval(3_060)) == 420)
    }

    @Test func extendingAfterTimeIsUpCountsFromNow() {
        var clock = FocusClock(minutes: 5, start: start)
        let late = start.addingTimeInterval(600)
        clock.extend(minutes: 10, at: late)
        #expect(clock.remaining(at: late) == 600)
        #expect(clock.duration == 900)
    }
}
