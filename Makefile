LOG := logs/dongle-watch.log
LABEL := dongle-watch
PLIST := $(HOME)/Library/LaunchAgents/$(LABEL).plist
DOMAIN := gui/$(shell id -u)
# Succeeds while launchd has the background watchdog loaded.
JOB_LOADED = launchctl print $(DOMAIN)/$(LABEL) >/dev/null 2>&1

SHELL_FILES := dongle-watch.sh .claude/skills/release/release-guard.sh
# A shellcheck on PATH (brew install shellcheck) wins; else uv fetches the prebuilt binary.
SHELLCHECK := $(shell command -v shellcheck 2>/dev/null || echo uvx --from shellcheck-py shellcheck)

.PHONY: watch watchdog install uninstall status log hangs clear lint

# Stops a foreground run while the background watchdog is installed, so two
# watchers never write the same log or reboot the dongle on separate timers.
REFUSE_IF_INSTALLED = @if $(JOB_LOADED); then \
	  echo "The background watchdog is installed (make status). Remove it first: make uninstall"; exit 1; fi

# Prints the PIDs of watchers started by hand: top-level bash processes running
# the script, other than the background job's own. Their subshells share the
# command line, so a process whose parent is also a watcher is skipped. The
# [d] keeps this awk, and the shell running it, from matching themselves.
FOREGROUND_PIDS = agent=$$(launchctl print $(DOMAIN)/$(LABEL) 2>/dev/null | awk '$$1 == "pid" { print $$3 }'); \
	ps -axo pid=,ppid=,command= | awk -v agent="$$agent" \
	  '/bash .*[d]ongle-watch\.sh/ { p[$$1] = $$2 } END { for (i in p) if (!(p[i] in p) && i != agent) print i }'

## Start watching the connection (Ctrl-C to stop)
watch:
	$(REFUSE_IF_INSTALLED)
	@bash ./dongle-watch.sh

## Watch, and reboot the dongle after 2 minutes of bad internet (Ctrl-C to stop)
watchdog:
	$(REFUSE_IF_INSTALLED)
	@WATCHDOG=1 bash ./dongle-watch.sh

## Run the watchdog in the background from login on, whenever the dongle is plugged in
install:
	@pids=$$($(FOREGROUND_PIDS)); if [ -n "$$pids" ]; then \
	  echo "A watcher started by hand is running (pid $$pids). Stop it with Ctrl-C first."; exit 1; fi
	@mkdir -p logs $(dir $(PLIST))
	@sed -e 's|@REPO@|$(CURDIR)|g' -e 's|@LABEL@|$(LABEL)|g' launchd/$(LABEL).plist.in > $(PLIST)
	@plutil -lint -s $(PLIST)
	@# bootout returns before the old job is gone, and bootstrapping over it fails with error 5.
	@launchctl bootout $(DOMAIN)/$(LABEL) 2>/dev/null || true
	@for i in 1 2 3 4 5 6 7 8 9 10; do $(JOB_LOADED) || break; sleep 0.5; done
	@launchctl bootstrap $(DOMAIN) $(PLIST)
	@echo "Installed. The watchdog now starts on its own; check it with: make status"

## Stop the background watchdog and remove it
uninstall:
	@launchctl bootout $(DOMAIN)/$(LABEL) 2>/dev/null || true
	@rm -f $(PLIST)
	@echo "Uninstalled."

## Say whether the background watchdog is running, and show the last log line
status:
	@if ! out=$$(launchctl print $(DOMAIN)/$(LABEL) 2>/dev/null); then \
	  if [ -f $(PLIST) ]; then echo "installed but not loaded (run: make install)"; \
	  else echo "not installed (run: make install)"; fi; \
	elif pid=$$(echo "$$out" | awk '$$1 == "pid" { print $$3 }'); [ -n "$$pid" ]; then \
	  echo "running (pid $$pid)"; \
	else \
	  echo "installed but not running (see logs/launchd.err)"; \
	fi
	@tail -n1 $(LOG) 2>/dev/null || true

## Show the full log
log:
	@cat $(LOG) 2>/dev/null || echo "No log yet. Run: make watch"

## Show only lines where something went down or slow, the dongle came or went, or it was rebooted
hangs:
	@grep -E "start|plugged|=down|=slow|route=en0|route=none|reboot" $(LOG) 2>/dev/null | grep -v " tick$$" || echo "No hangs logged."

## Check the shell scripts: syntax with bash -n, then shellcheck (any finding fails)
lint:
	@for f in $(SHELL_FILES); do bash -n "$$f" || exit 1; done
	@$(SHELLCHECK) $(SHELL_FILES)
	@echo "Lint passed."

## Delete the log
clear:
	@rm -f $(LOG) && echo "Log cleared."
