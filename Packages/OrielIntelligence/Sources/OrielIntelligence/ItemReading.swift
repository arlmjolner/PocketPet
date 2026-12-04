import Foundation
import FoundationModels

// What the on-device model returns for one given item.
// Property order is generation order: the kind is decided first, the suggestions last,
// so they are conditioned on everything above them. Do not re-describe this schema in
// prompts: the framework injects it.

@Generable(description: "What kind of thing the user gave")
public enum ReadingKind: String, CaseIterable, Sendable {
    case assignment, event, deadline, bill, idea, note
}

@Generable(description: "Something the app could do next, which the user will approve or not")
public struct SuggestedAction: Sendable, Equatable {
    @Generable
    public enum Kind: String, Sendable {
        case addToCalendar, addReminder, makePlan
    }

    public var kind: Kind

    @Guide(description: "Short label shown to the user, at most 8 words, starting with a verb, in the same language as the item")
    public var label: String
}

@Generable(description: "The user's item, understood")
public struct ItemReading: Sendable, Equatable {
    public var kind: ReadingKind

    @Guide(description: "Short title, at most 6 words, in the item's language. Never put the date or time in the title")
    public var title: String

    @Guide(description: "The due or start date as YYYY-MM-DD. If the text gives a day and month without a year, use the next time that day comes after today. Empty string only if the text states no date at all")
    public var date: String

    @Guide(description: "Time as HH:MM in 24-hour format, or an empty string if none is stated")
    public var time: String

    @Guide(description: "Money amount with currency, or an empty string if none")
    public var amount: String

    @Guide(description: "Required length or size, such as a word count, or an empty string if none")
    public var length: String

    @Guide(description: "Names of fields above that the text does not state clearly", .count(0...4))
    public var unsureFields: [String]

    @Guide(description: "Up to three next actions that clearly help with this item. None for greetings, plain notes or anything without a task", .count(0...3))
    public var suggestedActions: [SuggestedAction]
}
