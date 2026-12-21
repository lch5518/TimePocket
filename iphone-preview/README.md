# Try Time Pocket 0.2.7 on iPhone

Use Safari for a quick interface check or Expo Go for the React Native app. Both launchers run on a Mac. Use Node.js 26 and npm 11, connect both devices to the same trusted Wi-Fi network and keep the Mac awake with Terminal open. The interface is in Korean. The control names in this guide are English descriptions.

## Safari preview

1. Double-click [TimePocket-Safari.command](../TimePocket-Safari.command) on the Mac. It installs dependencies if needed and builds the preview if the bundle is missing.
2. Scan the Terminal QR code with the iPhone Camera app. The launcher also saves a QR image next to the script. If the Mac's address changes, restart and use the new code.
3. Create a project with **New project → Create and start**. Next time, tap anywhere on a project card to start instantly.
4. Press **Finish focus**. The session saves and Home opens. Tap **Saved** to edit immediately or use **Records → History** later.
5. With two or more projects, hold a project until the border brightens, drag it to another position and release. Reload to check the order. Try the arrows under **Reorder** as well.
6. Open **Records** to compare time and share by project. Navigate to an earlier period and use the day, week or month shortcut to return to the current period.
7. Set a project goal in **List → This week** or an estimate in **Today's tasks → Add schedule**. Try entering hours and minutes or using the 15-minute, 30-minute, one-hour and two-hour presets.

Check that the large session clock and smaller daily total update every second. Pauses and separate tasks should freeze both. At midnight only the daily total resets. Project times and dashboard bars use orange. Empty projects show zero minutes and sub-minute values show seconds. Focused inputs should keep the orange border inside the field.

### Network and storage

The preview listens on the Mac's private IPv4 address on `en0`, normally on port `8189`. Other devices on the network can open the URL if they know it. Use sample data and keep the URL and QR code private. The server stops after six hours. Press Control-C to stop earlier.

Safari keeps data in storage for the current origin. The preview shares interface and calculation code with mobile, has no native notifications and keeps records separate from Expo Go. A change of host or port can make earlier records appear missing.

To move sample data from port `8188`, open the old address and export JSON under **List → Settings → Export backup**. Open the new address and select **Restore from file** in the same menu. Restore replaces the destination's records. If the old server has stopped and the Mac still has the same IP, use the same browser profile in a normal tab and serve the build on the old port.

```sh
cd iphone-preview
TIMEPOCKET_PORT=8188 node serve.mjs
```

## Expo Go

1. Install [Expo Go](https://apps.apple.com/app/id982107779) on the iPhone.
2. Double-click [TimePocket-iPhone.command](../TimePocket-iPhone.command) on the Mac. If prompted, sign in through the browser and use the same Expo account on the phone.
3. Scan the new Expo QR code, allow local network access and wait for the project to open. This launcher uses LAN port `8196`.
4. Stop the server with Control-C. This workflow runs inside Expo Go and does not produce a signed app or TestFlight release.

See the [Expo development guide](https://docs.expo.dev/get-started/start-developing/) and [mobile build instructions](../mobile/README.md).

## Rebuild after source changes

Keep both launchers alongside `mobile/` and `iphone-preview/`. If Finder opens a script as text, run `zsh TimePocket-Safari.command` or `zsh TimePocket-iPhone.command` from the repository root.

```sh
cd iphone-preview
npm ci
npm run build
npm start
```

The build uses browser adapters for storage, files, dates and notification guidance. The mobile app does not bundle these adapters. Check battery behavior, background execution and native notifications separately on a physical device.
