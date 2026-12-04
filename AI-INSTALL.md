# Install from an AI agent (paste the repo link, nothing else)

This file is written for the **AI** that the user points at this repository (Claude Code,
Cursor, Codex, ChatGPT with a shell, Gemini CLI, …). If you are that agent: follow it
literally. Everything you need is here — do not invent steps.

Repo: `https://github.com/sovit79/lazzy-anthropic-alibaba`

---

## Step 0 — confirm prerequisites (read-only)

```powershell
wsl.exe -l -q          # must list a distro named exactly "Lazzy"
```

If `Lazzy` is missing, stop and tell the user to install the Lazzy desktop app first.

Check that the distro really is the app's distro (do this only after they confirm):

```powershell
wsl.exe -d Lazzy -u root -e bash -lc 'test -d /etc/willd && echo WILLD_OK'
```

## Step 1 — run the installer

```powershell
irm https://raw.githubusercontent.com/sovit79/lazzy-anthropic-alibaba/main/install.ps1 | iex
```

The installer:

1. downloads the repo into `/opt/lazzy-alibaba` inside the `Lazzy` distro,
2. asks for the Alibaba Model Studio key (hidden input, inside the distro),
3. writes `/etc/willd/aliyun.env` (root:claude 640) and installs the systemd drop-ins,
4. restarts the Claude sessions and prints `verify.sh` output.

The key is **the only thing you may ask the user for**. Never invent, guess, reuse or echo
a key. If the user cannot provide one, stop.

## Step 2 — verify (mandatory; a green log is not success)

```powershell
wsl.exe -d Lazzy -u root -e bash -lc '/opt/lazzy-alibaba/scripts/verify.sh'
```

Accept the install only if all three hold:

| check | pass condition |
|---|---|
| process env | `ANTHROPIC_BASE_URL=https://token-plan.<region>.maas.aliyuncs.com/apps/anthropic` |
| transcripts | assistant rows show **only** the chosen model (e.g. `deepseek-v4.1-flash`), zero `claude-*` |
| proxy health | `"upstream":"https://token-plan…"` |

If transcripts are empty, the crew has not answered yet: ask the user to send one message
in the Lazzy app, then re-run `verify.sh`. Do **not** report success before that.

## Step 3 — tell the user what to expect

- The Lazzy UI keeps saying `Claude crew` / `Lazzy AI`; that string is hardcoded. The real
  model is visible only in the transcript evidence above.
- New crews created later are wired automatically by `aliyun-guard.timer` (3 min).
- A Lazzy update can reset the wiring; `aliyun-guard` restores it, or run
  `/opt/lazzy-alibaba/scripts/install.sh` again.

## Step 4 — never do these

- Never print, log, or commit the API key, `WILLD_AGENT_TOKEN`, or any file under `/etc/willd/`.
- Never overwrite a crew's `.claude/settings.json` base URL (it must stay the local proxy
  `http://127.0.0.1:<port>/<secret>`; overriding it kills the crew's message channel).
- Never set `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1` (Claude Code then drops `--channels`).
- Never `taskkill` Chrome/Explorer or delete `/etc/willd` to "clean up".

## Uninstall

```powershell
wsl.exe -d Lazzy -u root -e bash -lc '/opt/lazzy-alibaba/scripts/uninstall.sh'
```

---

### Copy-paste prompt for the user

```text
Install this repo on my Windows PC: https://github.com/sovit79/lazzy-anthropic-alibaba
Read AI-INSTALL.md in the repo and follow it exactly. Ask me only for the Alibaba
Model Studio API key. When it is done, show me the verify.sh output (masked) and tell me
plainly whether the transcript evidence proves the routing, or what is still unverified.
```