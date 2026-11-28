#!/bin/bash
# Logs state changes of three hops, so a hang shows where it breaks:
#   gw  = dongle itself (192.168.8.1)
#   net = internet by IP (1.1.1.1): up, slow (some loss or high RTT), down
#   dns = name resolution (example.com), asked of 1.1.1.1 directly so a
#         local DNS proxy's cache can't hide an outage
# A line is written when a state word changes, and at least once a minute;
# each line carries loss%, avg RTT and the dongle's signal (RSRP/RSRQ/SINR).
#
# With WATCHDOG=1 it also reboots the dongle when the internet has been bad
# for WATCHDOG_AFTER seconds while the Mac is using it. The UD-USC1 never
# restarts itself, and its admin API takes a reboot without a login.
LOG="${LOG:-$(dirname "$0")/logs/dongle-watch.log}"
DONGLE=192.168.8.1
SLOW_MS="${SLOW_MS:-500}"
HEARTBEAT=60
WATCHDOG="${WATCHDOG:-0}"
WATCHDOG_AFTER="${WATCHDOG_AFTER:-120}"
WATCHDOG_COOLDOWN="${WATCHDOG_COOLDOWN:-600}"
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

prev=""; last_line=0; bad_since=0; last_reboot=0
log "start watchdog=$WATCHDOG"
while true; do
  now=$(date +%s)
  gw=down; dns=down; sig="signal=?"
  ping -c1 -t2 "$DONGLE" >/dev/null 2>&1 && gw=up
  read -r loss rtt <<<"$(probe 1.1.1.1)"
  if [ "$loss" -ge 100 ]; then net=down
  elif [ "$loss" -gt 0 ] || [ "$rtt" -ge "$SLOW_MS" ]; then net=slow
  else net=up
  fi
  [ -n "$(dig @1.1.1.1 +time=2 +tries=1 +short example.com 2>/dev/null)" ] && dns=up
  route=$(route -n get default 2>/dev/null | awk '/interface:/{print $2}')
  [ "$gw" = up ] && sig=$(signal)
  state="gw=$gw net=$net dns=$dns route=${route:-none}"
  if [ "$state" != "$prev" ] || [ $((now - last_line)) -ge "$HEARTBEAT" ]; then
    log "$state loss=${loss}% rtt=${rtt}ms $sig"
    prev="$state"; last_line=$now
  fi

  # Watchdog: only while the dongle answers and carries the default route.
  if [ "$WATCHDOG" = 1 ]; then
    dongle_iface=$(ifconfig 2>/dev/null | awk -v ip="inet ${DONGLE%.*}." '/^[a-z]/{i=$1} index($0, ip){sub(":", "", i); print i}')
    if [ "$gw" = up ] && [ "$net" != up ] && [ "$route" = "$dongle_iface" ]; then
      [ "$bad_since" -eq 0 ] && bad_since=$now
    else
      bad_since=0
    fi
    if [ "$bad_since" -gt 0 ] &&
       [ $((now - bad_since)) -ge "$WATCHDOG_AFTER" ] &&
       [ $((now - last_reboot)) -ge "$WATCHDOG_COOLDOWN" ]; then
      if api /action/reboot | grep -q '"retcode":0'; then
        log "reboot: internet bad for $((now - bad_since))s"
        last_reboot=$now
      else
        log "reboot failed: dongle refused or did not answer"
      fi
      bad_since=0
    fi
  fi
  sleep 2
done
