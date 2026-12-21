# Time Pocket for Mac

Menu bar app proposal v1.0 · December 20, 2026 · Standalone edition

> **Historical proposal.** This plan describes a single timer and a session clock in the menu bar. Mac 1.2.0 enables parallel timers and today's total by default. See the [current Mac guide](../mac/README.md) for shipped behavior.

## 01. Product principles

Choose a project while staying in the app where you work. Selecting another project saves the previous session and immediately starts a new timer.

Try starting, switching and undoing a switch in the [menu bar prototype](TimePocket-Mac-Preview-v1.0.html). The prototype uses sample data and resets when reopened.

| Path | Action | Result |
| --- | --- | --- |
| Menu bar | Click the icon and a project row | Two clicks from closed, one from open |
| Direct shortcut | Press the assigned key combination | Start or switch without leaving the current app |
| Finish | Click Finish in the panel | Save and return to idle with no required fields |

Run on one Apple Silicon Mac without a network connection or account. Store projects and records locally. The Mac and iPhone do not read or write each other's data.

## 02. Everyday use

Start work, change projects when the task changes and review the day before leaving.

| Situation | Action | Success condition |
| --- | --- | --- |
| Start coding | Use the Development shortcut | The editor keeps focus. The menu bar counts up from 00:00:00. |
| A meeting starts | Click Meeting | Development ends at the instant Meeting starts. |
| Return to code | Click Development | A fresh session starts at zero. Earlier work stays in today's total. |
| End the day | Finish, then open History and Today | Totals match the intervals. Incorrectly assigned sessions can move. |

### Priorities

- First version. Provide a menu bar timer, full-row starts, one active project, pause, resume, finish, instant switching, undo, unassigned work and project creation, renaming, ordering and archiving.
- Before release. Check custom shortcuts, day through lifetime history, corrections, local backup and restore, sleep and crash recovery, and optional login launch.
- Possible follow-ups. Rank weekly goals, project search, manual entries, CSV export and secondary-click actions by observed friction.
- Outside v1.0. Defer iPhone sync and import, accounts, servers, calendars, automatic task planning, activity monitoring, rewards and concurrent timers.

On first launch, open an empty panel once with New Project and Start without a project. Avoid sample records and permission prompts. Subsequent login launches should stay quietly in the menu bar.

## 03. Show the current session in the menu bar

A short clock communicates state. Keep the project name optional and the daily total in the panel.

| State | Menu bar | Panel |
| --- | --- | --- |
| Idle | Timer outline | Today's total, ordered projects, daily times, Add and an unassigned start |
| Running | Dot and 00:24:18 | Project, session time, today's total, Pause and Finish above the unchanged list |
| Paused | Pause and 00:24:18 | Frozen clock, pause reason if automatic, Resume and Finish |
| Review required | Warning and frozen time | Confirm the end or retry saving before writing a new record |

### Proposed panel dimensions

| Area | Behavior |
| --- | --- |
| Frame | Start at 348 pt wide and up to 560 pt high, adapting to available space. Keep header and active controls fixed. Scroll the list and prioritize access on small displays. |
| Header | Time Pocket text on the left, History and Settings on the right. Omit decorative marks and large characters. Put Quit Time Pocket in Settings. |
| Time | Use tabular digits, 42 pt for the session and 14 pt for today. Emphasize only the daily total while idle. |
| Rows | At 40 pt per row, aim to show seven projects while idle and at least five during work. Place names left and today's time right. The whole row starts work in one action. |

### Compact displays and screen sharing

Hide project names in the menu bar by default. When enabled, limit names to six characters and truncate longer ones. If a camera housing or other items obscure the icon, use the panel shortcut or reopen the app.

## 04. Keep favorite projects in place

Preserve manual order as the list grows. Attach shortcuts to project IDs so recent activity and renaming never move a familiar target.

| Input | Behavior |
| --- | --- |
| Click | The name, time and whitespace work identically. Mark the running project. Selecting it again leaves its timer untouched. |
| Drag | Start dragging after 5 pt of movement. Show an insertion line and scroll near edges. A drag cannot start a timer. Cancel or drop outside to restore the original order. |
| Add | Open a name field in the panel. Return creates and starts, Add Only saves without starting, Escape cancels. Return completes Korean input composition before submission. |
| Name and order | Trim whitespace and accept 1–80 characters. For duplicates, point to the existing project or restore action. Append new and restored items. Truncate long labels at the end and show the full text on hover. |
| Manage | Use secondary click or Settings to rename, move, archive or bind shortcuts. Finish a running or paused project before archiving it. Preserve past records. |

### Keyboard access

Use Up, Down and Return to select and start. Tab reaches each control. Escape and outside clicks close only the panel. Global shortcuts start unassigned. Control-Shift-1 could start Development and should still work after renaming and reordering.

Allow separate bindings for opening the panel, pausing or resuming, and finishing. Remove project bindings when archived. On a conflict, keep the old setting and request another combination.

### Visual and accessibility rules

Follow system light and dark modes. Use orange as an accent and radii of 8–12 pt. Convey state through text and shape as well as color. VoiceOver should announce the project and action result without reading every timer tick.

## 05. Switch immediately

Track one project at a time. Switch without confirmation and offer a short opportunity to undo.

| State | Action | Result |
| --- | --- | --- |
| Idle | Select A | Create a session and first interval for A. Close the panel. |
| A running | Select A again | Keep the same session and interval. |
| A running | Pause | Close the interval. Leave the session and panel open. |
| A paused | Resume or select A | Append an interval to A and close the panel. Exclude the pause. |
| A running or paused | Select B or Unassigned | Finish A and start B. Preserve the last interval end if A was paused. |
| Running or paused | Finish | Save and return to idle. Leave the panel open with Saved · Edit for four seconds. A keyboard finish should not open the panel. |
| Any | Close the panel | Leave the timer unchanged. Apply the same rules to unassigned sessions. |

### Undo a switch

Close the panel on switching and display the new timer. Reopen within ten seconds to see Undo Development to Meeting. Expire the action at the next state change, edit, sleep, relaunch or timeout.

If A was running, remove B and credit the elapsed time since the switch back to A. If A was paused, remove B and return A to its previous paused state. After expiry, allow reassignment of B in History.

### Repeated inputs and failed writes

Use the same event timestamp to close the previous session and start the next. Ignore key repeats and duplicate commands during a save. On a failed switch, keep A and show “Could not switch. Please try again.”

## 06. Separate session time from today's total

Returning to a project after a switch starts at zero. Resuming after a pause continues the same session.

| Location | Counted time | Example |
| --- | --- | --- |
| Menu and large clock | All active intervals in this session, even across midnight | 00:24:18 |
| Today | All focus since local midnight including current and unassigned work | 01:17:18 |
| Project row | Today's time assigned to that ID, including its open interval | 54 min |
| History detail | Actual starts, ends and durations inside the selected period, excluding pauses | 54 min 18 s |

### Worked example

| Time | Event | Session | Today |
| --- | --- | --- | --- |
| 09:00 | Start Development | 00:00:00 | 00:00:00 |
| 09:30 | Switch to Meeting | 00:00:00 | 00:30:00 |
| 09:53 | Return to Development | 00:00:00 | 00:53:00 |
| 10:03 | Pause | 00:10:00 | 01:03:00 |
| 10:08 | Resume after five minutes | 00:10:00 | 01:03:00 |
| 10:22:18 | Work another 14 min 18 s | 00:24:18 | 01:17:18 |

Development takes 54 min 18 s and Meeting takes 23 min. The total is 1 h 17 min 18 s. Truncate partial minutes only after summing. Show zero as 0 min and 1–59 seconds in seconds. Never add the already rounded row labels.

### Midnight and time zones

A session from 23:50 to 00:20 lasts 30 minutes, of which 20 belong to today. Store absolute timestamps and split at actual local midnights. A time-zone change can redistribute work across dates while preserving its duration.

## 07. Sleep and recovery

Pause automatically on system sleep and wait for an explicit resume on wake. Locking the display alone keeps the timer running.

| Event | Storage behavior | What appears next |
| --- | --- | --- |
| Close panel or change apps | Keep the current state | Session clock continues in the menu bar |
| Lock screen or turn off display | Continue while the Mac is awake to support reading and meetings | No prompt |
| System sleep | Close the running interval and save the reason. Do nothing if already paused. | Paused for sleep, Resume and Finish |
| Normal quit | Pause a running session and preserve it | Reopen paused, including after login launch |
| Force quit or reboot | Suggest the last confirmed time for an open interval. Do not assume work during downtime. | Last confirmed at 14:32, Save up to here and Edit time |
| Clock change or invalid interval | Hold a write if the end precedes the start or elapsed and wall time disagree sharply | Show the interval and confirmed duration for review |

### Recovery information

While running, try recording a local checkpoint roughly every 60 seconds. Scheduling can slip, so treat the checkpoint as a suggestion. If a pre-sleep save was missed or timing is uncertain, allow the actual end to be corrected.

### Acceptance example

Start at 14:00, sleep at 14:20 and wake at 15:00. The clock should still show 20 minutes. Resume at 15:05 and finish at 15:15 to save 30 minutes.

## 08. Compare projects in History

Keep starts and switches in the menu panel. Open a separate window for comparisons and corrections.

| Area | Default behavior |
| --- | --- |
| Period | Begin on Today. Offer day, week, month and all time with previous, next and current navigation. Weeks run Monday through Sunday. Prevent future navigation. |
| Projects | Show total time and session count above rows sorted by duration, with Unassigned last. Bar length and percentage show share of total. Keep the start list order unchanged. |
| Detail | Show newest sessions first. Expand to see start and end times, intervals before and after pauses, duration and notes. Keep the period and scroll position when closing detail. |

### Editing completed sessions

- Reassign every interval in the session together. Allow moving back to Unassigned. Confirm that the total duration stays constant.
- Reject ends at or before the start, future times and overlaps with another interval. Show the conflicting project and time, keep the entered values and include dates for overnight intervals.
- Edit optional notes in History. Confirm deletion with project name and duration. Running records are read-only until finished.
- For empty periods, show “No records in this period” and Go to Today. Hide ratios and bars at zero. Keep archived projects with records visible and marked.

### Example correction

Reassign the 23-minute Meeting to Writing. Development still has 54 min 18 s, Writing has 23 min and the total remains 1 h 17 min 18 s. Splitting a session across multiple projects is a future consideration.

## 09. Keep storage separate from the interface

Start with Apple Silicon and macOS 14 or later. Use Swift and SwiftUI. Validate menu interaction and time accuracy early.

| Component | Proposed responsibility |
| --- | --- |
| Menu and panel | Start with the window style of MenuBarExtra. If dismissal, shortcut opening or focus restoration is unreliable, evaluate NSStatusItem with NSPopover. See references 1 and 2. |
| Timer | Serialize start, pause, resume, switch and finish. Derive elapsed time from actual intervals and the clock. Only the display updates each second. |
| System | Observe NSWorkspace sleep and wake events. Use SMAppService for optional login launch, off by default. Explain denied permissions and shortcut conflicts in Settings. See references 3–5. |
| Storage | Place SQLite in the app's Application Support folder. Apply each transition in one transaction before updating the interface. Prevent duplicate instances and duplicate open intervals. |

### Minimum stored data

| Item | Values and constraints |
| --- | --- |
| Project | Stable ID, name, order and archive state. Renames preserve relationships. |
| Session and intervals | Session ID, optional project ID, state, note, starts and ends, pause reason and last confirmed time. At most one active session and one open interval. |
| Preferences | Project shortcuts, time zone, login launch and name visibility. Do not collect typed content or lists of running apps. |
| Manual backup | Versioned Mac-specific JSON. Export or restore only while idle. Check format, IDs and overlaps. Confirm counts and replacement scope. Preserve current data on failure. |

Mac and iPhone totals remain independent even when used simultaneously. The user selects where to save unencrypted backups. Accounts, servers, transport and conflict handling belong in a separate sync proposal.

## 10. Validate switching speed and accuracy

Use these targets to evaluate the first build on real hardware.

| Phase | Exercise | Pass criterion |
| --- | --- | --- |
| 1. Menu | MacBook and external display, panel focus and shortcuts | One shortcut starts from closed. Typing remains in the original app. The panel is reachable even with limited space. |
| 2. Timing | Single timer, writes and recovery | Zero duplicate records or overlaps in 100 switches. A failed switch preserves the previous record and state. |
| 3. Projects | Row clicks, dragging, bindings and archiving | No accidental actions in ten drags with 20 projects. Order and bindings survive relaunch. |
| 4. History | Periods, edits, backup and sleep | Reproduce the example totals to the second. Projects and intervals survive restore. Reject damaged backups. |
| 5. Daily use | Five workdays of Development, Meeting and Writing | Start a frequent project within two clicks or one shortcut. Finish with zero required fields. |

### Manual checks

Check names during screen sharing, long Korean names and input composition, shortcut conflicts, full-screen apps, multiple desktops, display disconnection, wake, time-zone changes and low disk space. Use observation and self-recorded results for usability evaluation.

### Apple implementation references

1. [SwiftUI MenuBarExtra](https://developer.apple.com/documentation/swiftui/menubarextra)
2. [AppKit NSStatusItem](https://developer.apple.com/documentation/appkit/nsstatusitem)
3. [NSWorkspace willSleepNotification](https://developer.apple.com/documentation/appkit/nsworkspace/willsleepnotification)
4. [NSWorkspace didWakeNotification](https://developer.apple.com/documentation/appkit/nsworkspace/didwakenotification)
5. [SMAppService.mainApp](https://developer.apple.com/documentation/servicemanagement/smappservice/mainapp)
