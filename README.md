<img src="./docs/logo.png" width="120" alt="" />

# Port Town

[![Platform: macOS](https://img.shields.io/badge/platform-macOS-lightgrey)](#install)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](./LICENSE)

Every project running on your Mac is a house in a tiny town.

<img src="./docs/town.gif" width="496" alt="Five toy houses. The dark one lights up and smoke rises from its chimney, then it is chosen and switched off again." />

You start a project, forget about it, and next week something says port 3000 is already in use. By what?

Port Town lives in your menu bar and shows you. Lights on means it is running. Click a house to open it in the browser or switch it off.

## Install

You need macOS 14 or later.

1. Download [`Port-Town.zip`](https://github.com/muhammadusman586/port-town/releases/latest/download/Port-Town.zip), unzip it and drag Port Town to Applications.
2. Open it. macOS will say it can't check it, because the app isn't signed with a paid Apple account. Go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.
3. Look for the little house in your menu bar.

Rather not trust a download? [Build it yourself](#development).

## Who lives there

| House | What it is |
|---|---|
| Lights on | A project that is running, with its name and port |
| Round tower | A database, like Postgres or Redis. Switching one off asks first |
| On a blue container | It runs in Docker |
| Dark | A project that stopped in the last week, so you remember its port |

<img src="./docs/look/docker-light.png" width="496" alt="Five toy houses. Four of them, one a database tower, stand on blue shipping containers." />

A project's house looks the same every time. Running houses come first.

Test runs that open servers on random ports don't fill the town. They leave one dark house for an hour.

## Use

| | |
|---|---|
| Click a house | Open it, switch it off, or forget a dark one |
| Arrows, Return | Choose a house and open it |
| Tab | Reach the buttons |
| Escape | Close |
| Command-1, Command-2 | Switch between Town and Free up space |
| Right-click the menu bar house | Start at Login, Quit |

Switching off asks the server to stop politely. If it doesn't listen, Port Town asks you before it uses force.

## Free up space

Old projects fill the disk. Open the **Free up space** tab to see what they left behind.

<img src="./docs/app/free-up-space-light.png" width="496" alt="A panel like the town, with a dark house for each old project. A list of packages, old worktrees, package caches and temporary folders with their sizes." />

| | |
|---|---|
| Packages | `node_modules` in projects nobody touched for a day. Only if there is a lock file to install them again |
| Old worktrees | Untouched for a week. Nothing uncommitted, unpushed or ignored by git, like `.env` |
| Package caches | npm, Yarn and pnpm, when they have rested for an hour |
| Temporary folders | Only shown, because they can hold unsaved work |

Click what should go, or use the arrows and Space. Nothing is chosen for you, and it asks before deleting. Each item is checked again just before it goes, and anything in use stays. Deleting skips the Trash.

It does not look in Library, Downloads, Movies, Music, Pictures or hidden folders in your home folder, except for the caches above and worktrees that belong to a project it found. Worktrees need git from Homebrew or Apple's developer tools.

## Good to know

- It only shows servers started by you. It hides macOS and its apps, and never asks for admin rights.
- Docker containers appear when they have a port open on your Mac. Tested with Docker Desktop only. Switching one off never touches Docker itself or your other containers.
- It can't start a project or a container or show its logs.
- Two servers from the same folder that both come back on new ports can swap houses.
- "Running for 3 days" counts from when the server started, sleep included.
- macOS may ask for access to Desktop, Documents or Downloads. It is only used to read project names and find what they left behind.
- It is only tested on macOS 27, and it does not update itself.

Nothing leaves your Mac: no account, no server, no tracking.

## Remove

Untick **Start at Login**, quit, then delete the app and its one small file:

```sh
rm -r ~/Library/Application\ Support/Port\ Town
```

## Development

You need Xcode 26 or later, or its command line tools.

```sh
swift run TryPortTown                  # a made-up town that only sees its own test servers
swift test                             # run the tests
PORT_TOWN_DOCKER=1 swift test          # also test with throwaway Docker containers
scripts/build-app.sh                   # build dist/Port Town.app and the zip
swift run PanelPictures out --moving   # redraw the pictures and the GIF above
```

The houses are 3D toys drawn in code, in [`ToyModel.swift`](Sources/PortTownUI/ToyModel.swift).

Found a bug or have an idea? [Open an issue](https://github.com/muhammadusman586/port-town/issues/new).

## License

[MIT](./LICENSE) © [Muhammad Usman](https://github.com/muhammadusman586)
