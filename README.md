<p align="center">
  <img src="docs/images/time-pocket.png" width="88" height="88" alt="">
</p>

<h1 align="center">Time Pocket</h1>

<p align="center">
  <strong>Pick a project. Start the clock. See where your week went.</strong><br>
  A native focus timer for the Mac menu bar — offline, private, and account-free.
</p>

<p align="center">
  <a href="#macos"><img src="docs/images/macos.svg" alt="macOS 1.6.0"></a>
  <a href="#mobile-experimental-preview"><img src="docs/images/mobile.svg" alt="Mobile preview 0.2.7"></a>
  <a href="LICENSE"><img src="docs/images/license.svg" alt="MIT License"></a>
</p>

<p align="center">
  <a href="#get-started"><strong>Get started</strong></a> &nbsp;·&nbsp;
  <a href="#macos">Mac</a> &nbsp;·&nbsp;
  <a href="#mobile-experimental-preview">Mobile preview</a> &nbsp;·&nbsp;
  <a href="#your-data">Your data</a> &nbsp;·&nbsp;
  <a href="#contributing">Contribute</a>
</p>

<p align="center">
  <a href="https://github.com/lch5518/TimePocket/releases/download/mac-v1.6.0/TimePocket-1.6.0-arm64.dmg"><img src="docs/images/download-mac.svg" alt="Download Time Pocket for Mac 1.6.0 (DMG)" width="278" height="46"></a><br>
  <strong>1.6.0</strong> · Apple Silicon · macOS 14+ · 1.8 MB · Signed &amp; notarized<br>
  <a href="#install-on-mac">Installation guide</a> &nbsp;·&nbsp;
  <a href="https://github.com/lch5518/TimePocket/releases/download/mac-v1.6.0/TimePocket-1.6.0-arm64.dmg.sha256">SHA-256 checksum</a> &nbsp;·&nbsp;
  <a href="#build-the-mac-app-from-source">Build from source</a>
</p>

![The Mac menu bar panel tracks Map Studio and Research in parallel. On iPhone, a focus session shows the current timer above today's total.](docs/images/time-pocket-overview.png)

## macOS

Click the flame in your menu bar, then click a project to start. Drag your most-used projects to the top or give each one a keyboard shortcut.

- **Work in parallel.** Start another project without stopping the first. Two orange flames mean multiple timers are running. Pause or finish each one independently.
- **Count overlapping time once.** If two projects run together for 30 minutes, each gets 30 minutes. Your daily focus total increases by just 30 minutes.
- **Set a rhythm.** Choose a stopwatch or Pomodoro. The default cycle is 50 minutes of focus and a 10-minute break, with a 15-minute break every fourth round.

Press <kbd>⌘</kbd> <kbd>1</kbd> in Time Pocket to open **Focus History**. Pick a day on the heatmap, compare projects or open a session to correct it.

![Mac Focus History window showing the project sidebar, Summary and Review tabs, a period switcher, 10 hours 9 minutes over 12 sessions, a 26-week heatmap, daily focus bars, project shares totaling 10 hours 21 minutes across overlapping sessions, recent sessions, and a live timer bar for two running projects.](docs/images/mac-focus-history.png)

### Pomodoro focus and breaks

Switch to **Pomodoro · 50 min** from the menu bar panel before starting a project. Time Pocket tracks each project's focus countdown, round progress and breaks independently, with optional completion chimes and customizable durations.

![Two Time Pocket menu bar panels side by side. Left: Map Studio in Pomodoro Focus round 2 of 4 with 31 minutes 42 seconds remaining, an orange progress bar, and Pause and Finish buttons. Right: Map Studio on a Short break with 7 minutes 15 seconds remaining, End cycle, and Skip and focus buttons.](docs/images/mac-pomodoro.png)

### Review and edit sessions

Open the **Review** tab to expand individual sessions, inspect paused intervals and notes, and edit or delete past records without losing accuracy.

![Mac Focus History Review tab with an expanded Map Studio session showing two focus intervals, a session note, and Edit and Delete buttons above recent completed sessions.](docs/images/mac-session-review.png)

### Settings and global shortcuts

Switch between English and Korean, configure menu bar time display and parallel timers, customize Pomodoro intervals, and assign global or per-project keyboard shortcuts in one native window.

![Two Time Pocket Settings windows side by side. Left: General tab showing Language, Menu Bar display options, Open at login, and Run projects in parallel. Right: Shortcuts tab showing global shortcuts and per-project hotkeys.](docs/images/mac-settings.png)

[Install on Mac](#install-on-mac) · [Mac guide](mac/README.md)

## Mobile (Experimental Preview)

> **Experimental developer preview (`0.2.7`)** — The React Native / Expo mobile planner is a separate local experiment in Korean (no App Store / TestFlight build and no sync with Mac yet).

Tap anywhere on a project card to start. The large clock shows the current session, with today's total underneath. Both clocks exclude pauses and time spent on separate tasks. Tap **Finish** to save immediately. You can add a note later.

- **Keep favorites in reach.** Drag projects into the order you use them. Each card shows time spent today.
- **Plan around commitments.** See how much uninterrupted time you have before your next task. Optional reminders help you switch on time.
- **Check your weekly goal.** Compare a project's share of your time with progress toward its own target. Tap the project to inspect the intervals behind the total.

![iPhone simulator screenshots in Korean. From left to right, project cards on Home, the weekly dashboard and a project with 2 hours 45 minutes recorded toward a 6-hour goal.](docs/images/iphone-projects.png)

[Mobile guide](mobile/README.md) · [Try it on your phone](#run-on-a-phone) · [Preview in Safari](iphone-preview/README.md)

## Get started

### Install on Mac

The Mac app runs on its own. You only need the DMG and an Apple Silicon Mac running macOS 14 or later.

**Upgrading?** Version 1.6.0 uses your existing records. [Export a backup](mac/README.md#protect-your-records) in **Settings → Data**, then quit Time Pocket before replacing the app manually. Starting with 1.4.0, future releases can be installed with one click from **Settings → General → Software Update**.

1. [Download Time Pocket for Mac 1.6.0](https://github.com/lch5518/TimePocket/releases/download/mac-v1.6.0/TimePocket-1.6.0-arm64.dmg) and open the DMG.
2. Drag **Time Pocket** into **Applications**, then launch it from there. Look for the flame in the menu bar. The app has no Dock icon.
3. In the panel, choose **New Project**, enter a name and press <kbd>Return</kbd> to start your first timer. Click the flame to reopen the panel.

![A pointer drags Time Pocket from the left to the Applications folder on the right.](docs/images/mac-install.gif)

The app matches Korean on Korean-language Macs and defaults to English otherwise; switch anytime in **Settings → General → Language**. If the camera housing hides the flame, reopen Time Pocket to show the panel.

### Build the Mac app from source

You can also build the same version locally with Xcode developer tools.

```sh
git clone --depth 1 --branch mac-v1.6.0 https://github.com/lch5518/TimePocket.git
cd TimePocket/mac
CONFIGURATION=release ./script/build_and_run.sh --package
open "dist/Time Pocket.app"
```

Liquid Glass requires macOS 26 or later and a build with Swift 6.2+ and the macOS 26+ SDK.

### Run on a phone

The mobile app and Safari preview currently use Korean. Use Node.js 26, npm 11 and a compatible version of Expo Go. Connect your phone and computer to the same trusted Wi-Fi network.

```sh
git clone --branch dev https://github.com/lch5518/TimePocket.git TimePocket-mobile
cd TimePocket-mobile/mobile
npm ci
npx expo start --go --lan
```

Scan the QR code with the iPhone Camera app or the scanner in Expo Go on Android. For a local simulator, run `npm start -- --go` instead. To try the interface on an iPhone without installing Expo Go, follow the [Safari preview guide](iphone-preview/README.md).

## Your data

Time Pocket stores projects and sessions in SQLite on each device. **Mac and mobile do not sync.** Safari keeps its own browser storage. The screenshots above use sample records.

Both apps can export JSON backups. Files are unencrypted, and restoring a backup replaces the local records. See the [Mac backup guide](mac/README.md#protect-your-records) or [mobile storage guide](mobile/README.md#architecture-and-persistence) before restoring.

## Contributing

Time Pocket uses SwiftUI and AppKit on Mac, and React Native and Expo on mobile. Each app builds independently. Start with the [contribution guide](CONTRIBUTING.md) for tests, commit conventions and pull requests against `dev`. The [design archive](docs/README.md) explains how the project evolved.

## License

[MIT License](LICENSE) · Copyright © 2026 lch5518
