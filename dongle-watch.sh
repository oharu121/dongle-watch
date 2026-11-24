#!/bin/bash
# Logs state changes of three hops every 2s, so a hang shows where it breaks:
#   gw  = dongle itself (192.168.8.1)
#   net = internet by IP (1.1.1.1)
#   dns = name resolution (example.com)
LOG="${LOG:-$(dirname "$0")/logs/dongle-watch.log}"
mkdir -p "$(dirname "$LOG")"
prev=""
echo "$(date '+%F %T') start" | tee -a "$LOG"
while true; do
  gw=down; net=down; dns=down
  ping -c1 -t2 192.168.8.1 >/dev/null 2>&1 && gw=up
  ping -c1 -t2 1.1.1.1 >/dev/null 2>&1 && net=up
  [ -n "$(dig +time=2 +tries=1 +short example.com 2>/dev/null)" ] && dns=up
  route=$(route -n get default 2>/dev/null | awk '/interface:/{print $2}')
  state="gw=$gw net=$net dns=$dns route=${route:-none}"
  if [ "$state" != "$prev" ]; then
    echo "$(date '+%F %T') $state" | tee -a "$LOG"
    prev="$state"
  fi
  sleep 2
done
