# Contributing to DisplayKeeper

Thanks for helping out. DisplayKeeper is a small tool, and the goal is to keep it
small, predictable and safe to leave running all day.

## Ways to help

- **Report a monitor that misbehaves.** Open an issue with the details listed
  below.
- **Fix a bug or add a feature.** Open an issue first for anything bigger than a
  small fix, so we can agree on the approach.
- **Improve the docs.** Fixes to the README are always welcome.

## Reporting a problem

Please include:

- Mac model and macOS version
- BetterDisplay version (free or Pro)
- Monitor model and how it's connected (HDMI, USB-C to DisplayPort, dock…)
- Output of:
  ```bash
  ~/.local/bin/display-keeper --once
  ```
  ```bash
  betterdisplaycli get --name="<your display>" --connectionModeListAll
  ```
- Recent log lines:
  ```bash
  log show --last 1h --predicate 'subsystem == "com.ashiq.display-keeper"' --style compact
  ```

Replace display UUIDs and serial numbers with placeholders if you'd rather not
share them.

## Development setup

You need an Apple Silicon Mac with macOS 14 or later, plus Swift (Xcode or the
Command Line Tools).

```bash
git clone https://github.com/GaziAshiq/display-keeper.git
```

```bash
cd display-keeper && ./scripts/test.sh
```

The tests use a fake display, so you don't need a monitor or BetterDisplay to
run them. To try your change on real displays:

```bash
swift run display-keeper --once
```

```bash
./scripts/install.sh
```

The README's [Project layout](README.md#project-layout) and
[Where to change things](README.md#where-to-change-things) sections show where
each piece of logic lives.

## Making a change

1. Fork the repo and create a branch from `main`.
2. Keep changes focused: one fix or feature per pull request.
3. **Add or update a test** in `Tests/DisplayKeeperCoreTests/` for every change
   in behavior. Use `FakeControl` to simulate displays.
4. Run `./scripts/test.sh` and make sure everything passes.
5. If you add a config option or change behavior, update the README.
6. Open a pull request that explains what changed and why. Mention the monitors
   you tested on, if any.

GitHub Actions runs the build and tests on every pull request.

## Ground rules for the code

- **Logic goes in `DisplayKeeperCore`** and is reached only through the
  `DisplayControl` protocol, so it stays testable. `main.swift` should only
  deal with macOS events and timing.
- **Never act on a guess.** If the output from BetterDisplay can't be parsed,
  leave the display alone and log it.
- **Never loop on the screen.** Anything that switches a display mode must
  respect the failure backoff, so a bad mode can't make the screen blank
  repeatedly.
- **Leave deliberate choices alone.** HDR, and any display disabled in the
  config, are never touched. Outside the enforce window after a reconfiguration,
  wake or startup, a display is only observed, so a mode the user picked by hand
  is kept.
- **Log state changes once**, not on every check.
- No new dependencies without discussing them first.

## Commit messages

Use a short summary line in the imperative mood ("Add refresh-rate rule", not
"Added…"), followed by a blank line and details if needed.

## License

By contributing, you agree that your contributions are licensed under the
[MIT License](LICENSE).
