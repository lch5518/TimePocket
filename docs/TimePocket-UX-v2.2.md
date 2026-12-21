# Project selection and dashboard

Mobile UX proposal v2.2 · December 19, 2026 · iOS and Android

> **Historical proposal.** The original concept used one coin per hour and a two-tap project picker. The [current mobile app](../mobile/README.md) shows time directly and starts from a project card in one tap.

Quick start takes one tap. Starting a named project takes two. Place a compact Choose project action above the orange Quick start button. Start recording as soon as the user taps a project.

The baseline was Time Pocket UX v2.0 and MVP 0.1.0. This proposal did not change the app or existing records. Sections 1–6 preserve the v2.1 start flow. Sections 7–8 add a [dashboard prototype](TimePocket-Dashboard-Demo.html) for comparing projects and reviewing weekly goals.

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

## 7. Project coin dashboard

Help people spot where the week went, see what remains against a goal and find a mistaken assignment without leaving the report.

### Entry points

- Home → List → Records opens Dashboard first. History beside it shows individual records. Both retain the selected period.
- Home shows uninterrupted time available now. This week shows plans. Records shows actual time. Keep statistics and tab navigation off Home.
- Tap an entire project row or Unassigned to inspect the period. Returning preserves period and scroll position.
- Open a record in the existing editor. Recalculate both views after adding, editing or deleting a record. The prototype is read-only.

### Weekly overview

Offer day, week, month and all time. Default to this week. Group total coins, actual duration and record count together. A horizontal segmented bar follows the same order as the project list.

These six fictional records cover December 14–20, 2026 through 21:00 on December 19. The MVP calculation functions produced the following values.

| Project | Coins | Duration | Share | Weekly goal |
| --- | ---: | ---: | ---: | ---: |
| Neighborhood Map | 2.75 | 2 h 45 min | 50% | 6 coins |
| Reading | 1.5 | 1 h 30 min | 27% | 2 coins |
| Building Data | 0.75 | 45 min | 14% | None |
| Unassigned | 0.5 | 30 min | 9% | N/A |
| **Total** | **5.5** | **5 h 30 min** | **100%** | |

Show name, coins, duration and share on each row, with goals in weekly views. Avoid ranks and scores. Sort by seconds used, then name. Show Unassigned last when used. Keep project colors consistent and pair them with labels and numbers.

Show unused active projects at zero in current periods and all time. For past periods, show only projects with work or a goal for that week. Include archived work with a label. Allow unassigned records even when no projects exist. With no records, show zero and “No records in this period.” Hide the share bar and percentages but keep navigation available.

### Project details

1. Show usage and share of all recorded time.
2. In a weekly view with a positive goal, show the goal, progress and remaining or excess coins. Otherwise show No goal when applicable. Never distribute or combine weekly goals across other period types.
3. List newest records first with date, title, intervals, time and coins within the period. Label ongoing entries.
4. Identify known task interruptions as separate records. Exclude rest and avoid guessing why an interval is missing.
5. Let users select and classify unassigned records. Once the last is moved, confirm completion and provide a return to the dashboard.

### Why 2.75 coins produces two percentages

| Question | Calculation | Location |
| --- | --- | --- |
| Share of all time | 2.75 / 5.5 = 50% | Dashboard and detail |
| Share of this week's goal | 2.75 / 6 ≈ 46% | Weekly detail |
| Amount remaining | 6 − 2.75 = 3.25 coins | Weekly detail alongside 3 h 15 min |

Only the goal bar stops at 100%. A two-coin result against a one-coin goal reads “200% · 1 coin over.” Weekly targets are independent of the available coins on Home.

## 8. Dashboard calculations and checks

### Period and aggregation rules

- Follow the app's time zone and week start. Use local midnight to the next midnight, seven days from the configured first weekday, or the first of a month up to the next first. All time spans the first record through now.
- Preserve the selected reference date when changing period type. Hide arrows for all time. Block future periods. The prototype only offers the immediately preceding sample period.
- Clip each interval to the selected bounds. Stop open intervals at now. Split overnight and cross-week work at boundaries. Count each session ID once per period.
- Group by project ID. A missing ID means Unassigned. Include focus, manual records and actual task work. Remove duplicate manual time using the existing rule. Exclude estimates and scheduled commitments without actual work.
- One coin equals 3,600 seconds. Sum seconds before truncating to two decimal places. Show 1–35 seconds as “less than 0.01.” Never sum displayed decimal values.
- Divide project seconds by total recorded seconds. Use the exact ratio for bars and rounded integer percentages for labels. Rounding can make shares differ from 100% in total. Omit a ratio if its denominator is zero.
- Derive results from existing intervals, project IDs and goals. Avoid storing a second running coin balance. Share the calculation with History and This week.
- An accessible row could announce “Neighborhood Map, 2.75 coins, 2 hours 45 minutes, 50 percent of total, weekly goal 6 coins, view details.” Wrap at large text sizes.

### Test cases

| Action | Expected result |
| --- | --- |
| Switch day, week, month and all time | 3, 5.5, 9.5 and 13 coins respectively. History agrees. |
| Open Neighborhood Map for the week | One session, two intervals, 2 h 45 min. The 15-minute proposal is unassigned. |
| Assign the 15-minute idea note to Neighborhood Map | Map reaches 3 coins, Unassigned falls to 0.25 and the total stays 5.5. |
| Record 23:50 to 00:20 across the week boundary | Ten minutes in the first week, twenty in the second, thirty overall |
| Inspect a project without goals and an archived one | Show usage without a goal. Archived Photo Sorting retains 2 coins overall. |
| Pause and resume | Totals freeze while paused. Only the resumed interval adds time. |
| Zero total, 35 seconds and progress beyond 100% | No division by zero. Show less than 0.01 and the real progress percentage. |

Example totals and period boundaries were checked against the existing app's calculation functions. Usability and physical-device testing remained pending.
