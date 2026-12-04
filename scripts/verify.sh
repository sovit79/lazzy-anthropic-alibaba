#!/bin/bash
# Collect the only evidence that counts. Values are masked.
set -u
mask() { sed -E 's/(TOKEN|KEY)=.*/\1=<masked>/'; }

echo "== units =="
systemctl list-units --no-legend 'claude-session*' | awk '{print $1, $3, $4}'

echo
echo "== process env (actual) =="
for PID in $(pgrep -x claude | head -3); do
  HOME_DIR=$(tr '\0' '\n' < /proc/$PID/environ | grep -E '^HOME=' | cut -d= -f2-)
  echo "-- pid=$PID home=$HOME_DIR"
  tr '\0' '\n' < /proc/$PID/environ | grep -E '^(ANTHROPIC_BASE_URL|ANTHROPIC_MODEL|CLAUDE_MODEL|STREAM_PROXY_UPSTREAM)=' | mask
done

echo
echo "== transcript models (ground truth: assistant rows only) =="
for d in /home/claude/lazzy-sub-*/.claude/projects/*/; do
  [ -d "$d" ] || continue
  echo "-- $d"
  python3 - "$d" <<'PY'
import json, glob, os, sys, collections
c = collections.Counter()
for f in glob.glob(os.path.join(sys.argv[1], "*.jsonl")):
    for line in open(f, errors="replace"):
        try:
            rec = json.loads(line)
        except Exception:
            continue
        if rec.get("type") != "assistant":
            continue
        m = (rec.get("message") or {}).get("model")
        if m:
            c[m] += 1
if not c:
    print("    (no assistant rows yet)")
for name, n in c.most_common():
    print("    %5d  %s" % (n, name))
PY
done

echo
echo "== crew stream proxy health =="
for s in /home/claude/lazzy-sub-*/.claude/willd-stream/secret; do
  [ -f "$s" ] || continue
  SECRET=$(head -c 200 "$s" | tr -d '\n')
  for PORT in 8788 8789 8790; do
    R=$(curl -s -m 3 "http://127.0.0.1:$PORT/$SECRET/__stream_proxy/health" 2>/dev/null)
    [ -n "$R" ] && { echo "$PORT: $R" | cut -c1-220; break; }
  done
done

echo
echo "== guard timer =="
systemctl is-active aliyun-guard.timer
systemctl show -p LastTriggerUSec --value aliyun-guard.timer
