#!/bin/bash
# Remove the Alibaba routing. Lazzy's own defaults come back on next app start.
set -u
[ "$(id -u)" = 0 ] || { echo "run as root"; exit 1; }
systemctl disable --now aliyun-guard.timer 2>/dev/null
rm -f /etc/systemd/system/aliyun-guard.timer /etc/systemd/system/aliyun-guard.service
rm -f /etc/systemd/system/claude-session.service.d/50-aliyun.conf
rm -f /etc/systemd/system/claude-session*.service.d/60-aliyun.conf
rm -f /usr/local/bin/aliyun-claude-launch /usr/local/bin/aliyun-lazzy-apply \
      /usr/local/bin/aliyun-apply-all /usr/local/bin/aliyun-guard
systemctl daemon-reload
echo "removed. /etc/willd/aliyun.env kept (delete it yourself if you want)."
[[ "${1:-}" = "--purge-env" ]] && rm -f /etc/willd/aliyun.env && echo "deleted /etc/willd/aliyun.env"
