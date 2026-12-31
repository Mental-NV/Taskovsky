#!/bin/zsh -f
# Only inside a throwaway Apple Virtualization macOS guest.
# Remove all virtual network hardware and host relays before boot.
# Discard this clone while disconnected. Never reconnect it.
set -eu
set -o pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
stop() { print -ru2 -- "$1"; exit 1; }
check_guest() {
    local model interfaces device routes
    model=$(/usr/sbin/sysctl -n hw.model) || stop "Cannot establish guest model."
    [[ $model == VirtualMac* ]] || stop "Refusing to run on a physical Mac or unknown guest."
    interfaces=$(/sbin/ifconfig -l) || stop "Cannot check network devices."
    [[ " $interfaces " == *" lo0 "* ]] || stop "No loopback interface detected."
    for device in ${=interfaces}; do
        case "$device" in
            lo0|gif0|stf0) ;;
            *) stop "Unexpected network interface present. Discard the clone or fix the offline VM first." ;;
        esac
    done
    routes=$(/usr/sbin/netstat -rn) || stop "Could not check routing table."
    [[ -n $routes ]] || stop "Empty routing table report."
    if [[ "$routes" == *default* ]]; then stop "Default route found."; fi
    local info=/Applications/TickTick.app/Contents/Info.plist
    [[ $(/usr/bin/plutil -extract CFBundleIdentifier raw "$info") == com.TickTick.task.mac &&
       $(/usr/bin/plutil -extract CFBundleShortVersionString raw "$info") == 8.2.20 &&
       $(/usr/bin/plutil -extract CFBundleVersion raw "$info") == 922 ]] || stop "Expected TickTick 8.2.20 (922)."
}
(( $# == 0 )) || stop "Usage: /bin/zsh -f scripts/check-ticktick-guest.zsh"
check_guest
print "Guest-only checks passed. Verify the host configuration and synthetic account separately."
