# Port Town

A tiny town on your Mac. Every project running on your computer is a house.

Lights on means it is running. Click a house to open it or switch it off.

## Run it

```sh
scripts/build-app.sh --open
```

This builds `dist/Port Town.app` and opens it. Nothing is installed. Look for the house in the menu bar.

- Click a house, then Open or Switch off.
- Keys: arrows move, Return opens, Tab reaches the buttons, Escape closes.
- To quit, right-click the menu bar house, or press Command-Q in the panel.

## Try it safely

```sh
swift run TryPortTown
```

This shows a small made-up town. It can only see and stop its own test servers.

Status: in development. See [the plan](docs/PLAN.md).
