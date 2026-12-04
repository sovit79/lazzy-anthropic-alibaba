![Lazzy → Alibaba Model Studio](docs/images/banner.png)

# lazzy-anthropic-alibaba

[한국어](README.md) · [English](README.en.md) · [中文](README.zh-CN.md) · [日本語](README.ja.md) · [Español](README.es.md)

把 **Lazzy 桌面端的 Claude 会话（主会话 + 每个 crew）** 路由到 **阿里云百炼 (Model Studio) 的
Anthropic 兼容端点**，而不是 Anthropic。界面仍显示 “Claude crew 正常”，实际推理由你指定的模型
（`deepseek-v4.1-flash`、`qwen3.8-max`、`glm-5.4` 等）完成。

仓库中没有任何密钥（只有模板）。遵守所用订阅/密钥的服务条款由使用者负责。

---

## 30 秒安装

```powershell
irm https://raw.githubusercontent.com/sovit79/lazzy-anthropic-alibaba/main/install.ps1 | iex
```

只需输入一次 API Key（隐藏输入，保存为 root:claude 640）。

**交给 AI 安装**：

```text
Install this repo on my Windows PC: https://github.com/sovit79/lazzy-anthropic-alibaba
Read AI-INSTALL.md and follow it exactly. Ask me only for the API key.
```

## 为什么应用里的“密钥输入框”不行

该输入框只有 key、没有 base URL，请求一律经过 `lazzy.chat/api/proxy` 到达真正的 Anthropic/OpenAI。
真正的切入点在你电脑上的 **执行层**：`Lazzy` WSL 发行版用 systemd 单元运行 Claude Code。

![请求链路](docs/images/request-path.png)

## 结构

![架构](docs/images/architecture.png)

| 层 | 值 | 处理方式 |
|---|---|---|
| 单元环境变量 | `ANTHROPIC_BASE_URL`、`ANTHROPIC_AUTH_TOKEN`、`ANTHROPIC_MODEL` | systemd drop-in `EnvironmentFile=/etc/willd/aliyun.env` |
| 主 HOME | `settings.json` 的 `env.ANTHROPIC_BASE_URL` | `aliyun-guard` 每 3 分钟重新固定 |
| crew HOME | 本地代理 URL —— **不要修改** | 只改 `STREAM_PROXY_UPSTREAM` |

直接把 crew 的 base URL 改成阿里云会破坏 Claude Code 的 `--channels`（消息注入），crew 就收不到消息。
因此 guard 会跳过含 `.claude/willd-stream/` 的 HOME。

## 前置条件

- Windows + Lazzy 桌面端（crew 在本机运行）
- `Lazzy` 发行版的 root 权限
- `podman`（否则 crew 报 `no_container_runtime`）
- 阿里云百炼 **token-plan** 密钥（Anthropic 兼容路径 `/apps/anthropic`）

## 手动安装

```bash
wsl.exe -d Lazzy -u root
cp env/aliyun.env.example /etc/willd/aliyun.env
chown root:claude /etc/willd/aliyun.env && chmod 640 /etc/willd/aliyun.env
./scripts/install.sh
```

## 验证 —— 只认产物

```bash
scripts/verify.sh
```

| 证据 | 通过条件 |
|---|---|
| 进程环境变量 | `ANTHROPIC_BASE_URL=https://token-plan.<region>.maas.aliyuncs.com/apps/anthropic` |
| crew 转录 | assistant 行的 `message.model` 全部是目标模型，`claude-*` 为 0 |
| 代理 health | `"upstream":"https://token-plan…"` |

两个坑：问 crew “你是什么模型”会回答固定的 `Lazzy AI`，那不是证据；用 `grep` 统计
`"model":"…"` 会把工具输入里的字符串也算进去，必须解析 jsonl 只统计 `type=="assistant"` 行。

## 常见问题

| 现象 | 原因 | 处理 |
|---|---|---|
| crew 卡在 “Claude 还没启动” | env 里有 `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1` → `--channels ignored` | 删掉该行并重启单元 |
| crew 收不到消息 | guard 覆盖了 crew 的本地代理 URL | guard 必须跳过 `.claude/willd-stream` |
| 新建 crew 没走代理 | crew 是独立单元/HOME | `aliyun-guard.timer` 自动补上 |
| Lazzy 更新后恢复原状 | 应用重写了 `/etc/willd/claude.env`、`settings.json` | 重新运行 `install.sh` |
| `no_container_runtime` | 没有 podman | `apt-get install -y podman tini uidmap slirp4netns` |

## 卸载

```powershell
wsl.exe -d Lazzy -u root -e bash -lc '/opt/lazzy-alibaba/scripts/uninstall.sh'
```

## 安全

密钥只保存在 `/etc/willd/aliyun.env`（root:claude 640）。crew 单元文件含应用自身密钥
（`WILLD_AGENT_TOKEN`），不要提交。脚本只读取密钥，`verify.sh` 会打码。

## 许可证

MIT —— 见 [LICENSE](LICENSE)
