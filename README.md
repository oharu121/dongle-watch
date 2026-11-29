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

With the [automatic start](#automatic-start) installed, plugging in the dongle is enough: a notification says "Watching UD-USC1", and the watchdog runs until you unplug it. When the network hangs, note the time and check `make hangs` a minute later.

Without it:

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
| `plugged`, `unplugged`   | The dongle was plugged in or out; see [Automatic start](#automatic-start) |

A line with `gw=down` right after you plug the dongle in is normal: it takes about a minute to boot.

Compare the signal fields across the hang. If RSRP and SINR fall when `net` turns `slow`, the radio side is the cause (location, band, building). If they hold steady while `net` degrades, the problem is in the dongle itself, such as heat.

## Watchdog

The UD-USC1 does not restart itself after a fault; the maker recommends monitoring it from the computer and restarting it. `make watchdog` runs the same watcher and also reboots the dongle when all of these hold:

1. **The dongle carries the default route**, so the Mac is actually using it. The dongle is recognised by its name, `UD-USC1`, in macOS's network hardware ports, so a Wi-Fi router that also sits at `192.168.8.1` is never rebooted by mistake.
2. **The dongle answers** at `192.168.8.1`, so it is up and reachable.
3. **The internet has been `slow` or `down` for 2 minutes** without a break.

It tries at most once every 10 minutes and writes a `reboot:` line to the log (or `reboot failed:` when the dongle did not confirm). The dongle is back online about a minute later. Override the timings with `WATCHDOG_AFTER` and `WATCHDOG_COOLDOWN` in seconds, for example `WATCHDOG_AFTER=60 make watchdog`.

The dongle's admin API accepts the reboot without a login, so the watchdog needs no password. It never calls the factory-reset endpoint.

## Automatic start

`make install` runs the watchdog in the background from now on, with no Terminal window. A per-user launchd agent (`~/Library/LaunchAgents/dongle-watch.plist`) starts it at login and restarts it if it crashes. While the dongle is unplugged it only checks every 5 seconds whether it has been plugged in, and writes nothing to the log.

It tells you what it does with macOS notifications:

| Notification | When |
| ------------ | ---- |
| Watching UD-USC1 | The dongle was plugged in and the watchdog started on it |
| UD-USC1 unplugged, stopped watching | The dongle was unplugged |
| Rebooted UD-USC1 after … of bad internet | The watchdog rebooted the dongle |
| Tried to reboot UD-USC1, but it did not answer | A reboot attempt failed |

The notifications are posted through AppleScript, so macOS shows them under **Script Editor**. If none appear, open System Settings → Notifications → Script Editor and allow them; a Focus mode also hides them.

In System Settings → General → Login Items & Extensions it is listed as `dongle-watch.sh` under background activity ("Allow in the Background"), not under "Open at Login": launchd starts it at every login on its own. macOS marks it as from an unidentified developer because the script is not signed. Leave its switch on; turning it off stops the watchdog from starting.

`make status` says whether it is running and shows the last log line. `make uninstall` turns it off; `make install` turns it on again. While it is installed, `make watch` and `make watchdog` refuse to start, and `make install` refuses while a watcher started by hand is running, so two watchers never share the log. If it is installed but not running, `logs/launchd.err` holds the reason.

If the dongle drops off USB while it reboots, an "unplugged" notification and a `plugged` line may follow a reboot. That is the reboot, not you unplugging it; the watchdog's 10-minute cooldown still holds.

The agent points at this folder, so run `make install` again after moving the repo.

## Commands

| Command      | What it does                               |
| ------------ | ------------------------------------------ |
| `make watch` | Start watching; Ctrl-C stops it            |
| `make watchdog` | Watch, and reboot the dongle after 2 minutes of bad internet |
| `make install` | Run the watchdog in the background whenever the dongle is plugged in; see [Automatic start](#automatic-start) |
| `make uninstall` | Stop and remove the background watchdog |
| `make status` | Say whether the background watchdog is running, and show the last log line |
| `make log`   | Show the full log                          |
| `make hangs` | Show only the lines where something went down or slow, the dongle was plugged in or out, or it was rebooted (`tick` lines are left out) |
| `make clear` | Delete the log                             |
| `make lint`  | Check the scripts with `bash -n` and shellcheck (uses `shellcheck` on PATH, else `uvx`) |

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
| `AUTO`              | `0` (`1` with `make install`) | `1` idles while the dongle is unplugged and logs `plugged`/`unplugged` |
| `NOTIFY`            | `0` (`1` with `make install`) | `1` posts a notification on plug-in, unplug and every reboot attempt |
| `DONGLE_PORT`       | `UD-USC1`                | The dongle's name among macOS's network hardware ports |

The background watchdog takes its settings from `launchd/dongle-watch.plist.in`; edit them there and run `make install` again.
