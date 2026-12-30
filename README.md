# Port Town

A tiny town on your Mac. Every project running on your computer is a house.

![Five made-up projects as toy houses, one selected](docs/app/long-running-light.png)

Lights on means it is running. Click a house to open it in the browser or switch it off. A server that stops leaves a dark house for a week.

## Install

You need Xcode 26 or later, or its command line tools.

```sh
scripts/build-app.sh
```

This makes `dist/Port Town.app` and `dist/Port-Town-1.0.zip`. Nothing is installed.

1. Drag `Port Town.app` into Applications.
2. Open it, then look for the house in the menu bar.

To remove it, quit it and drag it to the Trash. It keeps one small file in `~/Library/Application Support/Port Town`.

### If macOS blocks it

An app you built on this Mac normally just opens. A zip that was downloaded or sent to another Mac is blocked the first time, because Apple has not checked it.

1. Try to open it once, then close the warning.
2. Open System Settings, then Privacy & Security, and scroll down to Security.
3. Click Open Anyway and enter your password. The button stays for [about an hour](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unknown-developer-mh40616/mac).

## Use

- Click a house, then Open or Switch off.
- Keys: arrows move, Return opens, Tab reaches the buttons, Escape closes.
- To quit, right-click the menu bar house, or press Command-Q in the panel.

To try it with a made-up town that can only see and stop its own test servers:

```sh
swift run TryPortTown
```

## Limits

- Two servers from the same folder that both return on new ports can swap houses.
- It shows only servers started by your own user. Docker containers are not separate houses.
- It cannot start a project or show its logs.
- "Running for 3 days" counts from when the server started, sleep included. It does not know if anyone used it.
- macOS may ask for access to Desktop, Documents or Downloads, to read project names. It can ask again after each new build.
- The app is built for the chip of the Mac that builds it. It is made for macOS 14 or later, but only tested on macOS 27.
- It does not update itself or open at login.

Nothing leaves your Mac: no account, no server, no tracking.

## Signing with Apple

Not done. The build is signed for this Mac only. To let others open it without the steps above:

1. Join the Apple Developer Program: [99 USD a year](https://developer.apple.com/programs/whats-included/). A free account [does not include notarising](https://developer.apple.com/support/compare-memberships/).
2. Create a Developer ID Application certificate.
3. Sign the app with that certificate, the hardened runtime and a secure timestamp.
4. Send the zip to Apple with `xcrun notarytool submit`, then attach the result with `xcrun stapler staple`.
5. Zip the app again and share that zip.

Apple lists [what it checks](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution). Prices and steps checked on 30 December 2026.

See [the plan](docs/PLAN.md).
