#!/bin/bash
# LARP power menu (rofi)
chosen=$(printf ' Lock\n Logout\n Reboot\n Shut down' | \
    rofi -dmenu -i -p "power" -theme ~/.config/rofi/larp.rasi -lines 4)
case "$chosen" in
    *Lock)     command -v i3lock >/dev/null && i3lock -c 15171a || xset s activate ;;
    *Logout)   openbox --exit ;;
    *Reboot)   systemctl reboot ;;
    *"Shut down") systemctl poweroff ;;
esac
