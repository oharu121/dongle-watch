# Plan: Show the background watchdog as dongle-watch.sh in Login Items

**Status:** Completed
**Date:** 2026-11-29

## Context

v0.2.0 made the watchdog run in the background through a launchd agent. After installing it, the owner looked in System Settings → General → Login Items & Extensions and found it listed under background activity ("Allow in the Background") as `bash`, from an unidentified developer. Nothing in that name says it is the dongle watchdog, so it looks like something to switch off, and switching it off silently stops the watchdog.

The owner also asked whether, since it is not listed under "Open at Login", it has to be started by hand after a restart. It does not: launchd loads agents from `~/Library/LaunchAgents` at every login. That list is for apps macOS opens at login, not for background agents, but nothing in the README said so.

## Approach

macOS names a background item that is not an app bundle after the program it launches: the first entry of the agent's `ProgramArguments`. The agent launched `/bin/bash` with the script as its argument, so the item was called `bash`.

Three ways were weighed. Launching the script directly costs one line, since it is already executable and starts with `#!/bin/bash`, and gives it its own name. A proper name and icon need a signed app bundle that the agent points at with `AssociatedBundleIdentifiers`, which means a build and signing step for a shell script; that is only worth it on the way to a menu bar app. Leaving it as `bash` works but invites the item to be switched off by mistake. The direct launch was chosen, and it was tried on the owner's Mac before being written up: after `make install` the item reads `dongle-watch.sh`, and the old `bash` row is gone.

## Changes

1. **`ProgramArguments` is the script itself.** `launchd/dongle-watch.plist.in` drops `/bin/bash` and lists only `@REPO@/dongle-watch.sh`, with a comment saying why. The process still runs under bash through the shebang; only the name macOS shows changes. The item is still marked as from an unidentified developer, since the script is not signed.
2. **README.** The "Automatic start" section says where the item appears in System Settings, under which name, why it is not under "Open at Login", why it is marked unidentified, and that turning its switch off stops the watchdog.
3. **CHANGELOG.** v0.2.1 entry, including that `make install` must be run again to pick up the new name.

## Files Modified

| File | Change |
| ---- | ------ |
| [launchd/dongle-watch.plist.in](https://github.com/oharu121/dongle-watch/blob/main/launchd/dongle-watch.plist.in) | `ProgramArguments` launches the script directly |
| [README.md](https://github.com/oharu121/dongle-watch/blob/main/README.md) | Where the background item appears and what its switch does |
| [CHANGELOG.md](https://github.com/oharu121/dongle-watch/blob/main/CHANGELOG.md) | v0.2.1 entry |

## Guard Rails

| Scenario | Behavior |
| -------- | -------- |
| Agent installed with v0.2.0 | Keeps showing as `bash` until `make install` is run again; CHANGELOG says so |
| Script loses its executable bit (e.g. copied without modes) | launchd cannot start it; `make status` reports installed but not running. The exec failure is likely logged by launchd in the system log (`log show --last 5m --predicate 'subsystem == "com.apple.xpc.launchd"'`) rather than in `logs/launchd.err`, which the script never got to write. Git tracks the file as `100755` |
| Owner switches the item off in System Settings | macOS stops it from starting; README says to leave it on |
| `make install` while a manual watcher runs | Still refuses: the agent's process command line is still `/bin/bash …/dongle-watch.sh`, which the foreground check expects |

## Verification

1. `make lint` prints `Lint passed.`
2. `make install`, then `make status` shows `running (pid N)` and `~/Library/LaunchAgents/dongle-watch.plist` has the script path as the only `ProgramArguments` entry.
3. System Settings → General → Login Items & Extensions lists `dongle-watch.sh` under background activity and no `bash` item.
4. After a restart, without running anything, `make status` shows `running (pid N)`.

## Breaking Changes

None. An agent installed with v0.2.0 keeps working; run `make install` again to rename it.
