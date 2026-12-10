#!/bin/sh
set -eu

if [ -n "${VPN_INTERFACE:-}" ] && [ -n "${VPN_ADDRESS:-}" ]; then
  (
    until ip link show dev "$VPN_INTERFACE" >/dev/null 2>&1; do
      sleep 2
    done
    ip address replace "$VPN_ADDRESS" dev "$VPN_INTERFACE"
    ip link set dev "$VPN_INTERFACE" up
  ) &
fi

exec /usr/local/bin/vpnclient execsvc
