# dongle-watch

Catches the moment the UD-USC1 LTE dongle's connection hangs, and records which hop broke.

Every few seconds it checks three hops and writes a line to `logs/dongle-watch.log` when one of them changes state. Each line also ends with the packet loss and average round trip to `1.1.1.1` and the dongle's signal at that moment, for example `loss=40% rtt=320ms rsrp=-105 rsrq=-17 sinr=10`. While nothing changes, it repeats the current state about once a minute with `tick` at the end, so signal drift still shows.

| Field   | What it checks                          |
| ------- | --------------------------------------- |
| `gw`    | The dongle itself, at `192.168.8.1`     |
| `net`   | The internet by IP: 5 pings to `1.1.1.1`, reported as `up`, `slow` (any loss, or average round trip of 500 ms or more; change the threshold with `SLOW_MS`) or `down` (all lost) |
| `dns`   | Name resolution for `example.com`, asked of `1.1.1.1` directly so a local DNS proxy's cache cannot hide an outage |
| `route` | Which Mac interface carries the default route |
| `rsrp`, `rsrq`, `sinr` | Signal strength (dBm), signal quality (dB) and signal-to-noise ratio (dB), read from the dongle's admin API. Closer to zero is better for RSRP and RSRQ; higher is better for SINR |

## When you are out

1. Plug in the dongle and wait for the LED to turn steady blue.
2. Open Terminal and start the watcher:

   ```bash
   cd ~/Developer/personal/dongle-watch
   make watch
   ```

3. Leave the Terminal window open and work as usual.
4. When the network hangs, note the time. Do not stop the watcher or unplug the dongle yet; wait about a minute so the log captures the whole hang.
5. Stop the watcher with Ctrl-C.
6. Show what was logged:

   ```bash
   make hangs
   ```

## Reading a hang

Find the line logged at the time of the hang:

| Line during the hang     | Where it broke                                                          |
| ------------------------ | ----------------------------------------------------------------------- |
| `gw=down`                | The dongle froze or rebooted                                            |
| `gw=up net=down`         | The carrier or radio side (povo, signal)                                |
| `gw=up net=slow`         | The carrier or radio side is losing packets or lagging                  |
| `gw=up net=up dns=down`  | DNS only, fixable on the Mac                                            |
| `route=en0`              | The Mac switched to Wi-Fi, so the dongle was not in use                 |
| `route=none`             | The Mac had no network at all                                           |
| `reboot:`                | The watchdog rebooted the dongle; see [Watchdog](#watchdog)             |

A line with `gw=down` right after you plug the dongle in is normal: it takes about a minute to boot.

Compare the signal fields across the hang. If RSRP and SINR fall when `net` turns `slow`, the radio side is the cause (location, band, building). If they hold steady while `net` degrades, the problem is in the dongle itself, such as heat.

## Watchdog

The UD-USC1 does not restart itself after a fault; the maker recommends monitoring it from the computer and restarting it. `make watchdog` runs the same watcher and also reboots the dongle when all of these hold:

1. **The dongle carries the default route**, so the Mac is actually using it. The dongle is recognised by its name, `UD-USC1`, in macOS's network hardware ports, so a Wi-Fi router that also sits at `192.168.8.1` is never rebooted by mistake.
2. **The dongle answers** at `192.168.8.1`, so it is up and reachable.
3. **The internet has been `slow` or `down` for 2 minutes** without a break.

It tries at most once every 10 minutes and writes a `reboot:` line to the log (or `reboot failed:` when the dongle did not confirm). The dongle is back online about a minute later. Override the timings with `WATCHDOG_AFTER` and `WATCHDOG_COOLDOWN` in seconds, for example `WATCHDOG_AFTER=60 make watchdog`.

The dongle's admin API accepts the reboot without a login, so the watchdog needs no password. It never calls the factory-reset endpoint.

## Commands

| Command      | What it does                               |
| ------------ | ------------------------------------------ |
| `make watch` | Start watching; Ctrl-C stops it            |
| `make watchdog` | Watch, and reboot the dongle after 2 minutes of bad internet |
| `make log`   | Show the full log                          |
| `make hangs` | Show only the lines where something went down or slow, or the dongle was rebooted (`tick` lines are left out) |
| `make clear` | Delete the log                             |

The log keeps growing across runs; each run begins with a `start` line.

## Settings

Set these in front of the command, for example `SLOW_MS=800 make watch`.

| Variable            | Default                  | What it sets |
| ------------------- | ------------------------ | ------------ |
| `LOG`               | `logs/dongle-watch.log`  | Where the log is written |
| `SLOW_MS`           | `500`                    | Average round trip, in ms, at which `net` counts as `slow` |
| `WATCHDOG`          | `0` (`1` with `make watchdog`) | `1` turns on the reboot watchdog |
| `WATCHDOG_AFTER`    | `120`                    | Seconds of bad internet before the watchdog reboots the dongle |
| `WATCHDOG_COOLDOWN` | `600`                    | Minimum seconds between two reboots |
