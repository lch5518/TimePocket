<p align="center">
  <img src="docs/images/time-pocket.png" width="88" height="88" alt="">
</p>

<h1 align="center">Time Pocket</h1>

<p align="center">
  <strong>Pick a project. Start the clock. See where your week went.</strong><br>
  A focus timer for the Mac menu bar and your phone. Works offline, without an account.
</p>

<p align="center">
  <a href="#macos"><img src="docs/images/macos.svg" alt="macOS 1.2.0"></a>
  <a href="#ios-and-android"><img src="docs/images/mobile.svg" alt="iOS and Android 0.2.7"></a>
  <a href="LICENSE"><img src="docs/images/license.svg" alt="MIT License"></a>
</p>

<p align="center">
  <a href="#get-started"><strong>Get started</strong></a> &nbsp;·&nbsp;
  <a href="#macos">Mac</a> &nbsp;·&nbsp;
  <a href="#ios-and-android">Mobile</a> &nbsp;·&nbsp;
  <a href="#your-data">Your data</a> &nbsp;·&nbsp;
  <a href="#contributing">Contribute</a>
</p>

<p align="center">
  <a href="https://github.com/lch5518/TimePocket/releases/download/mac-v1.2.0-preview.2/TimePocket-1.2.0-preview.2-arm64.dmg"><img src="docs/images/download-mac.svg" alt="Download the private Mac preview DMG" width="278" height="46"></a><br>
  Apple Silicon · macOS 14+ · <a href="https://github.com/lch5518/TimePocket/releases/tag/mac-v1.2.0-preview.2">Release notes and checksum</a><br>
  <sub>Requires repository access. This test build is not notarized by Apple and macOS may block it.</sub>
</p>

![The Mac menu bar panel tracks Map Studio and Research in parallel. On iPhone, a focus session shows the current timer above today's total.](docs/images/time-pocket-overview.png)

## macOS

Click the flame in your menu bar, then click a project to start. Drag your most-used projects to the top or give each one a keyboard shortcut.

- **Work in parallel.** Start another project without stopping the first. Two orange flames mean multiple timers are running. Pause or finish each one independently.
- **Count overlapping time once.** If two projects run together for 30 minutes, each gets 30 minutes. Your daily focus total increases by just 30 minutes.
- **Set a rhythm.** Choose a stopwatch or Pomodoro. The default cycle is 50 minutes of focus and a 10-minute break, with a 15-minute break every fourth round.

Press <kbd>⌘</kbd> <kbd>1</kbd> in Time Pocket to open **Focus History**. Pick a day on the heatmap, compare projects or open a session to correct it.

![Mac Focus History showing 18 hours 29 minutes over 22 sessions, a 26-week heatmap, daily totals, project shares and recent sessions.](docs/images/mac-focus-history.png)

[Mac guide](mac/README.md) · [Build for Mac](#run-on-a-mac)

## iOS and Android

Tap anywhere on a project card to start. The large clock shows the current session, with today's total underneath. Both clocks exclude pauses and time spent on separate tasks. Tap **Finish** to save immediately. You can add a note later.

- **Keep favorites in reach.** Drag projects into the order you use them. Each card shows time spent today.
- **Plan around commitments.** See how much uninterrupted time you have before your next task. Optional reminders help you switch on time.
- **Check your weekly goal.** Compare a project's share of your time with progress toward its own target. Tap the project to inspect the intervals behind the total.

![iPhone simulator screenshots in Korean. From left to right, project cards on Home, the weekly dashboard and a project with 2 hours 45 minutes recorded toward a 6-hour goal.](docs/images/iphone-projects.png)

[Mobile guide](mobile/README.md) · [Try it on your phone](#run-on-a-phone) · [Preview in Safari](iphone-preview/README.md)

## Get started

The Mac app supports English and Korean. The mobile app and Safari preview currently use Korean. The Mac views and iPhone simulator screenshots use sample records.

**Install the Mac preview.** If you're upgrading, [back up your records](mac/README.md#protect-your-records) and quit the old copy first. The preview uses the same local database. [Download the DMG](https://github.com/lch5518/TimePocket/releases/download/mac-v1.2.0-preview.2/TimePocket-1.2.0-preview.2-arm64.dmg), open it and drag **Time Pocket** into **Applications**. Launch the app and click the flame in the menu bar.

**Build from source.** If macOS blocks the preview, or you want to run the mobile app, clone the development branch and run your platform's commands from the repository root.

```sh
git clone --branch dev https://github.com/lch5518/TimePocket.git
cd TimePocket
```

### Run on a Mac

Use an Apple Silicon Mac with macOS 14 or later and Xcode developer tools.

```sh
cd mac
CONFIGURATION=release ./script/build_and_run.sh --package
open "dist/Time Pocket.app"
```

Look for the flame in the menu bar. If the camera housing hides it, reopen the app to bring up the panel. Liquid Glass requires macOS 26 or later and a build with Swift 6.2+ and the macOS 26+ SDK.

### Run on a phone

Use Node.js 26, npm 11 and a compatible version of Expo Go. Connect your phone and computer to the same trusted Wi-Fi network.

```sh
cd mobile
npm ci
npx expo start --go --lan
```

Scan the QR code with the iPhone Camera app or the scanner in Expo Go on Android. For a local simulator, run `npm start -- --go` instead. To try the interface on an iPhone without installing Expo Go, follow the [Safari preview guide](iphone-preview/README.md).

## Your data

Time Pocket stores projects and sessions in SQLite on each device. **Mac and mobile do not sync.** Safari keeps its own browser storage.

Both apps can export JSON backups. Files are unencrypted, and restoring a backup replaces the local records. See the [Mac backup guide](mac/README.md#protect-your-records) or [mobile storage guide](mobile/README.md#architecture-and-persistence) before restoring.

## Contributing

Time Pocket uses SwiftUI and AppKit on Mac, and React Native and Expo on mobile. Each app builds independently. Start with the [contribution guide](CONTRIBUTING.md) for tests, commit conventions and pull requests against `dev`. The [design archive](docs/README.md) explains how the project evolved.

## License

[MIT License](LICENSE) · Copyright © 2026 lch5518
