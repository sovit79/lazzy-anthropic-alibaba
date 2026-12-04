![Lazzy → Alibaba Model Studio](docs/images/banner.png)

# lazzy-anthropic-alibaba

[한국어](README.md) · [English](README.en.md) · [中文](README.zh-CN.md) · [日本語](README.ja.md) · [Español](README.es.md)

![license](https://img.shields.io/badge/license-MIT-22d3ee) ![platform](https://img.shields.io/badge/platform-Windows%20%2B%20WSL-0ea5e9)

Route the **Lazzy desktop app's Claude sessions (main session + every crew)** to **Alibaba Cloud
Model Studio's Anthropic-compatible endpoint** instead of Anthropic. The UI keeps reporting
"Claude crew OK"; the actual inference is done by the model you pick
(`deepseek-v4.1-flash`, `qwen3.8-max`, `glm-5.4`, …).

Verified on one machine. No tokens live in this repo (template only). Complying with your
subscription's terms is your responsibility.

---

## Install in 30 seconds

```powershell
irm https://raw.githubusercontent.com/sovit79/lazzy-anthropic-alibaba/main/install.ps1 | iex
```

It asks for your key once (hidden input, stored as root:claude 640).

**Let an AI do it** — give it the link:

```text
Install this repo on my Windows PC: https://github.com/sovit79/lazzy-anthropic-alibaba
Read AI-INSTALL.md and follow it exactly. Ask me only for the API key.
```

[`AI-INSTALL.md`](AI-INSTALL.md) is the install contract the agent follows (steps, evidence,
forbidden actions).

---

## Why the app's key field cannot do this

The key slot takes **a key only** — there is no base-URL field, so every request goes through
`lazzy.chat/api/proxy` to the real Anthropic/OpenAI. The override has to happen in the
**execution layer on your PC**: the `Lazzy` WSL distro runs Claude Code as systemd units.

![request path](docs/images/request-path.png)

## How it works

![architecture](docs/images/architecture.png)

Three layers, each handled separately:

| Layer | Value | Handled by |
|---|---|---|
| unit env | `ANTHROPIC_BASE_URL`, `ANTHROPIC_AUTH_TOKEN`, `ANTHROPIC_MODEL` | systemd drop-in `EnvironmentFile=/etc/willd/aliyun.env` |
| main HOME | `env.ANTHROPIC_BASE_URL` in `settings.json` | `aliyun-guard` re-pins every 3 min |
| crew HOME | local proxy URL — **do not touch** | only `STREAM_PROXY_UPSTREAM` is changed |

Overwriting a crew's base URL kills Claude Code `--channels` (message injection), so the guard
skips any HOME that has `.claude/willd-stream/`.

## Requirements

- Windows + Lazzy desktop app (crews running on this PC)
- root inside the `Lazzy` WSL distro
- `podman` for crew provisioning (otherwise crews fail with `no_container_runtime`)
- an Alibaba Cloud Model Studio **token-plan** key (Anthropic-compatible `/apps/anthropic`)

## Manual install

```bash
wsl.exe -d Lazzy -u root
cp env/aliyun.env.example /etc/willd/aliyun.env   # fill in both token vars
chown root:claude /etc/willd/aliyun.env && chmod 640 /etc/willd/aliyun.env
./scripts/install.sh
```

## Verify — only artifacts count

```bash
scripts/verify.sh
```

| Evidence | Pass condition |
|---|---|
| process env | `ANTHROPIC_BASE_URL=https://token-plan.<region>.maas.aliyuncs.com/apps/anthropic` |
| crew transcripts | every assistant row's `message.model` is your model, zero `claude-*` |
| proxy health | `"upstream":"https://token-plan…"` |

Two traps:

- Asking the crew "which model are you?" returns the harness string `Lazzy AI`. Not evidence.
- `grep '"model":"[^"]*"'` over-counts — tool inputs contain `"model":"sonnet"` strings.
  Parse the jsonl and count `type=="assistant"` rows' `message.model` (`verify.sh` does this).

## Pitfalls (measured)

| Symptom | Cause | Fix |
|---|---|---|
| crew stuck at "Claude hasn't started" | `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1` → `--channels ignored` | delete that line, restart the unit |
| crew receives nothing | guard overwrote the crew's proxy URL | guard must skip HOMEs with `.claude/willd-stream` |
| only new crews bypass nothing | crews are separate units/HOMEs | `aliyun-guard.timer` auto-wires new units |
| reverts after a Lazzy update | the app rewrites `/etc/willd/claude.env` and `settings.json` | rerun `install.sh` (or wait for the guard) |
| `no_container_runtime` | no podman in the distro | `apt-get install -y podman tini uidmap slirp4netns` |
| requests use `x-api-key` | `ANTHROPIC_API_KEY` unset | set it to the same value |

## Files

```
install.ps1                  Windows one-liner
AI-INSTALL.md                the contract an AI agent follows
env/aliyun.env.example       env template (no secrets)
scripts/bootstrap.sh         one-shot download + install
scripts/aliyun-*             launch / apply / apply-all / guard
scripts/install.sh uninstall.sh verify.sh
systemd/aliyun-guard.service .timer
docs/images/                 banner + diagrams (svg and png)
```

## Uninstall

```powershell
wsl.exe -d Lazzy -u root -e bash -lc '/opt/lazzy-alibaba/scripts/uninstall.sh'
```

## Security

- The token lives only in `/etc/willd/aliyun.env` (root:claude 640). Never commit or log it.
- Crew unit files contain the app's own secret (`WILLD_AGENT_TOKEN`) — do not commit unit files.
- Scripts here only read secrets; `verify.sh` masks values.

## License

MIT — see [LICENSE](LICENSE)
