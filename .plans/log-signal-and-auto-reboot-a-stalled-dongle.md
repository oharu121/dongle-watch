# Plan: Log signal and auto-reboot a stalled dongle

**Status:** Completed
**Date:** 2026-11-28

## Context

The UD-USC1 follows one pattern: it works for a while after being plugged in or reconnected, then degrades to roughly 25% packet loss and over a second of latency, while the dongle itself still answers in about 1 ms. A factory reset, an APN IP-type change and a firmware down/upgrade each brought it back only briefly. The firmware's "failed update" log turned out to be harmless: I-O DATA's update script ends by setting permissions on `/data/mobileap_cfg.xml`, which this dongle does not have, after every file has already been written.

That left two suspects the watcher could not tell apart: the radio link to the cell tower, or the dongle itself (heat). I-O DATA's manual says heavy use can heat the dongle into slowing down or stopping, and SORACOM's product page adds that it never restarts itself and that the host should monitor it and restart it periodically.

## Approach

The dongle's admin page is a set of static HTML and JavaScript files calling a small JSON API. Reading that JavaScript showed that `/action/GetRFParameters` (signal readings) and `/action/reboot` both answer without a login, as long as each POST carries the CSRF token from `/goform/x_csrf_token`. So the watcher can read the signal and reboot the dongle with `curl` alone: no password, no browser, no dependency.

Signal logging comes first because it explains the degradation rather than treating it. If RSRP and SINR fall when `net` turns `slow`, the radio side is at fault; if they hold steady, the dongle is. The reboot is the maker-recommended treatment, kept opt-in behind `make watchdog` so a plain `make watch` never drops the connection.

A login-based design was considered and dropped: three wrong logins in a row factory-reset the dongle, and the endpoints the watcher needs do not require one.

## Changes

1. **Signal on every line.** `signal()` calls `/action/GetRFParameters` through a new `api()` helper and appends `rsrp=<dBm> rsrq=<dB> sinr=<dB>` to each log line, or `signal=?` when the dongle does not answer.
2. **Heartbeat.** A line is written when a state word changes and at least once every 60 seconds (`HEARTBEAT`), so signal drift shows even while the state holds.
3. **CSRF-aware API helper.** `api()` fetches a token from `/goform/x_csrf_token` into a temporary cookie jar (removed on exit) and POSTs to the given path with `X-Csrf-Token`.
4. **Watchdog.** With `WATCHDOG=1`, the script tracks how long the internet has been `slow` or `down` while the dongle answers and carries the default route. After `WATCHDOG_AFTER` seconds (default 120) it POSTs `/action/reboot` and logs `reboot: internet bad for <n>s`, at most once per `WATCHDOG_COOLDOWN` seconds (default 600). The dongle's interface is found by its `192.168.8.x` address, so no `en8` is hard-coded.
5. **`SLOW_MS` overridable** from the environment, which made it possible to force the watchdog in testing.
6. **`make watchdog`** target, `make hangs` now also matches `reboot` lines, and README sections on the signal fields, how to read them during a hang, the watchdog, and a Settings table of every environment variable with its default.
7. **`.gitignore`** now ignores `.claude`.

## Files Modified

| File | Change |
| ---- | ------ |
| [dongle-watch.sh](https://github.com/oharu121/dongle-watch/blob/main/dongle-watch.sh) | Signal readings, heartbeat line, CSRF-aware `api()`, opt-in reboot watchdog, overridable `SLOW_MS` |
| [Makefile](https://github.com/oharu121/dongle-watch/blob/main/Makefile) | New `watchdog` target; `hangs` also matches `reboot` lines |
| [README.md](https://github.com/oharu121/dongle-watch/blob/main/README.md) | Signal fields, how to read them in a hang, Watchdog section, Settings table, `make watchdog` row |
| [CHANGELOG.md](https://github.com/oharu121/dongle-watch/blob/main/CHANGELOG.md) | New, Keep a Changelog format, first entry v0.1.0 |
| [.gitignore](https://github.com/oharu121/dongle-watch/blob/main/.gitignore) | Ignores `.claude` |

## Guard Rails

| Scenario | Behavior |
| -------- | -------- |
| Dongle unplugged or rebooting | `gw=down`, signal is not queried, line shows `signal=?`, watchdog does not arm |
| Wi-Fi carries the default route | Watchdog does not arm, because the Mac is not using the dongle |
| Internet stays bad after a reboot | No second reboot until `WATCHDOG_COOLDOWN` (10 min) has passed |
| Dongle refuses the reboot or does not answer | Logs `reboot failed: dongle refused or did not answer`; tries again after another `WATCHDOG_AFTER` of bad internet |
| `make watch` (no watchdog) | Never calls `/action/reboot`; the interface lookup is skipped entirely |
| Watchdog and factory reset | The script never calls `/goform/reset` |

## Verification

1. `make watch` with the dongle plugged in: every line ends in `rsrp= rsrq= sinr=`, and a line appears at least once a minute.
2. Forced watchdog, with the dongle as the main connection: `WATCHDOG=1 WATCHDOG_AFTER=10 SLOW_MS=1 bash ./dongle-watch.sh` logs `reboot: internet bad for 12s`, the dongle goes `gw=down` and returns in under a minute, and no second reboot follows within 10 minutes. (Run on 2026-11-28: reboot at 12 s, back in about 50 s.)
3. Real use: `make watchdog` until the internet degrades, then `make log` and compare the signal fields around `net=slow` and any `reboot:` line.

## Breaking Changes

None. Log lines gain fields at the end and a heartbeat line appears each minute; the existing fields and `make hangs` filter are unchanged.
