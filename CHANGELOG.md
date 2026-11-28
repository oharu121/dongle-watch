# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.1.0] - 2026-11-28

### Added

- Logs which hop breaks when the dongle hangs: the dongle itself, the internet by IP, and DNS, plus which interface carries the default route.
- Reports the internet as `up`, `slow` or `down` from five pings, with packet loss and average round trip on every line.
- Ends every line with the dongle's signal strength, quality and signal-to-noise ratio (`rsrp`, `rsrq`, `sinr`), or `signal=?` when the dongle does not answer.
- Writes a line at least once a minute, so signal drift shows even while nothing changes state.
- `make watchdog` reboots the dongle after two minutes of bad internet while the Mac is using it, at most once every ten minutes, and logs each reboot.
- `SLOW_MS`, `WATCHDOG_AFTER` and `WATCHDOG_COOLDOWN` settings, described in the README.

### Changed

- DNS is checked against `1.1.1.1` directly, so a local DNS proxy's cache can no longer report DNS as up during an outage.
- `make hangs` also shows `slow` lines and watchdog reboots.

[Unreleased]: https://github.com/oharu121/dongle-watch/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/oharu121/dongle-watch/releases/tag/v0.1.0
