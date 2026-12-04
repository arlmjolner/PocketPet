# PocketPet

PocketPet helps turn a note into a next action, prepare for upcoming commitments, and follow through on goals. Expo development builds run the React Native interface. An Apple-only Expo module uses Foundation Models on the device. Manual tasks and goals remain available when the model is unavailable. The app has no inference service, account, subscription, or mandatory backend.

## What changed

- PocketPet 0.2.0 introduces the dark Today, Plan, and Goals navigation. Today prioritizes one linked task before the next meeting. Settings shows the version and build number. Capture and calendar confirmation have dedicated screens, including an editable proposal title, visible source and a manual save option.

- Before your next timed meeting, choose one existing open task to link. PocketPet shows that task above the rest of Today and can draft an editable message with local AI, or open a manual template if inference is unavailable. Share opens the iOS share sheet. A rescheduled occurrence needs to be linked again to avoid automatically associating the wrong recurring meeting.

- Captured text produces up to three structured action drafts with verbatim source excerpts. An allowlist accepts only task and calendar proposals. Calendar drafts require both exact timestamps in the cited excerpt, with seconds and explicit offsets. Other timing becomes a task draft. The quoted text and dates are checked mechanically. The user still reviews whether the proposed action follows from the source.
- SQLite keeps tasks and goals across launches. The starter task table is retained. Users can create, complete, and reopen goals and tasks. A goal can prefill a next-step question. You can link the next saved task or answer to a goal, and each goal shows linked task progress.
- The upcoming view requests calendar access on demand, refreshes on launch and foreground when permission is already granted, and shows up to 20 commitments overlapping the next seven days. The preparation button copies only the event title into a visible question. Calendar writes go to the writable iOS default calendar displayed during review and require **Confirm and add event**. The app never gives the model a calendar write tool.
- The optional Hatch Pet sprite reflects work, review, confirmation, and idle states. Reduced Motion displays a static frame.

## Windows and iPhone 16e

This release retains SDK 54, React Native 0.81 and React 19.1 from the starter to limit migration risk. Use Node 22.13+ or 24 for the test runner. For iOS native compilation use Xcode 26 and the iOS 26 SDK. Expo's SDK 54 minimum alone is insufficient for Foundation Models. Use a uniquely registered bundle identifier and an iPhone 16e with iOS 26 or newer, Apple Intelligence enabled, and its models downloaded.

```powershell
npm ci
npm test
npm run typecheck
npx expo install --check
npx expo-modules-autolinking resolve --platform apple
npx expo export --platform ios
npx expo start --dev-client
```

The Expo export check generates a JavaScript bundle. Native compilation and signing require Xcode on macOS, or an authorized EAS iOS build. The development profile pins Expo's Xcode 26.0 image for SDK 54. On a Mac with signing configured, generate the project with `npx expo prebuild --platform ios` and use `npx expo run:ios --device`. For EAS internal distribution, an authorized Apple Developer team and device registration are required. No cloud build was started for this change. Expo Go lacks the PocketAI module.

### Verification on Windows

- Passed all four Node tests covering dated proposal validation, ambiguous or invalid timestamps, unsupported tools, and schema compatibility with existing tasks.
- Passed TypeScript and iOS JavaScript/Hermes export on a clean Windows dependency installation. Expo SDK 54.0.38's bundled version matrix matched the installed dependencies and the offline Expo compatibility check passed. A separate lockfile install attempt hit an npm registry timeout. The lockfile and manifest agree.
- Expo's Apple autolinker resolved the PocketAI podspec, Swift module, and Expo module class. The four EventKit usage descriptions were checked in the app configuration. This establishes configuration and discovery only.
- Ran the pinned official Hatch Pet preparation script. Its validator accepted a structural atlas fixture and rejected an invalid fixture through the importer. Character generation, visual QA and native animation playback remain pending.
- Swift compilation, signing, iPhone inference, permission prompts, Calendar writes, and persistence across real app launches require the device checks below. No signed iOS build was produced.

### iPhone acceptance checklist

1. Install the signed development build. Verify the model readiness message with Apple Intelligence enabled and disabled. A development client usually needs Metro to load the bundle. Test fully offline startup and inference using a signed build with an embedded bundle.
2. Upgrade a starter installation with the same bundle identifier. Verify an existing task survives, then create and complete a goal, link a next action, force-quit, relaunch, and verify the link and progress before reopening the goal.
3. Paste a note with one action and confirm that the proposal contains its source excerpt. Try informational text and text that tells the model to write to the calendar. Reject any misleading suggestion. Try “Email Sam the agenda tomorrow”. If the model provides no usable draft, the app should prepare that direct task without inventing a time.
4. Deny calendar access, check the message, then grant full access and load the weekly view. Close and reopen the app without requesting permission again. Include timed, all-day and recurring events. Verify only the selected title appears in the preparation question.
5. Paste a future meeting with explicit ISO 8601 start and end such as `2027-01-19T13:00:00+01:00` and `2027-01-19T14:00:00+01:00`. Confirm the correct calendar and local times. Cancel and check that Calendar is unchanged, then confirm and verify exactly one event. Try a missing offset, a read-only calendar, a permission change during review, and a rapid double tap.
6. Import approved art and check each mapped state and Reduce Motion on the device.

## Hatch Pet integration

Use the [official OpenAI Hatch Pet skill](https://github.com/openai/skills/tree/49f948faa9258a0c61caceaf225e179651397431/skills/.curated/hatch-pet) during asset production. Its directory has its own [Apache 2.0 license](https://github.com/openai/skills/blob/49f948faa9258a0c61caceaf225e179651397431/skills/.curated/hatch-pet/LICENSE.txt). Keep license and notices with any distributed copies of the upstream skill. PocketPet invokes the installed validator during import and does not redistribute the upstream scripts. Use original artwork or references you have rights to use. Check the terms of the image generator and any references before distributing the resulting art.

Run the official skill in an image-generation-enabled Codex session with this brief. Create an original, calm, compact PocketPet companion with a consistent silhouette and expressive eyes. Its primary roles are quiet idle, working on a request, reviewing suggestions, and waiting for approval. Follow the upstream nine-row workflow and review the contact sheet and motion previews. Generate only from the product brief or approved art. Never supply captures, goals, or calendar details to asset-generation tools.

With Python and Pillow available, prepare a sample character run in the workspace work directory. Supply the official skill folder as the first part of the script path.

```powershell
python C:\path\to\hatch-pet\scripts\prepare_pet_run.py --pet-name PocketPet --style-preset plush --pet-notes "A small dusk-blue plush field mouse with round ears, an ivory muzzle and a periwinkle scarf" --output-dir ..\work\pocketpet-hatch
```

Complete the image and animation jobs from that run using the official skill. After visual review, run the importer from the PocketPet project directory.

```powershell
python scripts/import_hatch.py C:\path\to\hatch-pet C:\path\to\spritesheet.webp
```

The importer uses the upstream structural validator, converts the reviewed atlas to PNG for the app, and writes the Metro asset binding. The starter binding is empty until an approved character is imported. This change contains no generated character.

## Limits and privacy

- This preview runs in the foreground with manual input and opt-in calendar loading. It has no share extension, widget, background monitoring, notifications, or proactive OS scheduling.
- Capture is limited to 4,000 characters and each inference is a fresh session. The model can misunderstand or refuse input. Calendar scheduling currently accepts verbatim offset timestamps only, and the calendar display uses the device time zone. Drafts are transient. Goals track completion, with optional linked tasks, without milestones or reminders. Calendar writes support a single event and do not support editing, deletion, attendees, or recurrence. Rapid repeats are serialized in the UI. Recreating the same event in a later session can create a duplicate.
- The app stores confirmed tasks and goals in SQLite using normal platform storage. There is no app-level database encryption, backup exclusion, or sync service. Calendar events may sync through the selected iOS calendar account. SDK 54 Expo Calendar checks both Calendar and Reminders usage descriptions at module startup. The app supplies those keys and only requests Calendar permission. The app does not attach source excerpts to events.
- Android inference is a future provider implementation using Gemini Nano via supported AICore/ML Kit APIs. Android calendar and Android device behavior have not been tested.

## References

[Expo version matrix](https://docs.expo.dev/versions/v55.0.0/) · [Expo native module autolinking](https://docs.expo.dev/modules/autolinking/) · [Expo SDK 54 calendar source](https://github.com/expo/expo/tree/sdk-54/packages/expo-calendar) · [EAS build images](https://docs.expo.dev/build-reference/infrastructure/) · [Apple guided generation](https://developer.apple.com/documentation/FoundationModels/generating-content-and-performing-tasks-with-foundation-models) · [Apple Intelligence requirements](https://support.apple.com/en-mide/121115) · [Gemini Nano](https://developer.android.com/ai/gemini-nano)



