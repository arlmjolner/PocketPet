# Oriel — MVP (milestones 1 to 6)

**Milestone 1:** data model and shared store, the **Give** and **Find** tabs, the window and companion design components, and the share extension.

**Milestone 2:** on-device understanding with Foundation Models, the **Understand** screen, **No-AI mode** (the fogged window), background reading of the queue, and the first evaluation set. 
**Milestone 3:** **Confirm** (Calendar and Reminders writes, each with undo), the **planner** (small steps from the on-device model, with a plain fallback plan), the **Now** tab with the next-step engine and the interactive companion, and **Ask**.

**Milestone 4:** **Focus** (the timer with the companion, pause, keep going, a notification when time is up), the **Live Activity** and Dynamic Island, the **Next step widget** (with a Done button that works without opening the app), **Siri and Shortcuts** (Give, What's next, Start Focus), and **Spotlight**.

**Milestone 5:** **Onboarding** (four short pages that end on Give), the companion's **shape and name** (used in the app, widget and Live Activity), and **Memory & brains**: how Oriel thinks, what it has learned with a switch for each memory, "Tell me something to remember", and Forget everything.

**Milestone 6:** the **lifetime purchase** (StoreKit 2, `app.oriel.lifetime`), what it unlocks (the drop and cloud companions, a fixed window for widgets and the Lock Screen), an **iCloud status** row, **Spanish** (String Catalogs for the app, permissions and Siri phrases), an **accessibility pass**, the **privacy manifest**, and `RELEASE.md`: the sync test, the accessibility checklist, App Store text in English and Spanish, and review notes.

Matches the architecture spec (all six build steps) and the UX spec. **Next: follow `RELEASE.md`.**

**Status:** written without a compiler (no Xcode was available where this was produced). Expect a first round of small compile fixes. Target: Xcode 27, iOS 27, Swift 6.2.

## What's here

| Folder | Goes into | Contents |
| --- | --- | --- |
| `Packages/OrielModel` | Local Swift package | SwiftData models (CloudKit-safe), `OrielStore`, `GiveService`, Swift Testing tests |
| `Packages/OrielDesign` | Local Swift package | Colour tokens, fonts, `OrielWindow` + `ArchShape` + `SkyState`, `CompanionView` |
| `Packages/OrielIntelligence` | Local Swift package | `@Generable ItemReading`, `OnDeviceReader`, `UnderstandingService`, `DateResolver`, `AIStatus`, `Planner`/`PlanService`, `NextStepEngine`, `AskService` + `SearchThingsTool`, tests and evaluation set |
| `Packages/OrielActions` | Local Swift package | `CalendarWriter` (EventKit), `ActionService` (drafts, perform, undo), tests with a fake writer |
| `OrielApp` | App target | `@main` app, `RootView` with the four tabs (Now and Ask are placeholders) |
| `Features/Give`, `Features/Find` | App target | Give and Find |
| `Features/Understand`, `Features/NoAI` | App target | Understand sheet (opens after Give) and the fogged-window screen |
| `Features/Confirm`, `Features/Now`, `Features/Ask` | App target | Confirm (pushed from Understand), the Now tab, the Ask tab |
| `Shared` | App **and** widget targets | `SharedStore` (one container per process), `OrielPrefs` (App Group settings), `FocusActivityAttributes`, `CompleteStepIntent` |
| `Features/Purchase` | App target | `Purchases` (StoreKit 2) and `UnlockView` |
| `Resources` | App target (see RELEASE.md for which also go in the extensions) | `Localizable.xcstrings`, `InfoPlist.xcstrings`, `AppShortcuts.xcstrings`, `PrivacyInfo.xcprivacy`, `Oriel.storekit` |
| `Features/Onboarding`, `Features/Memory` | App target | First launch; Memory & brains (opened from the button at the top of Now) |
| `Features/Focus`, `Features/Intents` | App target | Focus screen and controller; App Intents, `IntentionEntity`, Spotlight indexer |
| `OrielWidgets` | Widget Extension target | Next step widget and the Focus Live Activity |
| `OrielShare` | Share Extension target | Saves shared text, links, images and PDFs to the shared store |

## Install on your iPhone with AltServer (no Mac needed)

1. In GitHub: **Actions → Build IPA for AltServer → Run workflow**. It takes about 10–20 minutes.
2. When it's green, open the run and download **Oriel-ipa** (a zip containing `Oriel.ipa`). If it fails, download **build-log** and look for `error:`.
3. Copy `Oriel.ipa` to the iPhone (iCloud Drive or Files), open AltStore → My Apps → **+** → pick it. Or, on the PC with AltServer running: hold Shift, click the AltServer tray icon → Sideload .ipa.

What to expect in this test build:

- **Needs iOS 27** on the iPhone, and an iPhone with Apple Intelligence (15 Pro or later) for reading and Ask. Without it you'll see the fogged window, and everything else works.
- **No iCloud sync:** a free Apple ID can't use iCloud, so data stays on the iPhone. The app detects this by itself.
- **Widget and share sheet** only see your data if AltStore registers the App Group for your account. If the widget says "Nothing waiting", that's why.
- **Free Apple ID limits:** apps expire after 7 days (AltStore refreshes them), and Oriel uses 3 of your 10 weekly app IDs (app, widget, share extension).
- **Purchases** don't work in sideloaded builds; use Xcode with `Oriel.storekit` to test those.

## Build in Xcode (on a Mac)

`brew install xcodegen && xcodegen generate`, open `Oriel.xcodeproj`, set your team under Signing & Capabilities for the three targets, and run. The manual steps below are what `project.yml` already does, kept for reference.

## Set up the Xcode project

1. **New project:** iOS App, SwiftUI, name `Oriel`, bundle id `app.oriel`, minimum iOS 27. Delete the template `ContentView` and app file.
2. **Add packages:** File → Add Package Dependencies → Add Local… → `Packages/OrielModel`, `Packages/OrielDesign`, `Packages/OrielIntelligence` and `Packages/OrielActions`. Link all four to the app target (the share extension needs only the first two).
3. **Add sources:** drag `OrielApp/`, `Features/` and `Shared/` into the app target.
4. **Fonts:** download Bodoni Moda and Schibsted Grotesk from Google Fonts (SIL Open Font License) and put `BodoniModa-Regular.ttf`, `SchibstedGrotesk-Regular.ttf`, `SchibstedGrotesk-SemiBold.ttf` in `Packages/OrielDesign/Sources/OrielDesign/Fonts/`. Check the PostScript names match `OrielFonts` (open each in Font Book → Info).
5. **Capabilities, app target:**
   - App Groups → `group.app.oriel`
   - iCloud → CloudKit → container `iCloud.app.oriel`
   - Background Modes → Remote notifications (for CloudKit sync pushes)
6. **Share extension:** File → New → Target → Share Extension, name `OrielShare`. Replace its view controller with `OrielShare/ShareViewController.swift`, delete the storyboard and set `NSExtensionPrincipalClass` to `$(PRODUCT_MODULE_NAME).ShareViewController` in its Info.plist. Add the same App Group and iCloud container, and link both packages. Activation rule: text, URLs, images (max 10) and PDFs (max 5).
7. **Info.plist (app):**
   - `NSCameraUsageDescription` = "Scan or photograph something to give Oriel."
   - `NSCalendarsFullAccessUsageDescription` = "Oriel adds the dates you approve to your calendar, and can remove them again if you tap Undo."
   - `NSRemindersFullAccessUsageDescription` = "Oriel adds the reminders you approve, and can remove them again if you tap Undo."
8. **Widget extension:** File → New → Target → Widget Extension, name `OrielWidgets`, tick *Include Live Activity*. Replace its generated files with `OrielWidgets/OrielWidgets.swift`, add the four files in `Shared/` to this target too, link `OrielModel`, `OrielDesign` and `OrielIntelligence`, and add the App Group and iCloud container.
9. **More app settings:**
   - Info.plist: `NSSupportsLiveActivities` = YES
   - URL Types: scheme `oriel` (used by the widget and Live Activity)
   - Capabilities: *Time Sensitive Notifications* (so "Time's up" can break through a Focus mode)
10. **Run the tests:** select the `OrielModel`, `OrielIntelligence` or `OrielActions` package scheme (`FocusClockTests` are in `OrielModel`) → Product → Test. `EvaluationTests` only run where Apple Intelligence is on (a recent Mac or iPhone); elsewhere they're skipped.

## Things to verify on a device

- **CloudKit schema:** run once in Debug signed into iCloud, then check the schema in the CloudKit Console. Only deploy it to Production after a TestFlight round: production schema changes can't be undone.
- **Extension + app sharing one store:** both open it with the same options (see `OrielStore.Mode.extension`). Give something from Safari's share sheet, open the app, and check it appears under "Waiting to be read" in Find.
- **Fonts and Dynamic Type:** set text size to AX5 and check Give and Find still read well.

## How milestone 2 flows

1. **Give** saves the item as `.queued` (unchanged from milestone 1).
2. If `AIStatus` says the model is available, the **Understand** sheet opens and streams the reading: the kind headline appears first, then the fields fill in. When it finishes, the result is saved as an `Intention`.
3. If not, a toast says it will be read later. Whenever the app becomes active with AI available, `UnderstandingService.processQueue()` reads everything waiting (including items from the share extension).
4. The first time AI is unavailable in a given state, the **fogged window** explains why and what still works. It doesn't come back until the state changes.
5. Blocked, refused or unsupported-language content becomes a plain note; nothing is ever lost.

"Review N actions" saves for now. In milestone 3 it opens Confirm, which writes to Calendar and Reminders with undo.

## Foundation Models APIs to check first

These were written against the iOS 27 docs but not compiled. If something fails, it's most likely here:

- **Stream snapshots:** `ItemReader` reads `snapshot.content` from `streamResponse`. If the element type differs, adjust `OnDeviceReader.read`.
- **Partial → full:** `UnderstandingService.understand` turns the last partial snapshot into an `ItemReading` with `ItemReading(last.generatedContent)`. If that initializer isn't there, collect the stream's final response instead (`try await stream.collect().content`).
- **`@Guide(.count(0...4))`** on arrays, and enum cases nested inside a `@Generable` struct.
- **Images in prompts:** `OnDeviceReader` passes downscaled images as attachments inside the prompt builder, with `if` and `for` inside the builder.
- **Error cases:** `LanguageModelError` (`guardrailViolation`, `refusal`, `contextSizeExceeded`, `unsupportedLanguageOrLocale`), mapped in `OnDeviceReader.map(_:)`.

## Evaluation set

`Tests/OrielIntelligenceTests/Resources/evaluation-set.json` has 16 samples (10 English, 6 Spanish): assignments, events, bills, deadlines, ideas, notes, plus relative dates ("Thursday", "tomorrow") against a fixed today of 4 December 2026. The test asks for at least 85% on kind and on date and prints every miss. Before launch, grow it to 100+ real, anonymised items, and re-run after every change to the instructions or the `@Generable` types.

## How milestone 3 flows

1. On **Understand**, "Review N actions" pushes **Confirm**, which lists exactly what will be written: where (Calendar, Reminders, Oriel), the title and the date. A calendar action with no date says "Needs a date first" and is skipped.
2. One tap adds them. Calendar or Reminders permission is asked the first time it's needed, not before. Every write is saved as an `ActionRecord`, and each row gets **Undo**.
3. "Make a plan" asks the on-device model for 3–6 small steps. If the model is unavailable or fails, a plain plan for that kind of item is used instead, so Now always has something.
4. **Now** shows one step chosen by `NextStepEngine`: overdue first, then the soonest due date, undated last; done and "Not now" steps (hidden for 4 hours) are skipped. Bills and deadlines without a plan show "Mark done" and "Break it into steps". Tap the companion for a line; at night it's asleep.
5. **Ask** answers from your own things only. The model searches with a tool that returns at most eight short lines, so it never sees the whole store. Long conversations start a fresh session automatically.

### Decisions to know about

- **Full Calendar access, not write-only.** Undo has to find the event again, and write-only access can't read it back. The permission text says why. If you'd rather ask for less, switch to write-only and drop undo for calendar events.
- **Start** on Now arrives with Focus in milestone 4. For now the step has Done and Not now.

### More APIs to check first

- `Tool` conformance in `SearchThingsTool`: `call(arguments:)` returning `String`, and `LanguageModelSession(tools:instructions:)`.
- `@Guide(.range(10...45))` on `Int`, and `respond(to:generating:)` with a plain `String` prompt.
- `EKEventStore.requestFullAccessToEvents()` / `requestFullAccessToReminders()` and `defaultCalendarForNewReminders()`.

## How milestone 4 flows

1. **Start N minutes** on Now opens **Focus**: the window, the companion with its eyes closed, the step and a big countdown. A line under the sill fills as time passes.
2. The timer works from an end date (`FocusClock`), so it stays right when the phone locks. The **Live Activity** counts down by itself on the Lock Screen and in the Dynamic Island; the app only updates it on pause, resume or keep going.
3. When time is up: a notification (permission asked the first time Focus starts), a haptic, and "Did you finish this step?" with *Yes, it's done*, *Keep going 10 more minutes* or *Stop for now*.
4. The **widget** shows the next step and the window, whose sky changes through the day. The medium size has a Done button that marks the step done without opening the app.
5. **Siri and Shortcuts:** "Give Oriel something", "What's next in Oriel", "Start focus in Oriel". Things given through Siri are read the next time the app opens.
6. **Spotlight** finds your things by title; tapping one opens Find with it searched. The index is refreshed each time the app goes to the background.

### More APIs to check first

- `AppDependencyManager.shared.add(dependency:)` and `@Dependency` in `StartFocusIntent` and `OpenIntentionIntent`.
- `IndexedEntity` with a custom `attributeSet`, and `CSSearchableIndex.indexAppEntities` / `deleteAppEntities(ofType:)`.
- `Button(intent:)` in the widget, and `Text(timerInterval:countsDown:)` in the Live Activity.
- `SharedStore` decides app or extension by checking for `.appex` in the bundle path. If you add more extensions, keep that check right.

## How milestone 5 flows

1. **First launch:** "Hello. I'm the one at the window." → "Who sits by your window?" (four shapes and an optional name) → how Oriel thinks (or why the window is fogged) → which permissions will be asked, and when. Nothing is asked here. The last button, "Give me your first thing", opens Give.
2. **Shape and name** are saved in the App Group, so the widget and the Live Activity show the same companion. The name appears under the window on Now.
3. **Memory & brains** (button at the top right of Now):
   - *How I think:* on this iPhone, with its status. Private Cloud Compute is shown as coming in an update.
   - *What I've learned:* each memory is a sentence with the reason under it and a switch. Swipe to delete. You can type your own ("I work best after lunch"); the planner uses those.
   - *Your companion:* change shape and name.
   - *Forget everything:* deletes all data after a confirmation; Calendar and Reminders entries stay.
4. **How learning works:** after each Confirm, if a kind of suggestion has been unchecked at least 3 times and at least 75% of the time, Oriel adds a memory ("You usually don't want reminders.") and starts that suggestion unchecked from then on. A memory you switch off stays off.

`Memory` gained a `key` property (default empty). That's fine during development; once the CloudKit schema is in production, only add properties like this, never rename or remove them.

## How milestone 6 flows

- **Free stays free:** Give, Understand, Confirm, Now, Focus, Ask, widgets and Siri have no limits. Lifetime adds the drop and cloud companions, a fixed sky for widgets and the Live Activity, and the cloud brains when they ship (PRD, business model).
- **The offer appears only when asked for:** tapping a locked companion (onboarding or Memory & brains), choosing a fixed window, or "Keep Oriel for life" in Memory & brains. There's no paywall in front of anything.
- **Entitlement:** checked from `Transaction.currentEntitlements` at launch and on every `Transaction.updates` (Family Sharing, Ask to Buy, refunds), cached in the App Group for the widget. A refund quietly returns the companion to the blob and the widget to the live sky.
- **iCloud:** Memory & brains shows whether sync is on. Changes from another device refresh the widget.
- **Spanish:** 250+ strings, plural forms for counts, permission texts and Siri phrases. Tabs are Dar, Ahora, Preguntar, Buscar.

### APIs to check first

- `Product.purchase()` result cases and `AppStore.sync()`.
- `.NSPersistentStoreRemoteChange` still fires with SwiftData + CloudKit (it does on iOS 17–26; if not on 27, reload the widget on `scenePhase == .active` only).
- String Catalog keys for interpolated strings: Xcode may write some as `%@` where I used `%lld` or the reverse. It marks those stale; copy the translation across.
