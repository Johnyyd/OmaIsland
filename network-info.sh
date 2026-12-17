#!/bin/bash
# One bounded snapshot for the network menu: default routes, interface
# addresses, NetworkManager's active profiles and Tailscale's state. Each
# payload sits behind a marker line for NetworkModel.js to split.
printf 'ROUTEJSON\n'
ip -j route show default 2>/dev/null || printf '[]\n'
printf 'ADDRJSON\n'
ip -j addr show 2>/dev/null || printf '[]\n'
printf 'CONNS\n'
nmcli -t -f NAME,DEVICE,TYPE connection show --active 2>/dev/null || true
printf 'TSJSON\n'
if command -v tailscale >/dev/null 2>&1; then tailscale status --json 2>/dev/null || true; printf '\n'; fi
printf 'TSPREFS\n'
if command -v tailscale >/dev/null 2>&1; then tailscale debug prefs 2>/dev/null || true; printf '\n'; fi
