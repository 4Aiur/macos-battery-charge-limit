# Battery Limiter for macOS

**Charging cap for MacBook**

![Battery Limiter panel, Chinese and English](docs/images/hero.png)

> Apple Silicon · macOS 14+ · SwiftUI

[![License: GPL-3.0](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)

[中文 README](README.zh-CN.md)

## Features

- **Charge limit 40–80%** — charging stops at your limit.
- **Quick discharge** — drain the battery to the target while the charger stays plugged in; stops by itself at the target.
- **Stop charging before sleep** — charging stops just before the Mac sleeps, so a closed lid cannot overshoot the limit.
- **Keep awake** — `caffeinate` keeps the Mac awake, with an optional timeout.
- **Battery health** — full-charge capacity vs. design capacity, cycle count and pack temperature.
- **Menu bar** — a little cat that runs while discharging and stands still otherwise.
- **Launch at login** — register a login item for the menu bar app (the engine itself already starts with the system).
- **English and Chinese** — follows the system language by default, switchable in the panel.

No network, no telemetry.

## Compatibility

| macOS | Status |
| --- | --- |
| 14.0 – 15.6 | Expected to work, not tested on real hardware |
| 15.7.x | **Tested** (15.7.5, software mode / CHTE) |
| 15.8 – 26.3 | Logic covered, but there is no macOS 26 hardware to test on |
| **26.4 and later** | **Not needed** — Apple ships its own charge limit (*System Settings → Battery*). Only quick discharge is still unique to this tool. |

Intel Macs are not supported. See [docs/compatibility.md](docs/compatibility.md) for the full matrix.

## Install

1. Turn **Optimized Battery Charging** off in *System Settings → Battery → Battery Health*, otherwise the operating system and the daemon fight over the same switch.

2. You need: Apple Silicon, macOS 14+, Swift 6.x (the Command Line Tools are enough — a full Xcode install is not required).

```sh
git clone https://github.com/4Aiur/macos-battery-charge-limit.git
cd macos-battery-charge-limit
bash scripts/build-app.sh
open "dist/Battery Limiter.app"
```

3. Move the app to `/Applications`, then press **Enable engine** in the panel and enter your password once. No pre-built binaries are published — an unsigned app would be blocked by Gatekeeper, so everyone builds their own. Toolchain and troubleshooting: [docs/building.md](docs/building.md).

### Advanced usage

- The app keeps a fixed 5% margin: with a limit of 65% the Mac charges to 65% and charges again at 60%. For a wider band use the CLI — enabling or reinstalling the engine links the bundled `bclm_loop` into `/usr/local/bin`, so this command works right away:

```sh
sudo bclm_loop persist 80 30     # 50%–80%
```

- If the Mac is plugged in but not charging, run `sudo smc -k CH0J -w 00` or reboot.

## Uninstall

1. Press **Stop** in the panel (this releases the charge limit).
2. Quit the app and delete the `.app`.
3. Remove the CLI link and the status file:

```sh
sudo rm -f /usr/local/bin/bclm_loop /var/run/bclm_loop.status.json
```

## Credits

- [bclm_loop](https://github.com/lslqtz/bclm_loop) by lslqtz — **MIT** — the CLI that does the real work.
- [bclm](https://github.com/zackelia/bclm) by zackelia — **MIT** — the project bclm_loop was forked from.
- [ChargeWatch](https://github.com/TY-teo/ChargeWatching) by TY-teo — **MIT** — the power telemetry approach (instantaneous voltage × current, energy conservation, and reading the physical adapter state from the SMC `AC-W` key) follows its design.
