#!/bin/bash
# start/restart polybar
killall -q polybar
while pgrep -x polybar >/dev/null; do sleep 0.2; done
polybar larp >/tmp/polybar.log 2>&1 &
