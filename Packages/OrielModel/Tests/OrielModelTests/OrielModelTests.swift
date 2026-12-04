import Foundation
import SwiftData
import Testing
@testable import OrielModel

@MainActor
struct GiveServiceTests {
    let container: ModelContainer
    let context: ModelContext

    init() throws {
        container = try OrielStore.makeContainer(.inMemory)
        context = container.mainContext
    }

    @Test func givingTextSavesAQueuedItem() throws {
        let item = try GiveService(context: context).give(.init(text: "  Essay due the 18th  "))
        #expect(item.text == "Essay due the 18th")
        #expect(item.status == .queued)
        #expect(try context.fetchCount(FetchDescriptor<GivenItem>()) == 1)
    }

    @Test func givingNothingIsRefused() {
        #expect(throws: GiveService.GiveError.empty) {
            try GiveService(context: context).give(.init(text: "   "))
        }
    }

    @Test func attachmentsAreLinkedToTheirItem() throws {
        let draft = GiveService.Draft(
            text: "",
            source: .photo,
            attachments: [(kind: .image, fileName: "board.jpg", data: Data([0x01, 0x02]))]
        )
        let item = try GiveService(context: context).give(draft)
        #expect(item.attachments?.count == 1)
        #expect(item.source == .photo)
    }
}

@MainActor
struct IntentionTests {
    @Test func progressCountsDoneSteps() throws {
        let container = try OrielStore.makeContainer(.inMemory)
        let context = container.mainContext
        let intention = Intention(kind: .assignment, title: "Social capital essay")
        context.insert(intention)
        for index in 0..<4 {
            let step = Step(title: "Step \(index)", minutes: 15, order: index)
            step.intention = intention
            if index < 2 { step.doneAt = .now }
            context.insert(step)
        }
        try context.save()
        #expect(intention.progress == 0.5)
    }

    @Test func fieldsRoundTripThroughJSON() {
        let intention = Intention(kind: .assignment, title: "Essay")
        intention.fields = ["length": "2,000 words", "sources": "5"]
        #expect(intention.fields["length"] == "2,000 words")
    }

    @Test func forgetEverythingEmptiesTheStore() throws {
        let container = try OrielStore.makeContainer(.inMemory)
        let context = container.mainContext
        context.insert(Memory(statement: "Focus after lunch", source: "Focus sessions"))
        try GiveService(context: context).give(.init(text: "Something"))
        try OrielStore.forgetEverything(in: context)
        #expect(try context.fetchCount(FetchDescriptor<GivenItem>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<Memory>()) == 0)
    }
}
