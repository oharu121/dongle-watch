# dongle-watch

Catches the moment the UD-USC1 LTE dongle's connection hangs, and records which hop broke.

Every few seconds it checks three hops and writes a line to `logs/dongle-watch.log` only when one of them changes state. Each line also ends with the packet loss and average round trip to `1.1.1.1` at that moment, for example `loss=40% rtt=320ms`.

| Field   | What it checks                          |
| ------- | --------------------------------------- |
| `gw`    | The dongle itself, at `192.168.8.1`     |
| `net`   | The internet by IP: 5 pings to `1.1.1.1`, reported as `up`, `slow` (any loss, or average round trip of 500 ms or more) or `down` (all lost) |
| `dns`   | Name resolution for `example.com`, asked of `1.1.1.1` directly so a local DNS proxy's cache cannot hide an outage |
| `route` | Which Mac interface carries the default route |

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

A line with `gw=down` right after you plug the dongle in is normal: it takes about a minute to boot.

## Commands

| Command      | What it does                               |
| ------------ | ------------------------------------------ |
| `make watch` | Start watching; Ctrl-C stops it            |
| `make log`   | Show the full log                          |
| `make hangs` | Show only the lines where something was down or slow |
| `make clear` | Delete the log                             |

The log keeps growing across runs; each run begins with a `start` line.
