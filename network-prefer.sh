#!/bin/bash
# network-prefer.sh <on|off> <wired-con> <wired-dev> <wifi-con> <wifi-dev>
#
# "on" pins the wired profile's route metric below Wi-Fi's, so a USB-tethered
# phone (or a cable) carries the default route while connected and Wi-Fi is
# the fallback. "off" clears the metrics back to NetworkManager's automatic
# choice. Empty connection names are skipped.
mode=$1
wired_con=${2:-}
wired_dev=${3:-}
wifi_con=${4:-}
wifi_dev=${5:-}

if [ "$mode" = "on" ]; then
  wired_metric=100
  wifi_metric=600
else
  wired_metric=""
  wifi_metric=""
fi

apply_one() {
  local con=$1 dev=$2 metric=$3
  [ -n "$con" ] || return 0
  nmcli connection modify "$con" ipv4.route-metric "$metric" ipv6.route-metric "$metric" >/dev/null 2>&1 || return 0
  [ -n "$dev" ] && nmcli device reapply "$dev" >/dev/null 2>&1 || true
}

apply_one "$wired_con" "$wired_dev" "$wired_metric"
apply_one "$wifi_con" "$wifi_dev" "$wifi_metric"
