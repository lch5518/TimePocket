# Time Pocket for iOS and Android 0.2.7

December 20, 2026 · React Native 0.88.2 · Expo 58.1.4 · React 19.3.0 · Expo SQLite

Tap a project to start a focus session, then review the time spent on it. This app works offline with no login. The current interface is in Korean. This guide gives the English meaning of its controls.

## Set up a development environment

From `mobile/`, use Node.js 26 and npm 11. The verified environment used Node 26.13.1 and npm 11.20.0. Tests use Node's built-in TypeScript and SQLite support.

```sh
npm ci
npm run typecheck
npm test
npm start -- --go
```

The default server listens on localhost. Open it in a compatible Expo Go client on an iOS simulator. For a physical device on a trusted LAN, use `npx expo start --go --lan`. See the [iPhone guide](../iphone-preview/README.md) for Safari and Expo Go launchers.

### Native builds

Use `npm run export:mobile` to export iOS and Android bundles. Use `npm run ios` on macOS with Xcode and CocoaPods or `npm run android` with Android Studio, the Android SDK and a JDK. Expo generates native projects. Check app identifiers and device notifications in standalone builds.

For an internal ARM64 Android test package, run these commands from `mobile/`.

```sh
npx expo prebuild --platform android --no-install
cd android
./gradlew :app:assembleRelease -PreactNativeArchitectures=arm64-v8a
```

The output is `android/app/build/outputs/apk/release/app-release.apk` relative to `mobile/`. The test build used `app.timepocket.mobile`, minimum API 24, target API 36 and the Expo template's debug signing key. Back up records before changing keys. A package signed with a different key cannot update that installation in place. Verify identifier availability before store registration.

## Try a session

1. In **New project**, enter a name and choose **Create and start**. Later, use **Add** to create projects. Tap any part of a home card to start immediately. The time below its name is today's usage.
2. Long-press and drag a project, or use the arrows in **Reorder**. The new order saves immediately. Projects initially follow creation order and new ones appear last. Restore archived projects under **List → This week**. **Start without a project** creates an unassigned session. It appears as **Quick start** when no projects are active.
3. **Pause** and **Resume** keep the same session. The large clock shows this session. The smaller clock below combines today's earlier focus with the running session and updates every second. Controls stack on narrow screens or with large text. If you switch to a task, finish it and choose **Resume focus**. Task time is recorded separately.
4. **Finish focus** saves the project and intervals immediately. Tap **Saved** within four seconds to edit the title or note. Later, use **Records → History**.
5. In **Records**, switch between day, week, month and all time. Orange bars show project shares, gray shows unassigned time and each row includes its duration and percentage. Open a project to inspect intervals. Weekly views compare usage with the goal set in **This week**. **History** lists entries for the same period and supports manual entry.
6. To correct a project, open **Records → Project or Unassigned → Entry → Project**, then save. All intervals move together. During focus, edit the current entry at the top of **List**.

| Start from Home | Reorder projects | Session and daily clocks |
| --- | --- | --- |
| ![Project cards with daily time](qa/v026/ios-home.jpg) | ![Reorder arrows](qa/v026/ios-order.jpg) | ![Current and cumulative time](qa/v027/ios-focus.jpg) |

| Weekly goal | Weekly dashboard | Project details |
| --- | --- | --- |
| ![Hours and minutes](qa/v026/ios-goal.jpg) | ![Usage by project](qa/v026/ios-dashboard.jpg) | ![Remaining time and intervals](qa/v026/ios-details.jpg) |

These iPhone simulator captures use fictional data, which is excluded from the app. Additional examples show [pause](qa/v027/ios-pause.jpg), [resume](qa/v027/ios-resume.jpg) and [saved](qa/v026/ios-saved.jpg) states.

## Understand the numbers

- Home uses the same daily boundaries as Records. Zero displays as zero minutes. Durations below a minute display in seconds, then switch to hours and minutes. History shows total seconds.
- Each new focus session starts at zero, even for the same project. Today's total resets at midnight in the selected time zone. It includes manual and unassigned focus. Both clocks exclude pauses and separate tasks. Records also counts completed task time, so its total can be higher.
- Enter goals and task estimates in hours and minutes. Entering 90 minutes saves 1 hour 30 minutes. Leave a weekly goal blank or set it to zero to remove it.
- If a map project uses 2 h 45 min of a 5 h 30 min week, its share is **50%**. Against a 6-hour goal, it is **46% complete** with 3 h 15 min left. Individual percentages are rounded and may not add to 100%.
- The configured time zone and week start define reporting periods. Count ongoing work through the current time and accept only uncovered portions of manual entries. Planned tasks and breaks contribute no work time.

## Planning and reminders

Set waking and sleeping hours to see the next uninterrupted free block on Home. Before setup, Home shows today's focus if you have projects or a start prompt otherwise. List also shows today's remaining free time.

Overlapping sleep, travel and fixed commitments are combined. The planner works backward from the latest deadlines and gives priority items precedence on ties. Use a fixed appointment for work that cannot be split. Weekly goals do not consume today's free time. Unfinished tasks remain in the original period and do not roll forward automatically.

Without a daily routine, midnight is the temporary boundary. A bedtime after midnight still belongs to the activity day from one wake-up to the next. Reporting splits intervals at local midnight and preserves their actual lengths when the time zone changes.

Set a deadline and estimate under **Today's tasks** to calculate when to switch. Optional local notifications can show task names on the lock screen. The app plans the current activity day and seven more days, groups simultaneous reminders and schedules up to 48. It refreshes on foregrounding, schedule or settings changes and a new activity day. Home suggests switches while open. The OS handles background alerts. Prolonged inactivity, force-stopping and battery restrictions can delay or suppress them.

## Architecture and persistence

| Source | Responsibility |
| --- | --- |
| `App.tsx` | Navigation, foreground refresh, reduced motion and reminder scheduling |
| `src/clock.ts`, `src/plan.ts` | Calendar boundaries, recurring schedules, deadline planning, weekly capacity and totals |
| `src/actions.ts`, `src/data.ts` | Session transitions, recovery, overlap checks, persistence and restore validation |
| `src/Home.tsx`, `src/Flame.tsx`, `src/ui.tsx` | Home, flame, inputs and accessible shared controls |
| `src/Today.tsx`, `src/Week.tsx`, `src/Records.tsx` | Schedule impact, goals, commitments, themes, ideas, history and unfinished work |
| `src/projects.ts`, `src/ProjectStarts.tsx` | Name validation, creation and one-tap starts |
| `src/projectGrid.ts`, `src/useProjectDrag.ts` | Tap and drag recognition, row sizing, placement previews and edge scrolling |
| `src/usage.ts`, `src/Dashboard.tsx` | Periods, goals, shares, details, history and filtering |
| `src/Settings.tsx`, `src/alerts.ts` | Routine, permissions, local alerts, backups, deletion and help |

Intervals store start and end times to the second. The app calculates elapsed time on return without per-second background writes. A single SQLite row holds version 1 state. Writes validate schema, references, overlaps and matching revisions. The UTF-8 limit is 15 MB. Measure performance with large histories and consider separate interval tables before long-term scaling.

Existing SQLite data and v1 JSON backups remain readable. Reordering adds the optional `homeOrder` field. Restore backups containing this field with version 0.2.2 or later.

**Backups are unencrypted.** Android writes to a selected folder and verifies the file. On iOS, save to Files from the share sheet. Confirming the restore summary replaces all local records. Clearing app data leaves external backup files intact.

## Verification history

The following results were recorded during development. All listed versions passed type checking and Expo exports for both platforms. Browser and simulator checks used sample data.

| Version | Tests passed | Selected observations |
| --- | ---: | --- |
| 0.2.7 | 49 | A session paused at 00:00:08 against 00:25:08 today. After resuming both advanced to 00:00:10 and 00:25:10. Repeated projects and midnight crossings were covered. |
| 0.2.6 | 47 | At 320 × 580, tapping card whitespace started work. Five seconds later the card showed 5 s and today showed 03:10:05. A 3 h 30 min goal left 45 min after 2 h 45 min. A 90-minute task reopened as 1 h 30 min. Existing minute values stayed compatible. |
| 0.2.5 | 44 | A smaller flame left 12, 10 and 8 of 17 projects visible at 390 × 730, 375 × 635 and 320 × 560. Text size affects capacity. Pausing and reloading preserved 02:45:06. Tests covered time zones and reassignment. |
| 0.2.4 | 41 | The text-only logo, orange actions, mint confirmations and warning colors were checked. Corner radii were 9, 12, 16 and 21 for small buttons, fields or projects, cards and sheets. A 2 px inner focus border fixed 5 px overflow. Fields stayed stable with 80-character Korean names and 240-character notes at 320 and 375 px. |
| 0.2.3 | 41 | Dragging the last of 17 projects to row two persisted across reload. Portrait, landscape, tablet and simulated 250% type were checked. Ten key color pairs reached at least 5.18:1 contrast. |
| 0.2.2 | 38 | Reordered three projects on the simulator and five in a 375 × 635 browser. Vertical and diagonal drags, restart, pause, finish and optional edits were checked. |
| 0.2.1 | 34 | One-tap starts and unassigned focus worked with three simulator projects and five cards at 375 × 634 in the browser. |
| 0.2.0 | 34 | Tested duplicate starts, archiving, schedule changes, failed writes and retries, resume, calendar boundaries, daylight saving, manual overlap and short or empty entries. Both Hermes bundles and an Android ARM64 test APK were built. |

The initial fixture produced 3 h daily, 5 h 30 min weekly, 9 h 30 min monthly and 13 h overall. Moving 15 minutes left the map project at 3 h and unassigned work at 15 min, preserving the weekly total. The fixture also covered a 200% goal and archived work.

An Android 17 ARM64 emulator retained 11 sample records across the 0.1.0 to 0.2.0 upgrade. Checks included reassignment, recent projects, cancellation, force-quit recovery and project creation at 160% text size. Expo Go on the iPhone 18 Pro simulator covered Korean names, duplicates, paused relaunch, resume, two intervals totaling 22 seconds, empty periods, goals and ordering. Offline Expo Go sometimes warned about the launcher icon. The app opened and the served asset matched the source.

### Before a store release

Verify a standalone iOS build, physical-device touch behavior, notifications, locking, low-power mode, reboot, VoiceOver, TalkBack and large histories. The proposed five-person usability test for starting and correcting sessions is still pending. Store signing, TestFlight and Play distribution have not been completed.
