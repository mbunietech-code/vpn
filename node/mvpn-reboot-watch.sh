#!/usr/bin/env bash
# Asks the control plane whether the admin pressed "Reboot" for this node and
# reboots if so. Outbound HTTPS only, like the agent. Run by mvpn-reboot-watch.timer.
set -u
# shellcheck disable=SC1091
. /etc/mvpn/config/agent.env

resp=$(curl -fsS --max-time 10 \
  -H "Authorization: Bearer ${MVPN_NODE_TOKEN}" \
  "${MVPN_CONTROL_PLANE%/}/api/node/command") || exit 0

if printf '%s' "$resp" | grep -q '"reboot":true'; then
  logger -t mvpn-reboot-watch "reboot requested from the admin panel"
  systemctl reboot
fi
