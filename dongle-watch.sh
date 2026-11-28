#!/bin/bash
# Logs state changes of three hops every 2s, so a hang shows where it breaks:
#   gw  = dongle itself (192.168.8.1)
#   net = internet by IP (1.1.1.1): up, slow (some loss or high RTT), down
#   dns = name resolution (example.com), asked of 1.1.1.1 directly so a
#         local DNS proxy's cache can't hide an outage
# A line is written when a state word changes; net carries loss% and avg RTT.
LOG="${LOG:-$(dirname "$0")/logs/dongle-watch.log}"
SLOW_MS=500
mkdir -p "$(dirname "$LOG")"

# Prints "<loss%> <avg ms>" for 5 pings to $1; avg is "-" when none came back.
probe() {
  ping -c5 -i0.2 -t3 "$1" 2>/dev/null | awk '
    /packet loss/ { for (i = 1; i <= NF; i++) if ($i ~ /%/) loss = int($i) }
    /round-trip/  { split($4, r, "/"); avg = int(r[2]) }
    END { print (loss == "" ? 100 : loss), (avg == "" ? "-" : avg) }'
}

prev=""
echo "$(date '+%F %T') start" | tee -a "$LOG"
while true; do
  gw=down; dns=down
  ping -c1 -t2 192.168.8.1 >/dev/null 2>&1 && gw=up
  read -r loss rtt <<<"$(probe 1.1.1.1)"
  if [ "$loss" -ge 100 ]; then net=down
  elif [ "$loss" -gt 0 ] || [ "$rtt" -ge "$SLOW_MS" ]; then net=slow
  else net=up
  fi
  [ -n "$(dig @1.1.1.1 +time=2 +tries=1 +short example.com 2>/dev/null)" ] && dns=up
  route=$(route -n get default 2>/dev/null | awk '/interface:/{print $2}')
  state="gw=$gw net=$net dns=$dns route=${route:-none}"
  if [ "$state" != "$prev" ]; then
    echo "$(date '+%F %T') $state loss=${loss}% rtt=${rtt}ms" | tee -a "$LOG"
    prev="$state"
  fi
  sleep 2
done
