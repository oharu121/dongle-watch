LOG := logs/dongle-watch.log

.PHONY: watch log hangs clear

## Start watching the connection (Ctrl-C to stop)
watch:
	@bash ./dongle-watch.sh

## Show the full log
log:
	@cat $(LOG) 2>/dev/null || echo "No log yet. Run: make watch"

## Show only lines where something was down or slow
hangs:
	@grep -E "start|=down|=slow|route=en0|route=none" $(LOG) 2>/dev/null || echo "No hangs logged."

## Delete the log
clear:
	@rm -f $(LOG) && echo "Log cleared."
