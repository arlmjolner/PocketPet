import Foundation
import SwiftData
import Testing
@testable import OrielModel

@Suite("Use cases: giving and keeping things")
@MainActor
struct ModelUseCaseTests {
    let container: ModelContainer
    let context: ModelContext
    init() throws { container = try OrielStore.makeContainer(.inMemory); context = container.mainContext }

    @Test("Every way of giving is kept", arguments: GivenSource.allCases)
    func sources(_ source: GivenSource) throws {
        let item = try GiveService(context: context).give(.init(text: "Something", source: source))
        #expect(item.source == source)
        #expect(item.status == .queued)
    }

    @Test func aPhotoAloneCanBeGiven() {
        let draft = GiveService.Draft(attachments: [(kind: .image, fileName: "a.jpg", data: Data([1]))])
        #expect(draft.canGive)
    }

    @Test("Only blank text is refused", arguments: ["", " ", "\n\t", "   \n"])
    func blank(_ text: String) {
        #expect(!GiveService.Draft(text: text).canGive)
    }

    @Test func manyPhotosStayTogether() throws {
        let files = (0..<5).map { (kind: AttachmentKind.image, fileName: "p\($0).jpg", data: Data([UInt8($0)])) }
        let item = try GiveService(context: context).give(.init(text: "", source: .photo, attachments: files))
        #expect(item.attachments?.count == 5)
    }

    @Test func forgetEverythingLeavesNothing() throws {
        let item = try GiveService(context: context).give(.init(text: "Essay"))
        let i = Intention(kind: .assignment, title: "Essay"); context.insert(i); i.givenItem = item
        let s = Step(title: "Outline", minutes: 20, order: 0); context.insert(s); s.intention = i
        context.insert(Memory(statement: "x", source: "y"))
        try context.save()
        try OrielStore.forgetEverything(in: context)
        #expect(try context.fetchCount(FetchDescriptor<GivenItem>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<Intention>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<Step>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<Memory>()) == 0)
    }

    @Test func progressWithNoStepsIsZero() {
        #expect(Intention(kind: .assignment, title: "Essay").progress == 0)
    }

    @Test func unknownStoredKindReadsAsNote() {
        let i = Intention(kind: .bill, title: "X")
        i.kindRaw = "somethingNew"
        #expect(i.kind == .note)
    }
}

@Suite("Use cases: the Focus timer")
struct FocusUseCaseTests {
    let start = Date(timeIntervalSinceReferenceDate: 0)

    @Test func pausingTwiceChangesNothing() {
        var c = FocusClock(minutes: 10, start: start)
        c.pause(at: start.addingTimeInterval(60))
        c.pause(at: start.addingTimeInterval(300))
        #expect(c.remaining(at: start.addingTimeInterval(900)) == 540)
    }

    @Test func resumingWithoutPauseChangesNothing() {
        var c = FocusClock(minutes: 10, start: start)
        c.resume(at: start.addingTimeInterval(120))
        #expect(c.remaining(at: start.addingTimeInterval(120)) == 480)
    }

    @Test func keepGoingWhilePaused() {
        var c = FocusClock(minutes: 10, start: start)
        c.pause(at: start.addingTimeInterval(300))
        c.extend(minutes: 10, at: start.addingTimeInterval(400))
        #expect(c.remaining(at: start.addingTimeInterval(5000)) == 900)
        #expect(c.duration == 1200)
    }

    @Test func progressNeverGoesPastOne() {
        let c = FocusClock(minutes: 1, start: start)
        #expect(c.progress(at: start.addingTimeInterval(10_000)) == 1)
        #expect(c.progress(at: start.addingTimeInterval(-100)) == 0)
    }

    @Test func zeroMinutesBecomesOne() {
        #expect(FocusClock(minutes: 0, start: start).duration == 60)
    }

    @Test func clockSurvivesBeingSaved() throws {
        var c = FocusClock(minutes: 25, start: start)
        c.pause(at: start.addingTimeInterval(100))
        let back = try JSONDecoder().decode(FocusClock.self, from: JSONEncoder().encode(c))
        #expect(back == c)
    }
}
