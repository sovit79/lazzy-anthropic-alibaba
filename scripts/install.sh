#!/bin/bash
# Install / refresh the Alibaba routing for Lazzy (run as root inside the Lazzy WSL distro).
set -eu
SRC="$(cd "$(dirname "$0")/.." && pwd)"
ENVF=/etc/willd/aliyun.env

[ "$(id -u)" = 0 ] || { echo "run as root"; exit 1; }

if [ ! -f "$ENVF" ]; then
  cp "$SRC/env/aliyun.env.example" "$ENVF"
  echo "created $ENVF — fill ANTHROPIC_AUTH_TOKEN/ANTHROPIC_API_KEY, then rerun."
  chown root:claude "$ENVF"; chmod 640 "$ENVF"
  exit 2
fi
chown root:claude "$ENVF"; chmod 640 "$ENVF"
grep -q '^ANTHROPIC_AUTH_TOKEN=.\+' "$ENVF" || { echo "ANTHROPIC_AUTH_TOKEN is empty in $ENVF"; exit 3; }

for f in aliyun-claude-launch aliyun-lazzy-apply aliyun-apply-all aliyun-guard; do
  install -m 755 "$SRC/scripts/$f" "/usr/local/bin/$f"
done

# container runtime for crew provisioning
command -v podman >/dev/null || echo "WARN: podman missing — Lazzy crews fail with no_container_runtime"

"$SRC/scripts/aliyun-lazzy-apply" || true
"$SRC/scripts/aliyun-apply-all" || true

install -m 644 "$SRC/systemd/aliyun-guard.service" /etc/systemd/system/aliyun-guard.service
install -m 644 "$SRC/systemd/aliyun-guard.timer" /etc/systemd/system/aliyun-guard.timer
systemctl daemon-reload
systemctl enable --now aliyun-guard.timer

echo
echo "installed. verify with: $SRC/scripts/verify.sh"
