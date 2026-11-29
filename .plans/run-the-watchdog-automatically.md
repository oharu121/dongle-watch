# Plan: Run the watchdog automatically when the dongle is plugged in

**Status:** Completed
**Date:** 2026-11-29

## Context

The watchdog only ran while `make watchdog` was open in a Terminal window, so it had to be started by hand after every plug-in, and it was easy to forget. The goal was that plugging in the dongle is enough: the watchdog is already running, and a notification says so, so there is never a doubt whether it is on.

A menu bar app was considered first. It would show status at a glance, but it means an Xcode project, signing and rebuilds for what is a shell script. The owner's actual need was smaller: start without a Terminal, and know that it started. A background job alone would leave them with "no clue whether the script is running", so visibility had to come with it.

## Approach

Three ways were weighed:

1. **A launchd agent plus notifications** (chosen). A per-user LaunchAgent starts the script at login and keeps it alive; the script idles while the dongle is absent and posts a macOS notification on plug-in, unplug and every reboot attempt. No dependencies. Its weakness is that there is nothing to glance at later in the session, which `make status` covers.
2. **A launchd agent plus a SwiftBar plugin.** An always-visible menu bar icon, but it needs a third-party app. Deferred: it can sit on top of this agent unchanged.
3. **An own SwiftUI menu bar app**, following the owner's `meeting-memo-macos` pattern. Most polish, most work. Overkill for now.

The script already found the dongle by its `UD-USC1` hardware port for the watchdog, so detecting a plug-in reuses that lookup rather than adding a new mechanism. Current launchd practice shaped the agent: `launchctl bootstrap`/`bootout` instead of the deprecated `load`/`unload`; `KeepAlive` only on a crash with a 30-second `ThrottleInterval`, since a short throttle turns a startup failure into a restart loop that launchd eventually gives up on; and notifications through `osascript` from a per-user agent, with the text passed as arguments rather than built into AppleScript source.

## Changes

1. **Auto mode in `dongle-watch.sh`.** With `AUTO=1`, each loop first checks `dongle_present()`: the dongle's device (found from the `UD-USC1` hardware port by `dongle_device()`) exists in `ifconfig`. The device name is cached in `DEV`, and `networksetup` runs again only when the cached device stops answering, since it is slow and the loop runs every few seconds; `dongle_in_use()` reuses the cached name too. While absent the loop sleeps 5 seconds and logs nothing. On absent → present it logs `plugged <dev>` and resets `prev` and `bad_since`, so a new plug-in starts clean; on present → absent it logs `unplugged`. The `start` line now also reports `auto=`.
2. **Notifications.** `notify <title> <message>` posts a macOS notification through `osascript` when `NOTIFY=1`, for plug-in ("Watching UD-USC1"), unplug, `reboot:` and `reboot failed:`. Title and body go in as `argv`.
3. **`DONGLE_PORT` is overridable**, which also lets the absent path be tested without unplugging anything.
4. **LaunchAgent template** `launchd/dongle-watch.plist.in`: label `dongle-watch`, `/bin/bash <repo>/dongle-watch.sh` with `WATCHDOG=1 AUTO=1 NOTIFY=1` and an explicit `PATH`, `RunAtLoad`, `KeepAlive { SuccessfulExit = false }`, `ThrottleInterval 30`, stdout to `/dev/null` (the script writes its own log) and stderr to `logs/launchd.err`.
5. **Makefile targets.** `make install` fills in the template, lints it with `plutil -lint`, boots out any old copy, waits until it is gone, and bootstraps it into `gui/<uid>`. `make uninstall` boots it out and removes the plist. `make status` says running (with PID), installed but not running, or not installed, plus the last log line. `make watch` and `make watchdog` refuse to start while the agent is loaded, and `make install` refuses while a watcher started by hand is running (any top-level `bash … dongle-watch.sh` process other than the agent's own); the code review caught that the guard first worked in one direction only. `make status` also reports a plist left on disk by a failed install as "installed but not loaded". `make hangs` also matches `plugged` lines. `make lint` runs `bash -n` and shellcheck on the shell scripts, using `shellcheck` from PATH or else `uvx --from shellcheck-py`, so the release flow no longer needs Node tooling.
6. **README** gains an "Automatic start" section (notifications, the Script Editor permission, status, turning it off, re-installing after moving the repo), new rows in Commands, Settings and the hang table; **CHANGELOG** records it under v0.2.0.

## Files Modified

| File | Change |
| ---- | ------ |
| [dongle-watch.sh](https://github.com/oharu121/dongle-watch/blob/main/dongle-watch.sh) | Auto mode with cached device lookup, `plugged`/`unplugged` lines, notifications, overridable `DONGLE_PORT` |
| [launchd/dongle-watch.plist.in](https://github.com/oharu121/dongle-watch/blob/main/launchd/dongle-watch.plist.in) | New LaunchAgent template |
| [Makefile](https://github.com/oharu121/dongle-watch/blob/main/Makefile) | `install`, `uninstall`, `status`, `lint`; guard on `watch`/`watchdog`; `hangs` matches `plugged` |
| [README.md](https://github.com/oharu121/dongle-watch/blob/main/README.md) | Automatic start section, Commands, Settings and hang-table rows |
| [CHANGELOG.md](https://github.com/oharu121/dongle-watch/blob/main/CHANGELOG.md) | v0.2.0 entry |

## Guard Rails

| Scenario | Behavior |
| -------- | -------- |
| `make install` run twice | The old job is booted out and awaited before the new bootstrap; without the wait launchd answered "Bootstrap failed: 5: Input/output error" |
| `make watchdog` run out of habit while the agent is installed | Refuses with a pointer to `make status` / `make uninstall`, so two watchers never share the log or run separate reboot timers |
| `make install` while a `make watchdog` is still open in a Terminal | Refuses and names the PID to stop first |
| Dongle drops off USB during its own reboot | May log `unplugged`/`plugged` and notify after "Rebooted…"; the reboot cooldown is kept, since `last_reboot` is not reset on plug-in. README explains it |
| Script crashes or fails at startup | launchd restarts it at most every 30 seconds; the reason lands in `logs/launchd.err`, which `make status` points to |
| Dongle unplugged all day | Loop checks every 5 seconds and writes nothing |
| Notifications not allowed for Script Editor, or Focus is on | Notifications do not show; logging and the watchdog are unaffected. README says where to allow them |
| Repo moved | The agent still points at the old path; README says to run `make install` again |
| Wi-Fi router at `192.168.8.1` | Unchanged: the dongle is still matched by its hardware port, never by address |

## Verification

1. `make lint` prints `Lint passed.`
2. `DONGLE_PORT=nope AUTO=1 LOG=/tmp/a.log bash ./dongle-watch.sh` for 10 seconds logs only the `start` line.
3. With the dongle plugged in, `AUTO=1 LOG=/tmp/b.log bash ./dongle-watch.sh` logs `start`, `plugged en8`, then state lines.
4. `make install`, then `make status` shows `running (pid N)` and the log shows `start watchdog=1 auto=1` and `plugged`. A second `make install` succeeds and leaves one agent process.
5. `make watchdog` while installed refuses with exit code 2; `make install` while a `make watchdog` runs in a Terminal refuses and names its PID.
6. `make uninstall`, then `make status` says not installed and no agent process remains.
7. By hand: unplug and replug the dongle; both notifications appear and `make hangs` shows `unplugged` then `plugged`.

## Breaking Changes

None. `make watch` and `make watchdog` behave as before unless the background watchdog is installed, in which case they refuse to start.
