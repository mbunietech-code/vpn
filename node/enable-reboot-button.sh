#!/usr/bin/env bash
# Installs the watcher behind the admin panel's Reboot button. Run on the node as root:
#   bash enable-reboot-button.sh
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "run as root" >&2; exit 1; }
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
install -m 0755 "$here/mvpn-reboot-watch.sh" /usr/local/sbin/mvpn-reboot-watch

cat > /etc/systemd/system/mvpn-reboot-watch.service <<'UNIT'
[Unit]
Description=MVPN reboot request check
After=network-online.target
Wants=network-online.target
[Service]
Type=oneshot
ExecStart=/usr/local/sbin/mvpn-reboot-watch
UNIT

cat > /etc/systemd/system/mvpn-reboot-watch.timer <<'UNIT'
[Unit]
Description=MVPN reboot request check every 30 s
[Timer]
# Wait after boot so a node that just rebooted settles before the first poll.
OnBootSec=2min
OnUnitInactiveSec=30s
AccuracySec=5s
[Install]
WantedBy=timers.target
UNIT

systemctl daemon-reload
systemctl enable --now mvpn-reboot-watch.timer
systemctl list-timers mvpn-reboot-watch.timer --no-pager
