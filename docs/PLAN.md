# Plan

## What it is

A Mac menu bar app. It finds the servers running on this Mac and draws each one as a house.

## First version

- Houses appear and disappear by themselves as servers start and stop.
- Each house shows the project name and port.
- Click a house to open it in the browser or switch it off.
- Databases look different, and switching one off asks first.
- A server that stops without being switched off here leaves a dark house for a while.

## Not in the first version

Starting projects, reading logs, Windows and Linux.

## Choices

- Swift, SwiftUI and AppKit. A Swift package, so `swift build` and `swift test` are enough.
- No account, no server, no tracking. Nothing leaves the Mac.
- `PortTownCore` finds and stops servers and has no UI. `PortTown` draws the town.

## Safety rules

- Show only processes owned by the current user. Never ask for admin rights.
- Hide macOS services. Never offer to stop them or Docker itself.
- Just before stopping, check that the process is still the same one (pid and start time).
- Ask politely first (SIGTERM). Force only after a second, separate yes.
- Tests only stop processes that the test started.
- Delete only what the person chose, and only after a yes. Check it again just before.
- Never delete a worktree with work in it, or a temporary folder.

## Order

1. Find what is running
2. Choose the look
3. Town in the menu bar
4. Open and switch off
5. Stopped and forgotten houses
6. App to install
