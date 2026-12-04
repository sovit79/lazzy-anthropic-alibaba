![Lazzy → Alibaba Model Studio](docs/images/banner.png)

# lazzy-anthropic-alibaba

[한국어](README.md) · [English](README.en.md) · [中文](README.zh-CN.md) · [日本語](README.ja.md) · [Español](README.es.md)

Enruta las **sesiones Claude de la app de escritorio Lazzy (sesión principal + cada crew)** al
**endpoint compatible con Anthropic de Alibaba Cloud Model Studio** en lugar de Anthropic. La UI
sigue diciendo "Claude crew OK"; la inferencia real la hace el modelo que elijas
(`deepseek-v4.1-flash`, `qwen3.8-max`, `glm-5.4`, …).

Verificado en una sola máquina. No hay tokens en el repo (solo plantilla). Cumplir los términos
de tu suscripción es responsabilidad tuya.

---

## Instalación en 30 segundos

```powershell
irm https://raw.githubusercontent.com/sovit79/lazzy-anthropic-alibaba/main/install.ps1 | iex
```

Pide la clave una vez (entrada oculta, guardada como root:claude 640).

**Que lo haga una IA**:

```text
Install this repo on my Windows PC: https://github.com/sovit79/lazzy-anthropic-alibaba
Read AI-INSTALL.md and follow it exactly. Ask me only for the API key.
```

## Por qué el campo de clave de la app no sirve

Ese campo acepta **solo la clave**: no hay campo de base URL, así que toda petición sale por
`lazzy.chat/api/proxy` hacia el Anthropic/OpenAI real. El punto real está en la **capa de
ejecución de tu PC**: la distro WSL `Lazzy` ejecuta Claude Code como unidades systemd.

![ruta de la petición](docs/images/request-path.png)

## Arquitectura

![arquitectura](docs/images/architecture.png)

| Capa | Valor | Cómo se controla |
|---|---|---|
| entorno de la unidad | `ANTHROPIC_BASE_URL`, `ANTHROPIC_AUTH_TOKEN`, `ANTHROPIC_MODEL` | drop-in `EnvironmentFile=/etc/willd/aliyun.env` |
| HOME principal | `env.ANTHROPIC_BASE_URL` en `settings.json` | `aliyun-guard` lo re-fija cada 3 min |
| HOME del crew | URL del proxy local — **no tocar** | solo se cambia `STREAM_PROXY_UPSTREAM` |

Sobrescribir la base URL del crew rompe `--channels` de Claude Code (inyección de mensajes), así
que el guard omite todo HOME con `.claude/willd-stream/`.

## Requisitos

- Windows + app Lazzy (crews ejecutándose en este PC)
- root en la distro WSL `Lazzy`
- `podman` (sin él los crews fallan con `no_container_runtime`)
- clave **token-plan** de Alibaba Cloud Model Studio (`/apps/anthropic`)

## Instalación manual

```bash
wsl.exe -d Lazzy -u root
cp env/aliyun.env.example /etc/willd/aliyun.env
chown root:claude /etc/willd/aliyun.env && chmod 640 /etc/willd/aliyun.env
./scripts/install.sh
```

## Verificación — solo cuentan los artefactos

```bash
scripts/verify.sh
```

| Evidencia | Criterio |
|---|---|
| entorno del proceso | `ANTHROPIC_BASE_URL=https://token-plan.<region>.maas.aliyuncs.com/apps/anthropic` |
| transcripciones | todas las filas assistant con tu modelo, cero `claude-*` |
| health del proxy | `"upstream":"https://token-plan…"` |

Dos trampas: preguntar al crew "¿qué modelo eres?" devuelve la cadena fija `Lazzy AI` (no es
evidencia); y `grep '"model":"…"'` cuenta también cadenas dentro de tool inputs — hay que parsear
el jsonl y contar solo `type=="assistant"`.

## Problemas conocidos

| Síntoma | Causa | Solución |
|---|---|---|
| el crew queda en "Claude no ha iniciado" | `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1` → `--channels ignored` | borrar la línea y reiniciar la unidad |
| el crew no recibe mensajes | el guard sobrescribió la URL del proxy | el guard debe omitir `.claude/willd-stream` |
| los crews nuevos no se enrutan | son unidades/HOME separados | `aliyun-guard.timer` los conecta |
| vuelve atrás tras actualizar Lazzy | la app reescribe `/etc/willd/claude.env` y `settings.json` | ejecutar `install.sh` otra vez |
| `no_container_runtime` | falta podman | `apt-get install -y podman tini uidmap slirp4netns` |

## Desinstalar

```powershell
wsl.exe -d Lazzy -u root -e bash -lc '/opt/lazzy-alibaba/scripts/uninstall.sh'
```

## Seguridad

La clave solo vive en `/etc/willd/aliyun.env` (root:claude 640). Los archivos de unidad de los
crews contienen el secreto propio de la app (`WILLD_AGENT_TOKEN`): no los subas. `verify.sh` enmascara.

## Licencia

MIT — ver [LICENSE](LICENSE)
