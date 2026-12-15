# Vendored bclm_loop

Third-party notices for the code in this directory:

- `bclm_loop` — Copyright (c) 2024 lslqtz, MIT License (see `LICENSE`).
- `bclm`, the project `bclm_loop` was forked from — Copyright (c) 2020 zackelia,
  MIT License (https://github.com/zackelia/bclm).

This directory is a source snapshot of the patched `bclm_loop` CLI used by
Battery Limiter. It is built as its own Swift package and the resulting binary is
embedded into `Battery Limiter.app/Contents/Resources/bclm_loop`.

- Upstream: https://github.com/lslqtz/bclm_loop
- Base commit: `59636b8` ("Support firmware SMC charge limits on macOS 15.8")
- Snapshot date: 2026-12-05
- Snapshot type: the working tree at that date, including uncommitted local
  changes (this is intentional: this machine runs a frozen version).

## Local changes included

- Firmware metadata mismatch falls back to software mode instead of aborting.
- `discharge` subcommand and forced-discharge cleanup.
- Correct CH0J/CH0I byte constants (0 = charge, 1 = discharge).
- SIGTERM/SIGINT handling in every operate mode, with cleanup that stops
  forced discharge and restores the software charge limit.
- Forced-discharge switch reset at startup.
- `/var/run/bclm_loop.status.json` status snapshot for GUI front-ends.
- `persist`/`isPersistent` queries the system launchd domain explicitly.
- Discharge stop/target handling no longer depends on AC state (CH0J makes
  macOS report "Battery Power" while the adapter is attached).
- Unplugging the adapter releases the software charge limit and drops the
  hysteresis state (software modes only), so plugging the charger back in
  charges again as soon as the battery is below the target.
- The status file reports the physical adapter state (`adapterPresent`), read
  from the SMC `AC-W` key, because the system state flips to "on battery" while
  a forced discharge detaches the adapter.
- The sleep-prevention assertion follows `ShouldPreventSleep`, so it is held
  while the adapter charges towards the limit or a forced discharge is running,
  and released on battery power.
- The pre-sleep charge limit write runs under `preSleepWriteTimeout`, so a
  stalled SMC no longer holds the system for the full 30 s acknowledgement
  window.

## Updating

This is a frozen, local-only copy; it is not synced automatically. To refresh
it from the working repository, re-run the rsync used to create it, then
review the diff before committing. Do not drop this file.

## Note on the vendored README

`vendor/bclm_loop/README.md` is kept as the upstream snapshot, so it still
says "This tool does not implement forced discharge" and warns that macOS 26
and above may not be supported. The forced-discharge subcommand, the status
file and the exit cleanup in this snapshot are local additions — see the
change list above. The upstream "macOS 26 and above" warning is about
macOS 26, not about macOS 15: the original bclm project is what stopped
working on macOS 15 because of kernel entitlement enforcement.

## Note on the upstream CI workflow

The upstream `.github/workflows/swift.yml` is not part of this snapshot: it
only ever ran for the upstream repository and a nested `.github` directory
has no effect on this repository. The vendored package is built locally by
`scripts/build-app.sh`, and its tests are run by `tools/bclm-loop-verify`.
