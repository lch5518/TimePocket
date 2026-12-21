# Starting focus with a project

Mobile UX proposal v2.1 · December 19, 2026 · iOS and Android

> **Historical proposal.** The original concept used one coin per hour and a two-tap project picker. The [current mobile app](../mobile/README.md) shows time directly and starts from a project card in one tap.

Quick start takes one tap. Starting a named project takes two. Place a compact Choose project action above the orange Quick start button. Start recording as soon as the user taps a project.

The baseline was Time Pocket UX v2.0 and MVP 0.1.0. This proposal did not change the app or existing records. The proposed picker applies to new sessions only.

## 1. Why choose a project up front?

An idea can be worth capturing before it has a title or project. Someone planning to work on Neighborhood Map, however, already knows where that time belongs. Asking them to classify it every time they finish makes it easy to forget.

| Intent | Home action | Result |
| --- | --- | --- |
| Start now | Quick start | One tap opens an unassigned session. Assign a project later. |
| Work on an existing project | Choose project → Neighborhood Map | The second tap starts tracking that project. |
| Create a project | Choose project → New project → Enter name → Create and start | Save the project and first session together. Set a weekly goal later. |
| Resume interrupted work | Resume or Resume focus | Append an interval to the existing session without asking for the project again. |

The two-tap target assumes the project is visible. Searching, scrolling and entering a new name are extra actions.

## 2. Screens and wording

### Home

- Preserve the existing flame, coins and orange Quick start button. Add a smaller Choose project action with a folder icon above it. Provide at least 48 pt of touch height on iOS and 48 dp on Android.
- Offer both routes on first launch. Keep “What would you like to focus on?” when schedule information is incomplete.
- Show the last project at the top of the picker only. Quick start always creates an unassigned session so a new idea does not accidentally count toward the previous reading session.
- Hide the picker during pauses, pending resumes, required tasks, switch suggestions and schedule review when no free time remains. Keep existing review and continue-focus rules.

### Project sheet

**Start with a project**

Tap a project to start focusing immediately.

1. Show up to three distinct active projects under Recently used. Omit this group when empty.
2. Sort the remaining projects by name under Other projects. Use Projects when there are no recents. Include projects without weekly goals.
3. Put a play symbol and Start on the right. The entire row starts work without a confirmation.
4. Keep New project accessible below the list. Scroll only the list. Decide on search and favorites after usability testing.
5. Allow closing, tapping outside, swiping down or using Android Back to return home without creating a record.

Time in the sheet does not count. Opening it at 17:58 and tapping Neighborhood Map at 18:00 starts the session at 18:00.

### No active projects

- Open a name field with “Name your first project.” If only archived projects exist, use New project.
- Trim whitespace and require 1–80 characters. Use the editor's duplicate check. Disable Create and start when empty.
- For a duplicate, show “This project already exists” and Start existing project. For an archived name, suggest restoring it under This week or using a different name.
- Require only the name. Leave goals, task titles, notes and colors optional. Cancelling a draft leaves no empty project.

### During focus and in history

Show the chosen project on one line above the focusing state. Preserve the existing unassigned screen. Hide the balance, timer and goal progress in this proposal.

Truncate long names on Home and wrap them in the list. Announce the complete name and action together, such as “Start focus on Neighborhood Map.” Return accessibility focus to the original button after dismissal.

Correct a mistake under List → Current session → Project → Save or when finishing. Move every interval in that session without changing its start or duration. To begin different work, finish the current session first.

Prefer the user's title in lists and records. If absent, derive “Neighborhood Map focus” from the current project name, or use “Unassigned focus.” Keep the stored title blank when deriving a label.

## 3. Keep the project through interruptions

Start Neighborhood Map at 18:00. A proposal is due at 20:30 and should take 30 minutes. Exercise starts at 21:30.

| Time | Action | Record and screen |
| --- | --- | --- |
| 18:00 | Start Neighborhood Map | Open its first interval. |
| 20:00 | Tap Start task after the reminder | Close the project interval. Track the proposal separately. Reading the reminder alone leaves focus running. |
| 20:15 | Finish early and tap Done | 1.25 coins remain before exercise. Keep the 15 minutes separate from the map project. |
| 20:15 | Tap Resume focus | Open a second interval on the same project with the same note. |
| 21:00 | Finish focus | Neighborhood Map has 2 h 45 min, the proposal has 15 min and the total is 3 h. |

With a six-coin goal and no earlier work, Neighborhood Map has used 2.75 coins and has 3.25 left this week. Neither the selected project nor the weekly goal changes free time on Home. The original reward condition for the starlight flame stays the same.

## 4. Protect records

| Situation | Decision |
| --- | --- |
| A deadline, bedtime or appointment arrives while the picker is open | Recheck eligibility at the tap. If blocked, create no record and return to the commitment or schedule review. |
| Repeated taps on one or more projects | Accept the first valid input only. Block starts during the write. If a session exists, open it. |
| A project disappears or is archived before the tap | Refresh the picker and request another choice. Never silently start unassigned work. |
| Rename or archive during focus | Keep the stable ID and display the latest name. Permit resume and finish. Exclude archived projects from new starts. |
| Quit and relaunch | A sheet alone saves nothing. A committed start restores its original project and interval. |
| Storage failure | Save neither the new project nor its session. Keep the draft name and show “Could not save. Please try again.” |

## 5. Implementation notes

- Reuse existing projects and the session's project ID. Allow projects to exist without weekly goals. Never store the picker choice as a default for later starts.
- Share eligibility checks with Quick start. Use one start function with an optional project ID that defaults to empty for old callers. Preserve the explicit schedule override path.
- Write a new project and its first session in one SQLite operation. Keep draft name and selection in view state. Read old unassigned records unchanged. No backup format change is expected.
- Determine recency from the latest interval start in each project's records, including manual entries. Use the actual work time. Editing should not reorder results. Break ties by name.
- Update Home, start handling, the current focus row, derived titles and project validation in This week. Preserve coin calculations and reward logic.

## 6. Acceptance tests

| Check | Expected result |
| --- | --- |
| Quick start on first use or after a project | One unassigned session in one tap with no title, permission or picker prompt |
| Choose a recent project | One record with its ID in two taps. Time spent choosing is excluded. |
| Cancel selection or name entry | No new projects or sessions |
| New, empty, duplicate and archived names | Only a valid new name creates one project and one session |
| Repeated taps, competing rows and retries | At most one running session and no empty project |
| Lists and history without a title | Project and unassigned work remain distinguishable |
| Required task, completion, resume and relaunch | Original project ID, note and both intervals survive. Proposal time stays separate. |
| Correct project A to B | B gains exactly what A loses. Total duration stays constant. |
| Start window expires while choosing | Protected schedule rules still apply |
| Large type, screen reader and reduced motion | Names, action, close and input controls remain accessible |

### First usability study

Can people anticipate that tapping a row immediately starts recording? Without explaining the design, give five participants three tasks in varied order. Ask them to start immediately, start Reading and correct an accidental assignment. An observer records tap counts and unintended starts without an analytics SDK.

The proposed target is five of five starting immediately in one tap and at least four of five starting a visible project in two. If accidental starts occur, clarify the Start label first. If confusion persists, compare against explicit confirmation. This study had not been run at proposal time.
