# Time Pocket for Mac 1.6.0

Time Pocket runs in the menu bar on Apple Silicon Macs with macOS 14 or later. It works offline without an account and stores its data separately from the mobile app.

## Install Time Pocket

[Download 1.6.0 (DMG)](https://github.com/lch5518/TimePocket/releases/download/mac-v1.6.0/TimePocket-1.6.0-arm64.dmg) · [Installation guide](../README.md#install-on-mac) · [SHA-256 checksum](https://github.com/lch5518/TimePocket/releases/download/mac-v1.6.0/TimePocket-1.6.0-arm64.dmg.sha256)

This release is signed with Developer ID and notarized by Apple. If you already use Time Pocket, [back up your records](#protect-your-records) before replacing the app.

To verify the download, save the DMG and checksum in the same folder. In that folder, run `shasum -a 256 -c TimePocket-1.6.0-arm64.dmg.sha256` and check that the result says `OK`.

### From the app to Applications

Drag the flame icon onto the Applications folder, then launch Time Pocket from Applications.

![A pointer drags Time Pocket from the left to the Applications folder on the right.](../docs/images/mac-install.gif)

### Automatic updates

Time Pocket checks GitHub Releases once a day when **Settings → General → Software Update → Automatically check for updates** is enabled. You can also choose **Check for Updates…** from the menu bar right-click menu or **Settings → General**.

When a newer stable Mac release is available, click **Update** in the menu bar panel or **Install & Restart** in Settings. Time Pocket downloads the DMG over HTTPS, verifies its SHA-256 checksum, bundle ID, pinned Developer ID team signature, and Apple notarization, pauses any running timers cleanly, replaces the app bundle atomically, and relaunches. If the app is running from a read-only location, it saves and opens the verified DMG in Downloads instead.

## Build and run

Use Xcode developer tools. This Swift Package Manager project has no external package dependencies. From `mac/`, run the following commands.

```sh
swift test
CONFIGURATION=release ./script/build_and_run.sh --package
open "dist/Time Pocket.app"
```

The package command builds and verifies a locally signed app. It does not provide Developer ID signing or Apple notarization. If macOS blocks a downloaded copy, build from source on your Mac. For regular use, quit the app before moving it to Applications, then reopen it there.

- `./script/build_and_run.sh` quits an instance running from this project's output path, builds and launches a debug app. Check for active sessions first. Use `--package` to build without launching.
- Use `--verify`, `--logs`, `--debug` or `--telemetry` for launch checks and diagnostics.
- To try sample projects without writing real records, close the regular instance to avoid shortcut conflicts. Run `./script/build_and_run.sh --package` for a debug build, then `open -n "dist/Time Pocket.app" --args --preview-session`.
- The Finder icon and menu bar share the flame shape. Run `./script/generate_icon.sh` to regenerate the app icon from `script/icon.swift`.

For local signed releases (`./script/release_local.sh`) and manual GitHub Actions fallback builds, see the [Mac release guide](RELEASING.md). Both GitHub Actions workflows run manually on demand (`workflow_dispatch`), and the release workflow rejects preview tags while the repository is public.

## Start your first session

1. Look for the flame at the top right. The app has no Dock icon. The popover opens on first launch. Click the flame to open it again, then click outside or press Escape to dismiss it.
2. Select **New Project**, enter a name and press Return to start. Use **Add Only** to save the project for later. You can also start without a project.
3. Click any project row to start it. Click another to run it alongside the first. Clicking a running project selects its timer. Clicking a paused project resumes it.
4. Drag projects to reorder them, or use the arrows in **Settings → Projects**. Archiving a project preserves its history.

After you finish your first session, the popover shows a one-time setup tip to enable **Open at login** and set a **panel shortcut** in **Settings → Shortcuts** so Time Pocket stays within reach after restarting your Mac. Dismiss it at any time, or configure both options to hide it permanently.

On first launch, Time Pocket matches Korean on Korean-language Macs and defaults to English otherwise. Use **Settings → General → Language** to switch between English and Korean at any time. All app windows update immediately and the choice persists. Names, notes, records and running sessions stay intact. System dialogs may follow the macOS language.

## Read the menu bar

| Symbol | Meaning |
| --- | --- |
| Monochrome flame | Idle or paused |
| One orange flame | One project actively focusing |
| Two overlapping orange flames | Two or more projects actively focusing |
| Cup or checkmark | Pomodoro break in progress or complete |
| Warning | Review the end time before continuing |

Only active focus counts toward the flame indicator. A warning takes priority. Hover over the item to see both clocks, or open the popover to check individual timers.

Under **Settings → General → Menu Bar → Time display**, choose a clock.

- **Today’s total** is the default. It counts time spent focusing across all projects, excludes pauses and breaks, persists across stops and restarts, and resets at local midnight.
- **Current timer** shows elapsed stopwatch time or the remaining Pomodoro time. When idle or paused, the menu bar shows only the icon. The project name is optional.

The label shortens to fit next to a MacBook camera housing. Under an hour, it can show minutes and seconds, then just the icon when space is tight. To keep it compact, enable **Show icon only**. If macOS hides the item, reopen the app to display the same popover at the top right of the current screen. You can also assign an open shortcut in **Settings → Shortcuts**.

## Run projects in parallel

**Settings → General → Focus → Run projects in parallel** is on by default. Pause, resume or finish each project independently. Option-click any project row (or choose **Switch to This Project** from its right-click menu) to finish other active timers and switch exclusively in one step. Jot down what you are working on directly in the running timer's inline note field—notes flush automatically on Return, switch, pause, Pomodoro completion, or Finish. The menu bar's current timer follows the most recently selected running timer. Pausing a timer keeps the shared Pause/Resume and Finish shortcuts—and the History bar—pinned to that paused timer until you resume it or select another project.

To work on a single project at a time, reduce the list to one timer or fewer, then disable parallel projects. Clicking another project saves the current session and switches immediately. Reopen the popover within ten seconds to undo a switch.

**Example.** If two projects run together for 30 minutes, each gets 30 minutes and the daily total is 30 minutes. The all-project summary, heatmap and daily chart count overlapping intervals once. Project totals, average session length and the distribution chart use each session's work time. The sum of project times can therefore exceed the daily total.

### Sleep, recovery and shortcuts

- System sleep and normal quit pause all running timers; waking from sleep opens the panel so sleep-paused timers are never forgotten. Locking the screen alone lets timers continue, while **Settings → General → Focus → Away prompt** (default: after 10 minutes of no input) asks on your return whether to keep away time, exclude it and continue focusing, or exclude it and pause.
- After an unexpected exit the app proposes the last confirmed time. Adjust the shared end time for previously running projects before finishing. Projects paused manually stay paused.
- Set shortcuts for opening the popover, project starts, pause and finish. They start unassigned. A binding such as Control-Shift-1 survives renames and reordering. Use arrow keys and Return in the popover.
- Times follow the Mac's local time zone. Sessions crossing midnight contribute only the portion in each date. Project rows truncate partial minutes and show seconds for durations below one minute.

## Use Pomodoro

1. While idle, choose **Pomodoro · 50 min** and click a project. The mode persists across launches. Choose **Stopwatch** while idle to return to elapsed time.
2. The large clock counts down. The popover also shows the round, elapsed work and today's total.
3. After 50 minutes of focus, the app saves the session, plays a completion chime, posts a macOS notification (with a one-click **Skip & Focus** action), and starts a 10-minute break. Every fourth round gets a 15-minute break. When a break ends, a distinct chime and **Start Next Focus** notification let you resume immediately.
4. Parallel projects share the mode and durations but advance through rounds and breaks independently. In single-project mode, switching records only completed work and restarts the same round on the next project. Finishing early saves actual work and resets the cycle.

In **Settings → Pomodoro**, set focus to 1–120 minutes, short breaks to 1–60 minutes, long breaks to 1–90 minutes and the long-break interval to 2–8 rounds. Finish active cycles before changing durations. You can toggle sounds at any time. The old 25/5 defaults migrate once to 50/10 when no cycle is active. Other custom durations and existing records are preserved.

## Explore focus history

Click the chart button or press Command-1 in the app. **History → Summary** opens on all projects for the current Monday-based week.

- Choose day, week, month or all time. Use the arrows to move between periods and **Go to Today** to return. In-progress periods compare against the equivalent elapsed point in the prior period (e.g. Monday 11:00 vs. last Monday 11:00), while completed past periods compare against the full preceding period. Summary also shows the session count, tracked-session average and lifetime total.
- Use the **Share or Export** menu in the History header at any time—even while timers are running—to **Copy Summary** (Markdown breakdown with project shares and notes) or **Export CSV…** (UTF-8 CSV of sessions and manual adjustments for spreadsheets or invoicing).
- Select a project in the sidebar or the donut legend. Shares include unassigned work in the denominator. Select all projects to clear the filter.
- The calendar shows the most recent 26 weeks including this week. The bar chart spans the last 28 days through today. Both stay anchored to today. Hover for a duration or select a cell or bar for that day's summary.
- Click a recent session to edit it. In **Review**, expand a session to inspect intervals and notes, edit it or delete it. Use the controls at the bottom of the window to pause, resume or finish the current timer.
- **Project colors.** New projects automatically receive the least-used color from an 8-color palette, and legacy projects preserve their assigned colors across reordering and archiving. Customize a project's color in **Settings → Projects**; colors appear across the menu bar popover, parallel timers, Pomodoro progress bar, sidebar, donut chart, and filtered history charts.
- **Manual time adjustments.** If you focused without starting the timer—or forgot to stop it—use **Adjust Time** in Focus History or right-click a project in the popover to add or subtract time for a specific day with an optional note. Subtractions never reduce another overlapping project's time and are trimmed automatically if deleting or editing a session would orphan them. Delete any adjustment from **History → Review**.

## Protect your records

Finish all timers and breaks before exporting or restoring JSON in **Settings → Data**. Backups contain unencrypted notes. Restore replaces local records and preferences, so export the current data first. The system login setting is excluded from restore.

**Before downgrading**, export a backup first. Version 1.2.0 reads legacy data and JSON backups; starting multiple timers together or editing sessions on different projects to overlap upgrades storage to v2, which versions before 1.2.0 cannot open. Opening a 1.3+ database or backup in version 1.2.0 drops stored project colors and manual time adjustments on the next save.

SQLite lives at `~/Library/Application Support/TimePocket/TimePocket.sqlite`. A state transition and its record updates share one transaction. During focus the app refreshes the last confirmed time about once a minute.

## Design and verification

SwiftUI renders the views. AppKit manages the status item, popover and focus. The app uses system type, SF Symbols, native controls and the fifth [menu icon concept](Design/TimePocket-Menu-Icons.html). See [Apple Design Resources](https://developer.apple.com/design/resources/) and [Adopting Liquid Glass](https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass).

On macOS 26 and later, timer controls, navigation and period controls use Liquid Glass when built with Swift 6.2+ and the macOS 26+ SDK. The packaging script checks the linked SDK. Timers and project lists stay visually simple. Reduce Transparency and Increase Contrast add opaque surfaces and borders. macOS 14 and 15 use standard buttons and tabbed settings. Light and dark appearances follow the system.

Automated tests cover icon states and color, parallel timers, Pomodoro transitions and sounds, delayed ticks, history calculations, rapid switching, undo, duplicate starts, midnight and daylight saving, ordering, shortcuts, localization, backup compatibility, failed writes, editing and crash recovery. Earlier hands-on checks covered shortcut registration, in-app shortcuts, undo, finish and history. Verify global shortcuts from other apps, sleep and reboot, login launch, multiple displays and physical dragging on real hardware.
