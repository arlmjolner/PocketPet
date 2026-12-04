# Oriel — use cases and their tests

Every use case below has an automated test that runs on an iOS 27 simulator on each push to
the `oriel` branch (`.github/workflows/test.yml`). Parameterized tests count each case.

Tests marked *needs Apple Intelligence* only run on a device or Mac with it switched on
(`EvaluationTests`); the simulator skips them.

## 1. Giving things (OrielModel)

| Use case | Test |
| --- | --- |
| Type something, it's saved instantly as waiting to be read | `GiveServiceTests.givingTextSavesAQueuedItem` |
| Every way of giving (typed, share sheet, photo, scan, file, paste, Siri) is kept | `ModelUseCaseTests.sources` ×7 |
| A photo with no text can be given | `aPhotoAloneCanBeGiven` |
| Blank text can't be given | `blank` ×4, `givingNothingIsRefused` |
| Several photos stay together on one item | `manyPhotosStayTogether` |
| Forget everything leaves nothing behind | `forgetEverythingLeavesNothing` |
| Progress, fields and unknown kinds are stored safely | `IntentionTests`, `progressWithNoStepsIsZero`, `unknownStoredKindReadsAsNote` |

## 2. Dates in what you give (OrielIntelligence)

| Use case | Test |
| --- | --- |
| 12 Spanish and 9 English ways of writing a date and time ("14 diciembre", "a las 9:15", "Dec 10th", "7/12", "mañana", "today") | `DateUseCaseTests.findsTheDate` ×21 |
| A day without a year means the next one ("2 de diciembre" on 4 Dec → 2027) | included above |
| Word counts, versions, "por la mañana", room numbers aren't dates | `noDate` ×8 |
| Impossible dates (31 febrero, 14/13) are dropped | `impossible` ×4 |
| The date comes out of the title | `strip` ×4 |
| Model dates: end of day when there's no time, past dates flagged, junk ignored | `modelDateWithoutTimeMeansEndOfDay`, `todayWithoutTimeIsNotPast`, `yesterdayIsPast`, `badModelDates` ×5, `badTimeFallsBackToEndOfDay` |

## 3. Understanding what you give

| Use case | Test |
| --- | --- |
| Exam where the model missed the date and put it in the title (seen on device) | `examDateInTitle` |
| "Hola" gets no actions and no Check (seen on device) | `greeting` |
| Bill with amount and date; bill without date | `billWithAmountAndDate`, `billWithoutDateCanOnlyBeAReminder` |
| Assignment with length and plan; without date no calendar | `assignmentKeepsLengthAndGetsAPlan`, `assignmentWithoutDateDropsCalendar` |
| Ideas only get a plan; duplicate suggestions merge | `ideaOnlyGetsAPlan`, `duplicateSuggestionsAreMerged` |
| Appointment keeps its time; past date gets Check | `eventTimeIsKept`, `pastDateIsMarkedForChecking` |
| No title from the model: first words are used | `emptyTitleFallsBackToTheWords` |
| The model's date wins over a date also in the text | `modelDateWinsOverTextDate` |
| A learned preference starts a suggestion unchecked; switched off, it doesn't | `learnedPreferenceStartsSuggestionUnchecked`, `switchedOffPreferenceIsIgnored` |
| Blocked, refused, unsupported language, too long, AI unavailable: nothing is lost | `failures` ×5, `queueStopsWhenTheModelGoesAway` |
| Live reading saves the result | `liveReadingSavesTheResult` |
| Real model accuracy on 16 English/Spanish samples (*needs Apple Intelligence*) | `EvaluationTests` |

## 4. Now: the next step

| Use case | Test |
| --- | --- |
| Overdue first; a step planned for today beats an earlier deadline | `overdueComesFirst`, `stepPlannedForTodayBeatsAnEarlierDeadline` |
| A step planned for later says when | `futurePlannedStepSaysWhen` |
| An exam with a study plan shows (seen on device); without a plan it's under Coming up | `anEventWithAStudyPlanShows`, `examWithoutPlanIsComingUpNotNext` |
| Past exams disappear; Coming up looks 14 days ahead | `pastExamIsGone`, `comingUpLooksTwoWeeksAhead` |
| Not now hides one step, for a while | `notNowHidesOnlyThatStep`, `notNowExpires` |
| Finished plans, notes and ideas without steps don't appear | `finishedPlanLeavesNow`, `notesAndIdeasWithoutStepsNeverAppear` |
| Reasons read naturally | `reasons` ×4, `noDateReason` |

## 5. Fitting study into your days

| Use case | Test |
| --- | --- |
| Exam tomorrow: everything today | `examTomorrowMeansEverythingToday` |
| No date: spread over two weeks | `noDueDateSpreadsOverTwoWeeks` |
| A fully busy day is skipped; sessions avoid classes with 10 minutes' room; fit between two events | `aFullyBusyDayIsSkipped`, `breathingRoomAfterAClass`, `fitsBetweenTwoEvents`, `avoidsBusyTime` |
| Daily limit respected; a long step still fits on an empty day | `dailyLimitIsRespected`, `aLongStepStillFitsOnAnEmptyDay`, `spreadsStepsBeforeTheExamAndRespectsDailyTime` |
| Evening people get evening sessions; never in the past | `eveningPeopleGetEveningSessions`, `doesNotScheduleInThePast` |

## 6. Making a study plan

| Use case | Test |
| --- | --- |
| Format, topics, material, past exams and techniques reach the model | `briefReachesThePlanner` |
| Steps go learn → review → practice, all scheduled | `stepsGoLearnReviewPractice` |
| Number of steps follows days left and time per day | `stepCount` ×3 |
| Replanning keeps done steps | `doneStepsSurviveReplanning` |
| Without AI: plan by topic, with past exams or practice questions, flashcards if liked | `templatePlanUsesTheTopicsAndPastExams`, `templateWithoutTopicsUsesTheTitle`, `templates` ×6 |
| Exams recognised in English and Spanish | `examDetection` ×6 |
| Topics split on commas, semicolons, lines | `topics` ×5 |
| Long syllabus condensed keeping its headings | `longMaterialIsCondensedKeepingHeadings`, `shortMaterialIsKept` |

## 7. Learning your habits

| Use case | Test |
| --- | --- |
| Morning or evening person, once there's a clear pattern | `morningPerson`, `learnsEveningStudyAndSessionLength`, `noPatternNoMemory`, `tooFewStepsToTell` |
| Real Focus session length, after 4 sessions, rounded | `sessionLengthNeedsFourSessions`, `sessionLengthRoundsToFive` |
| Habits update instead of duplicating; switched off stays off | `habitUpdatesInsteadOfDuplicating`, `switchedOffHabitStaysOff` |
| Review steps you keep putting off | `putOffReviewSteps` |
| Techniques remembered and replaced; typed memories kept apart | `techniquesAreRememberedAndReplaced`, `typedMemoriesAndHabitsStaySeparate`, `emptyMemoryIsIgnored` |
| Suggestions you keep unticking stop being ticked | `droppingASuggestionUsuallyCreatesAMemory`, `twoDropsAreNotEnough`, `aSwitchedOffMemoryStaysOff`, `confirmedChoicesTeachOriel` |

## 8. Ask

| Use case | Test |
| --- | --- |
| "This month?" finds the exam (seen on device) | `thisMonthFindsTheExam` |
| "This week" leaves out something 10 days away | `thisWeekLeavesItOut` |
| Spanish time words | `spanishTimeWords` |
| Accents don't matter | `subjectWordsIgnoreAccents` |
| No subject match: fall back to the time window, otherwise nothing | `subjectMissFallsBackToTheTimeWindow`, `subjectMissWithoutWindowFindsNothing` |
| Archived left out; at most 8 lines; soonest first; dates said like people | `archivedThingsAreLeftOut`, `atMostEightLines`, `soonestFirst`, `linesSayDatesLikePeople` |

## 9. Calendar, Reminders and undo (OrielActions)

| Use case | Test |
| --- | --- |
| Confirm shows exactly what will be written | `draftsShowExactlyWhatWillBeWritten`, `anEventKeepsItsOwnTitleAndTime`, `aDeadlineBecomesAnAllDayDueEntry` |
| Calendar needs a date; reminders don't; unticked and unknown suggestions are left out | `calendarNeedsADate`, `aReminderWithoutADateIsFine`, `uncheckedSuggestionsAreLeftOut`, `unknownSuggestionKindsAreIgnored`, `blockedDraftsAreNotWritten` |
| Each write recorded; access denied reported, not crashed | `performWritesAndRecordsEachAction`, `deniedAccessIsReportedNotThrown` |
| Undo removes the write; undoing twice is harmless | `undoRemovesTheWrite`, `undoTwiceIsHarmless` |
| Study sessions go in the calendar (only scheduled, unfinished steps), each with undo; need access | `studySessionsGoInTheCalendarWithUndo`, `studySessionsNeedCalendarAccess` |

## 10. Focus timer

| Use case | Test |
| --- | --- |
| Counts down from an end time; pause freezes it; keep going after time's up | `FocusClockTests` |
| Pausing twice, resuming without pause, keep going while paused, progress limits, 0 minutes, saving the clock | `FocusUseCaseTests` |

## Not covered by automated tests yet

Screens (no UI tests), the real on-device model (only `EvaluationTests`, needs Apple Intelligence),
Vision text recognition on real photos, EventKit itself, widgets, the Live Activity, Siri and Spotlight.
These are checked by hand on the iPhone (see RELEASE.md).
