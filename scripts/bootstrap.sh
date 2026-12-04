#!/usr/bin/env bash
# One-shot installer for lazzy-anthropic-alibaba.
#
# Usage (inside the Lazzy WSL distro, as root):
#   curl -fsSL https://raw.githubusercontent.com/sovit79/lazzy-anthropic-alibaba/main/scripts/bootstrap.sh | bash
#
# With a key on the command line (avoids the interactive prompt):
#   ALIYUN_API_KEY=... bash bootstrap.sh
#
# If it is run somewhere that is not the Lazzy distro, it re-executes itself
# inside that distro through wsl.exe.
set -euo pipefail

REPO="${REPO:-sovit79/lazzy-anthropic-alibaba}"
BRANCH="${BRANCH:-main}"
DEST="${DEST:-/opt/lazzy-alibaba}"
ENVF=/etc/willd/aliyun.env

say() { printf '\033[1;36m==>\033[0m %s\n' "$*"; }
die() { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

# ---------------------------------------------------------------- environment
if [ ! -d /etc/willd ]; then
  say "Not inside the Lazzy distro — handing off to it."
  if command -v wsl.exe >/dev/null 2>&1; then
    exec wsl.exe -d Lazzy -u root -e bash -c \
      "curl -fsSL https://raw.githubusercontent.com/$REPO/$BRANCH/scripts/bootstrap.sh | bash"
  fi
  die "Run this from Windows (install.ps1) or from inside WSL with the Lazzy distro present."
fi

[ "$(id -u)" = "0" ] || die "run as root (sudo -i)"

say "Downloading $REPO@$BRANCH"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
curl -fsSL "https://codeload.github.com/$REPO/tar.gz/refs/heads/$BRANCH" -o "$TMP/src.tgz" \
  || die "download failed (no network in this distro?)"
tar xzf "$TMP/src.tgz" -C "$TMP"
SRC=$(find "$TMP" -maxdepth 1 -mindepth 1 -type d | head -1)
[ -n "$SRC" ] || die "unpack failed"

mkdir -p "$DEST"
cp -a "$SRC"/. "$DEST"/
chmod +x "$DEST"/scripts/* 2>/dev/null || true
say "Files in $DEST"

# ---------------------------------------------------------------- api key
if [ -n "${ALIYUN_API_KEY:-}" ]; then
  if [ ! -f "$ENVF" ]; then cp "$DEST/env/aliyun.env.example" "$ENVF"; fi
  sed -i "s|^ANTHROPIC_AUTH_TOKEN=.*|ANTHROPIC_AUTH_TOKEN=${ALIYUN_API_KEY}|" "$ENVF"
  sed -i "s|^ANTHROPIC_API_KEY=.*|ANTHROPIC_API_KEY=${ALIYUN_API_KEY}|" "$ENVF"
  say "Wrote key into $ENVF"
elif [ ! -f "$ENVF" ]; then
  cp "$DEST/env/aliyun.env.example" "$ENVF"
  printf '\nPaste your Alibaba Model Studio key (input hidden): '
  read -rs KEY
  echo
  if [ -n "$KEY" ]; then
    sed -i "s|^ANTHROPIC_AUTH_TOKEN=.*|ANTHROPIC_AUTH_TOKEN=$KEY|" "$ENVF"
    sed -i "s|^ANTHROPIC_API_KEY=.*|ANTHROPIC_API_KEY=$KEY|" "$ENVF"
    unset KEY
  else
    say "No key given. Edit $ENVF later, then run $DEST/scripts/install.sh"
  fi
fi
chown root:claude "$ENVF" 2>/dev/null || true
chmod 640 "$ENVF" 2>/dev/null || true

# ---------------------------------------------------------------- install
set +e
"$DEST/scripts/install.sh"
RC=$?
set -e
case "$RC" in
  0) : ;;
  2) die "key missing — edit $ENVF and rerun $DEST/scripts/install.sh" ;;
  3) die "ANTHROPIC_AUTH_TOKEN is empty in $ENVF" ;;
  *) die "install.sh failed (rc=$RC)" ;;
esac

say "Done. Verifying:"
"$DEST/scripts/verify.sh" || true
echo
say "Open Lazzy and send the crew a message. Then re-run $DEST/scripts/verify.sh"