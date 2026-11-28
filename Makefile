LOG := logs/dongle-watch.log

.PHONY: watch watchdog log hangs clear

## Start watching the connection (Ctrl-C to stop)
watch:
	@bash ./dongle-watch.sh

## Watch, and reboot the dongle after 2 minutes of bad internet (Ctrl-C to stop)
watchdog:
	@WATCHDOG=1 bash ./dongle-watch.sh

## Show the full log
log:
	@cat $(LOG) 2>/dev/null || echo "No log yet. Run: make watch"

## Show only lines where something went down or slow, or the dongle was rebooted
hangs:
	@grep -E "start|=down|=slow|route=en0|route=none|reboot" $(LOG) 2>/dev/null | grep -v " tick$$" || echo "No hangs logged."

## Delete the log
clear:
	@rm -f $(LOG) && echo "Log cleared."
