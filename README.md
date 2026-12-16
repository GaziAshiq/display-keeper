# DisplayKeeper

[![Tests](https://github.com/GaziAshiq/display-keeper/actions/workflows/tests.yml/badge.svg)](https://github.com/GaziAshiq/display-keeper/actions/workflows/tests.yml)

Keeps your external displays the way you want them on macOS.

Today it does one job: it keeps every external display on **RGB Full Range**.
On Apple Silicon Macs, macOS often switches a monitor to *YCbCr* or *RGB Limited*
when it reconnects (after sleep, restart, cable replug or monitor power cycle).
Text then looks soft and colors washed out. DisplayKeeper notices and switches
it back, usually within a few seconds.

It's built to grow: new display rules (HiDPI, resolution, refresh rate…) can be
added to the same small background program.

---

## Contents

- [How it works](#how-it-works)
- [Requirements](#requirements)
- [Install on a new Mac](#install-on-a-new-mac)
- [Configure your displays](#configure-your-displays)
- [Everyday use](#everyday-use)
- [Troubleshooting](#troubleshooting)
- [Uninstall](#uninstall)
- [Project layout](#project-layout)
- [Development](#development)
- [Ideas for later](#ideas-for-later)

---

## How it works

DisplayKeeper is a small Swift program that runs in the background as a
**LaunchAgent** (`com.ashiq.display-keeper`). It starts at login and is
restarted automatically if it ever stops.

**When it acts.** macOS only changes a display's color mode when the display
is reconfigured: it connects, wakes, or changes resolution or HiDPI. So
DisplayKeeper enforces RGB Full only then, and respects your own choices the
rest of the time.

| Event | What DisplayKeeper does |
|---|---|
| A display reconfigures (connect, power cycle, resolution or HiDPI change) | **Enforces** RGB Full for ~30 s (checks at 3, 12 and 30 s) |
| The Mac or its screens wake | **Enforces** RGB Full for ~30 s |
| DisplayKeeper starts (login, install) | **Enforces** RGB Full for ~30 s |
| Every 60 s, at any other time | **Observes only**: logs a display that isn't on RGB Full, once, and leaves it |

**Your manual choices are kept.** If you pick RGB Limited, YCbCr or a
different bit depth in BetterDisplay or System Settings, that fires no display
event, so DisplayKeeper leaves it. It goes back to RGB Full at the next
reconnect or wake, which is when macOS would have reset it anyway.

When enforcing, for each display it:

1. Reads the current connection mode through **BetterDisplay's CLI**.
2. Leaves it alone if it's already RGB Full, is **HDR** (chosen on purpose), is
   disabled in the config, or is in a format it doesn't recognize.
3. Otherwise asks for RGB Full at each bit depth in your list (default: 10-bit,
   then 8-bit) and checks for up to 8 s that the switch took effect.
4. If every attempt fails, it waits **10 minutes** before trying that display
   again, so the screen can't keep blanking in a loop.

Every fix and failure is written to the macOS unified log.

> **Why BetterDisplay?** Changing the color encoding needs private Apple APIs.
> BetterDisplay already handles them and stays current with macOS updates.
> The **free** version is enough; Pro's "Configuration Protection" would make
> this tool unnecessary.

---

## Requirements

- Mac with **Apple Silicon** (M1 or later). Connection-mode switching is an
  Apple Silicon feature of BetterDisplay.
- **macOS 14** or later.
- **Swift toolchain**: Xcode, or just the Command Line Tools.
- **Homebrew**.
- **BetterDisplay** (free) and its CLI.

---

## Install on a new Mac

### 1. Install the tools

```bash
xcode-select --install
```

```bash
brew install --cask betterdisplay
```

```bash
brew install waydabber/betterdisplay/betterdisplaycli
```

### 2. Set up BetterDisplay

1. Open BetterDisplay.
2. **Settings → Application → Launch at login**: turn it on.
   DisplayKeeper does nothing while BetterDisplay isn't running.
3. **Settings → Application → Integration**: make sure CLI access is allowed.
4. Check it works:

```bash
betterdisplaycli get --identifiers
```

You should see one entry per display.

### 3. Get the code

```bash
git clone https://github.com/GaziAshiq/display-keeper.git ~/Projects/display-keeper
```


### 4. Install DisplayKeeper

```bash
~/Projects/display-keeper/scripts/install.sh
```

This:

- builds a release binary and installs it to `~/.local/bin/display-keeper`;
- creates `~/.config/display-keeper/config.json` from `config.example.json`
  (an existing config is never overwritten);
- installs and starts the LaunchAgent;
- removes older versions of this tool (`display-rgb-fix`, `display-rgb-watcher`)
  if it finds them.

Re-run the same script any time you change the code; it rebuilds and restarts.

### 5. Check it's running

```bash
launchctl print gui/$(id -u)/com.ashiq.display-keeper | grep state
```

```bash
~/.local/bin/display-keeper --once
```

`--once` checks every display one time, prints the result and exits. It always
enforces, so it's also the quickest way to get back to RGB Full after a manual
change.

---

## Configure your displays

The config lives at `~/.config/display-keeper/config.json`:

```json
{
  "defaults": { "enabled": true, "bitDepths": [10, 8] },
  "displays": {
    "AAAAAAAA-1111-2222-3333-444444444444": { "enabled": true, "bitDepths": [10, 8] },
    "BBBBBBBB-5555-6666-7777-888888888888": { "enabled": true, "bitDepths": [8] }
  },
  "failureBackoffSeconds": 600,
  "safetyCheckSeconds": 60
}
```

| Key | Meaning |
|---|---|
| `defaults` | Used for any display not listed under `displays`. |
| `displays` | Per-display rules, keyed by **UUID** (preferred) or display **name**. |
| `enabled` | `false` = never touch this display. |
| `bitDepths` | Bit depths to try, in order. The first one that gives RGB Full wins. |
| `failureBackoffSeconds` | Wait after a failed switch before retrying that display. |
| `safetyCheckSeconds` | How often the observe-only check runs (it logs, never changes anything). |

Find a display's UUID:

```bash
betterdisplaycli get --identifiers
```

See which modes a display supports:

```bash
betterdisplaycli get --name="VY229HF" --connectionModeListAll
```

After editing the config, restart:

```bash
launchctl kickstart -k gui/$(id -u)/com.ashiq.display-keeper
```

An invalid config file is ignored, and the built-in defaults are used (all
displays, 10-bit then 8-bit).

### Tips per monitor

- Some monitors only offer **10-bit RGB Full at lower refresh rates**. For
  example, the Titan Army P2710S Plus does 10-bit up to 200 Hz and 8-bit at
  240–275 Hz. The default `[10, 8]` handles this automatically.
- A monitor that only does 8-bit over HDMI is fine with `[8]`; this skips a
  pointless 10-bit attempt.

---

## Everyday use

There's nothing to do. Plug in, wake up, work.

Watch what it does live:

```bash
log stream --predicate 'subsystem == "com.ashiq.display-keeper"'
```

See what it did recently:

```bash
log show --last 1d --predicate 'subsystem == "com.ashiq.display-keeper"' --style compact
```

You can also filter for `display-keeper` in the **Console** app.

Typical log lines:

```
display-keeper 1.1 started
VY229HF: fixed 1920x1080 100.05Hz Fixed 8bit SDR RGB Limited ... -> ... RGB Full ...
VY229HF: in ... YCbCr 4:4:4 Limited ..., no reconnect or wake since; treating it as your choice and leaving it
P2710S: could not switch from ...; retrying after backoff
BetterDisplay is not reachable (is it running, with CLI integration on?); waiting
```

**Want a different color mode on purpose?** Pick it in BetterDisplay or System
Settings. It's kept until the next reconnect or wake. HDR is always left alone.
To keep a mode across reconnects too, set `"enabled": false` for that display
and restart.

**HiDPI** isn't managed by DisplayKeeper. macOS remembers the HiDPI choice per
display. To change it:

```bash
betterdisplaycli set --name="P2710S" --hiDPI=on
```

Switching HiDPI reconnects the display; DisplayKeeper then restores RGB Full.

---

## Troubleshooting

| Symptom | Check |
|---|---|
| Nothing gets fixed | Is BetterDisplay running? Look for "not reachable" in the log. Run `betterdisplaycli get --identifiers`. |
| A display stays washed out | Run `display-keeper --once`; it fixes the display right away. If the log says "treating it as your choice", the mode was changed by hand and that's expected. If `--once` says `skippedBackoff`, a switch failed recently; check that RGB Full exists for that refresh rate (`--connectionModeListAll`). Try a lower refresh rate or `"bitDepths": [8]`. |
| `unrecognized` in `--once` output | BetterDisplay's output wording changed. Nothing is touched; update the parser in `ConnectionMode.swift`. |
| Agent not running | `launchctl print gui/$(id -u)/com.ashiq.display-keeper`, then re-run `scripts/install.sh`. |
| Screen blinks once after wake | Expected: that's the switch to RGB Full. |
| Tests fail with `TestingMacros' not found` | A stale build cache with Command Line Tools. Use `scripts/test.sh`, which retries with a clean build. |

---

## Uninstall

```bash
~/Projects/display-keeper/scripts/uninstall.sh
```

This keeps your config. To remove it too:

```bash
~/Projects/display-keeper/scripts/uninstall.sh --purge
```

---

## Project layout

```
display-keeper/
├── Package.swift                         Swift package (macOS 14+)
├── Sources/
│   ├── DisplayKeeperCore/                all logic, fully unit-tested
│   │   ├── ConnectionMode.swift          parses BetterDisplay mode strings
│   │   ├── Policy.swift                  config + shouldFix() rule
│   │   ├── DisplayControl.swift          protocol + betterdisplaycli backend
│   │   └── Fixer.swift                   check, switch, verify, back off
│   └── display-keeper/main.swift         macOS events, timer, logging
├── Tests/DisplayKeeperCoreTests/         unit tests with a fake display
├── scripts/
│   ├── install.sh                        build, install, start
│   ├── uninstall.sh                      stop and remove
│   └── test.sh                           run tests (handles stale cache)
├── com.ashiq.display-keeper.plist.template   LaunchAgent (paths filled in on install)
└── config.example.json
```

**Design:** `main.swift` only listens for macOS events and decides *when* to
check. Everything that decides *what* to do lives in `DisplayKeeperCore`,
behind the `DisplayControl` protocol. That's why the tests run against a fake
display, with no monitor attached.

---

## Development

Run the tests:

```bash
./scripts/test.sh
```

Try a change without installing:

```bash
swift run display-keeper --once
```

Install it:

```bash
./scripts/install.sh
```

### Where to change things

| You want to… | Edit |
|---|---|
| Change which modes count as "wrong" | `shouldFix()` in `Policy.swift` |
| Add a config option | `DisplayPolicy` / `Config` in `Policy.swift` |
| Support a new BetterDisplay command | `DisplayControl.swift` (protocol + CLI backend) |
| React to a new macOS event | `main.swift` |

Add a test in `Tests/DisplayKeeperCoreTests/CoreTests.swift` for every
behavior change. The `FakeControl` class there simulates displays.

---

## Ideas for later

- Optional HiDPI enforcement per display (`"hiDPI": true` in the config).
- Preferred refresh rate per display.
- A macOS notification when a switch fails.
- Reload the config without a restart.
- A `pause` command, to keep a manual mode even across reconnects for a while.

---

## License

[MIT](LICENSE) © 2026 Gazi Ashiq
