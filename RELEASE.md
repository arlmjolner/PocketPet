# Oriel — release kit (milestone 6)

Everything needed to get from a working build to App Store review. Work top to bottom.

## 1. Before the first TestFlight build

- [ ] **Name:** search App Store Connect for "Oriel" and register the app name. If it's taken, the fallback is "Oriel: next step" (name and subtitle can differ from the icon label).
- [ ] **Bundle IDs:** `app.oriel`, `app.oriel.share`, `app.oriel.widgets`, all with App Group `group.app.oriel` and iCloud container `iCloud.app.oriel`.
- [ ] **In-app purchase:** create `app.oriel.lifetime` (Non-Consumable, €24.99 tier, Family Sharing on). Add the English and Spanish names from `Resources/Oriel.storekit`. Attach it to the first version, or review rejects the build.
- [ ] **StoreKit testing:** in the scheme, Run → Options → StoreKit Configuration → `Oriel.storekit`. Test buy, cancel, Ask to Buy (pending) and refund (Debug → StoreKit → Manage Transactions → Refund: the drop and cloud companions should go back to the blob).
- [ ] **Localisation:** add Spanish under Project → Info → Localizations. Put `Localizable.xcstrings`, `InfoPlist.xcstrings` and `AppShortcuts.xcstrings` in the app target (the first one in the widget target too). Build once: Xcode marks any key that changed in code as *stale*. Translate the few new ones it lists.
- [ ] **Privacy manifest:** `Resources/PrivacyInfo.xcprivacy` in the app, widget and share extension targets.

## 2. iCloud sync test (two devices, same Apple Account)

Run in a Debug build first, then TestFlight (Production CloudKit environment).

| # | On iPhone A | Expect on iPhone B |
| --- | --- | --- |
| 1 | Give a text item with AI on | Item appears in Find within a minute of opening the app |
| 2 | Confirm a plan of steps | Steps appear on Now; widget updates |
| 3 | Mark a step done in the widget | Step done on A and B |
| 4 | Switch a memory off | Memory off on B; suggestions on B start checked again |
| 5 | Airplane mode, give 3 items, turn network back on | All 3 arrive; none duplicated |
| 6 | Edit the same item's title on both while offline, then reconnect | Last edit wins, no crash, no duplicate |
| 7 | Forget everything | B is empty after sync |
| 8 | Sign out of iCloud on A | Memory & brains says "iCloud is off"; data stays on A |

After it passes: in the CloudKit Console, **Deploy Schema Changes to Production**. From then on only add fields (with defaults); never rename or remove.

## 3. Accessibility pass

Done in code this milestone:

- Every icon-only button has a label (Ask send, attachments' remove, Memory & brains, shape buttons with "Comes with lifetime" hints).
- All text uses custom fonts with `relativeTo:`, so Dynamic Type scales them. The capture buttons on Give stack vertically at accessibility sizes; the Focus timer shrinks to fit instead of clipping.
- The companion has a spoken description per mood; Reduce Motion stops the hop and the breathing.
- Checkboxes and the shape picker report *Selected*; Understand's field rows report *Edit*.
- Colour is never the only signal: the "Check" tag is a word, locked companions have a lock icon, overdue is a word.

Check by hand on a device (tick each):

- [ ] VoiceOver: Onboarding → Give → Understand → Confirm → Now → Focus, without sighted help.
- [ ] Largest accessibility text size (AX5) on every screen; nothing cut off or overlapping.
- [ ] Voice Control: "Tap Start 15 minutes", "Tap Undo".
- [ ] Increase Contrast and Dark Mode: black-on-white becomes white-on-black; skies stay readable.
- [ ] Reduce Motion and Reduce Transparency.
- [ ] Spanish with VoiceOver on.

## 4. App Store Connect

**Category:** Productivity (secondary: Education). **Age rating:** 4+. **Price:** Free, with the in-app purchase.

**App Privacy:** *Data Not Collected.* (No analytics, no account, no server. Items are processed on device; sync uses the user's private iCloud database, which Apple doesn't count as collection by the developer.)

### English

- **Subtitle:** One next step for everything
- **Promotional text:** Give it a photo, a message or a bill. Oriel works out what it is and shows you the one next step, on your iPhone.
- **Keywords:** planner,tasks,assignments,deadlines,focus,timer,study,to do,ADHD,reminders,calendar,companion
- **Description:**

  Give Oriel anything: a photo of a handout, a forwarded email, a bill, a note to yourself. It works out what it is (an assignment, an event, a deadline, a bill), and you check it in one look.

  Approve what you want, and Oriel adds it to Calendar or Reminders, with Undo on every one. Big things become a plan of small steps.

  Then Now shows just one thing: the next step, and how long it takes. Tap Start, and your companion sits in the window with you while the timer runs, on the Lock Screen and in the Dynamic Island too.

  • Reads on your iPhone with Apple Intelligence. Nothing is uploaded.
  • Ask questions about your own things: "What's due this week?"
  • Widget with your next step and a Done button.
  • Works with Siri: "What's next in Oriel".
  • Everything it learns is a sentence you can read and switch off.
  • Free and unlimited. One optional payment adds the other companions and your own window. No subscription.

  Requires an iPhone with Apple Intelligence for reading and Ask. Without it, Give, Focus, Find and your plans still work.

### Español (España)

- **Subtítulo:** Un siguiente paso para todo
- **Texto promocional:** Dale una foto, un mensaje o una factura. Oriel averigua qué es y te enseña el siguiente paso, en tu iPhone.
- **Palabras clave:** agenda,tareas,trabajos,entregas,plazos,concentración,temporizador,estudiar,TDAH,recordatorios,calendario
- **Descripción:**

  Dale a Oriel lo que sea: la foto de un folio, un correo reenviado, una factura, una nota para ti. Averigua qué es (un trabajo, un evento, una fecha límite, una factura) y lo revisas de un vistazo.

  Aprueba lo que quieras y Oriel lo añade a Calendario o Recordatorios, con Deshacer en cada cosa. Lo grande se convierte en un plan de pasos pequeños.

  Después, Ahora te enseña una sola cosa: el siguiente paso y cuánto dura. Pulsa Empezar y tu compañero se sienta contigo en la ventana mientras corre el tiempo, también en la pantalla bloqueada y en la Dynamic Island.

  • Lee en tu iPhone con Apple Intelligence. No se sube nada.
  • Pregunta por tus cosas: «¿Qué vence esta semana?»
  • Widget con tu siguiente paso y un botón de Hecho.
  • Funciona con Siri: «Qué sigue en Oriel».
  • Todo lo que aprende es una frase que puedes leer y desactivar.
  • Gratis y sin límites. Un pago opcional añade los otros compañeros y tu propia ventana. Sin suscripción.

  Para leer y preguntar hace falta un iPhone con Apple Intelligence. Sin él, Dar, Concentración, Buscar y tus planes siguen funcionando.

### Screenshots (6.9" and 6.3", English and Spanish)

Use the design canvas boards as the reference. One idea per screenshot, caption on the white wall above the phone:

1. Now, afternoon sky: "One next step. Not a list."
2. Give with a handout photo: "Give it anything."
3. Understand: "It works out what it is."
4. Confirm with Undo: "Nothing is added until you say so."
5. Focus with the Live Activity: "Your companion sits with you."
6. Widget and night sky: "Your next step, at a glance."

## 5. Review notes (paste into App Review Information)

> Oriel needs Apple Intelligence (iPhone 15 Pro or later, Apple Intelligence on) to read items and answer questions. On a device without it, the app shows a "fogged window" screen and keeps working without AI.
>
> No account or login. To test: open the app, finish the four onboarding pages, then on Give type "Essay on social capital, 2,000 words, due 18 December". Understand shows what it read; tap Review, then Add. Calendar and Reminders access are requested at that moment.
>
> The in-app purchase `app.oriel.lifetime` unlocks two more companion shapes and a fixed window for widgets. To see it: Now → the sliders button at the top right → Memory & brains → "Keep Oriel for life", or tap a locked companion.
>
> All processing is on device. Data syncs only through the user's private CloudKit database. The app collects no data.

## 6. Release

- [ ] TestFlight with 10–20 people for a week, including at least two Spanish speakers and one VoiceOver user.
- [ ] Re-run `EvaluationTests` on a device; kind and date both ≥ 85%.
- [ ] Deploy the CloudKit schema to Production (section 2).
- [ ] Submit with manual release, so you choose the launch day.
