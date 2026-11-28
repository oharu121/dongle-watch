#!/bin/bash
# Logs state changes of three hops, so a hang shows where it breaks:
#   gw  = dongle itself (192.168.8.1)
#   net = internet by IP (1.1.1.1): up, slow (some loss or high RTT), down
#   dns = name resolution (example.com), asked of 1.1.1.1 directly so a
#         local DNS proxy's cache can't hide an outage
# A line is written when a state word changes, and about once a minute in
# between (ending in "tick"); each line carries loss%, avg RTT and the
# dongle's signal (RSRP/RSRQ/SINR).
#
# With WATCHDOG=1 it also reboots the dongle when the internet has been bad
# for WATCHDOG_AFTER seconds while the Mac is using it. The UD-USC1 never
# restarts itself, and its admin API takes a reboot without a login.
LOG="${LOG:-$(dirname "$0")/logs/dongle-watch.log}"
DONGLE=192.168.8.1
DONGLE_PORT=UD-USC1   # the dongle's name under macOS Network hardware ports
HEARTBEAT=60

# Prints $1 when it is a whole number, else the default $2.
number_or() { case $1 in '' | *[!0-9]*) echo "$2" ;; *) echo "$1" ;; esac; }
SLOW_MS=$(number_or "$SLOW_MS" 500)
WATCHDOG="${WATCHDOG:-0}"
WATCHDOG_AFTER=$(number_or "$WATCHDOG_AFTER" 120)
WATCHDOG_COOLDOWN=$(number_or "$WATCHDOG_COOLDOWN" 600)
mkdir -p "$(dirname "$LOG")"
JAR=$(mktemp -t dongle-watch)
trap 'rm -f "$JAR"' EXIT

# Prints "<loss%> <avg ms>" for 5 pings to $1; avg is "-" when none came back.
probe() {
  ping -c5 -i0.2 -t3 "$1" 2>/dev/null | awk '
    /packet loss/ { for (i = 1; i <= NF; i++) if ($i ~ /%/) loss = int($i) }
    /round-trip/  { split($4, r, "/"); avg = int(r[2]) }
    END { print (loss == "" ? 100 : loss), (avg == "" ? "-" : avg) }'
}

# Calls the dongle's admin API: every call is a POST carrying a CSRF token,
# which the dongle hands out from /goform/x_csrf_token.
api() {
  local token
  token=$(curl -s -m3 -c "$JAR" -b "$JAR" -D - -o /dev/null "http://$DONGLE/goform/x_csrf_token" |
    awk -F': ' 'tolower($1) == "x-csrf-token" { sub(/\r/, "", $2); print $2 }')
  [ -n "$token" ] || return 1
  curl -s -m5 -c "$JAR" -b "$JAR" -X POST -H "Content-Type: application/json" \
    -H "X-Csrf-Token: $token" "http://$DONGLE$1"
}

# Prints "rsrp=<dBm> rsrq=<dB> sinr=<dB>", or "signal=?" when the dongle won't say.
signal() {
  api /action/GetRFParameters 2>/dev/null | sed -nE \
    's/.*"rsrp":(-?[0-9]+).*"rsrq":(-?[0-9]+).*"sinr":(-?[0-9]+).*/rsrp=\1 rsrq=\2 sinr=\3/p' |
    grep . || echo "signal=?"
}

log() { echo "$(date '+%F %T') $*" | tee -a "$LOG"; }

# Succeeds when the default route runs over the dongle's own port, and so does
# the route to $DONGLE. Matching by port name rather than by 192.168.8.x keeps
# a Wi-Fi router on the same subnet from being taken for the dongle.
dongle_in_use() {
  local port
  port=$(networksetup -listallhardwareports 2>/dev/null |
    awk -v name="Hardware Port: $DONGLE_PORT" '$0 == name { getline; print $2 }')
  [ -n "$port" ] && [ "$1" = "$port" ] &&
    [ "$(route -n get "$DONGLE" 2>/dev/null | awk '/interface:/{print $2}')" = "$port" ]
}

prev=""; last_line=0; bad_since=0; last_reboot=0
log "start watchdog=$WATCHDOG"
while true; do
  now=$(date +%s)
  gw=down; dns=down
  ping -c1 -t2 "$DONGLE" >/dev/null 2>&1 && gw=up
  read -r loss rtt <<<"$(probe 1.1.1.1)"
  if [ "$loss" -ge 100 ]; then net=down
  elif [ "$loss" -gt 0 ] || [ "$rtt" -ge "$SLOW_MS" ]; then net=slow
  else net=up
  fi
  [ -n "$(dig @1.1.1.1 +time=2 +tries=1 +short example.com 2>/dev/null)" ] && dns=up
  route=$(route -n get default 2>/dev/null | awk '/interface:/{print $2}')
  state="gw=$gw net=$net dns=$dns route=${route:-none}"
  tick=""
  [ "$state" = "$prev" ] && tick=" tick"
  if [ -z "$tick" ] || [ $((now - last_line)) -ge "$HEARTBEAT" ]; then
    sig="signal=?"
    [ "$gw" = up ] && sig=$(signal)
    log "$state loss=${loss}% rtt=${rtt}ms $sig$tick"
    prev="$state"; last_line=$now
  fi

  # Watchdog: only while the dongle answers and carries the default route.
  if [ "$WATCHDOG" = 1 ]; then
    if [ "$gw" = up ] && [ "$net" != up ] && dongle_in_use "$route"; then
      [ "$bad_since" -eq 0 ] && bad_since=$now
    else
      bad_since=0
    fi
    if [ "$bad_since" -gt 0 ] &&
       [ $((now - bad_since)) -ge "$WATCHDOG_AFTER" ] &&
       [ $((now - last_reboot)) -ge "$WATCHDOG_COOLDOWN" ]; then
      # The cooldown starts on every attempt: a dongle that begins rebooting
      # before it answers would otherwise be rebooted again in WATCHDOG_AFTER.
      last_reboot=$now
      if api /action/reboot | grep -q '"retcode":0'; then
        log "reboot: internet bad for $((now - bad_since))s"
      else
        log "reboot failed: dongle refused or did not answer"
      fi
      bad_since=0
    fi
  fi
  sleep 2
done
