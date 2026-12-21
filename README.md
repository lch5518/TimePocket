# Time Pocket

Time Pocket tracks focus time by project. Start a timer by selecting a project, finish without filling out a form, then use the dashboard to see where your time went.

The macOS menu bar app can run multiple projects at once. The mobile app combines a single focus timer with daily planning and weekly goals. Both work offline and keep their own SQLite databases. No account is required to use the apps. There is no cross-device sync.

## Choose a starting point

| Component | Version | What you can do |
| --- | --- | --- |
| [macOS](mac/README.md) | 1.2.0 | Start parallel stopwatches or Pomodoro timers from the menu bar. Review sessions in the history dashboard. |
| [iOS and Android](mobile/README.md) | 0.2.7 | Tap a project to start, drag to reorder, plan around commitments and compare time with weekly goals. |
| [iPhone preview](iphone-preview/README.md) | 0.2.7 | Try the mobile interface in Safari on a local network, or run the app with Expo Go. |
| [Design archive](docs/README.md) | Historical | Explore earlier interaction designs and their acceptance tests. |

The Mac interface defaults to English and also supports Korean. The mobile interface and its Safari preview currently use Korean. The guides below use English descriptions for the controls.

## Get the code

For development, start on `dev`. Each component has its own build tools and dependencies. Run each example from the repository root.

```sh
git clone --branch dev https://github.com/lch5518/TimePocket.git
cd TimePocket
```

### macOS

Use an Apple Silicon Mac with macOS 14 or later and Xcode developer tools. For Liquid Glass, use Swift 6.2 or later and the macOS 26 SDK or later.

```sh
cd mac
swift test
CONFIGURATION=release ./script/build_and_run.sh --package
open "dist/Time Pocket.app"
```

Look for the flame in the menu bar. If the camera housing hides it, reopen the app to show the controls. See the [Mac guide](mac/README.md) for shortcuts, time accounting and backup compatibility.

### Mobile

Use Node.js 26 and npm 11. The test suite uses Node's built-in SQLite and TypeScript support.

```sh
cd mobile
npm ci
npm run typecheck
npm test
npm start -- --go
```

The server uses localhost for a simulator. For a phone on the same trusted Wi-Fi, run `npx expo start --go --lan` instead. See the [mobile guide](mobile/README.md) for native builds and the [iPhone guide](iphone-preview/README.md) for the two Mac launchers.

## How time is counted

Run two Mac projects together for 30 minutes and each project gets 30 minutes. The daily total increases by **30 minutes**, because the sessions overlap. Pauses and breaks never count as focus. On mobile, separate tasks appear in the records but are excluded from the focus clock.

## Contributing

Read the [contribution guide](CONTRIBUTING.md) for branch names, commit conventions, test commands and review expectations. Target `dev` for development. The `main` branch is reserved for stable releases. Mac and mobile versions advance independently.

Use synthetic projects in tests and screenshots. Keep real records, JSON backups, credentials, signing material, dependencies and build output out of Git. Exported backups are unencrypted and restoring one replaces local data.

## License status

This repository does not currently include an open-source license.
