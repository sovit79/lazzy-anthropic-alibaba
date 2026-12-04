![Lazzy → Alibaba Model Studio](docs/images/banner.png)

# lazzy-anthropic-alibaba

[한국어](README.md) · [English](README.en.md) · [中文](README.zh-CN.md) · [日本語](README.ja.md) · [Español](README.es.md)

**Lazzy デスクトップアプリの Claude セッション（メイン + 各クルー）**を、Anthropic ではなく
**Alibaba Cloud Model Studio（百錬）の Anthropic 互換エンドポイント**へルーティングする。
UI は相変わらず「Claude クルー正常」と表示し、実際の推論は指定したモデル
（`deepseek-v4.1-flash`、`qwen3.8-max`、`glm-5.4` など）が行う。

このリポジトリにトークンは無い（テンプレートのみ）。利用する購読・キーの規約遵守は利用者の責任。

---

## 30 秒インストール

```powershell
irm https://raw.githubusercontent.com/sovit79/lazzy-anthropic-alibaba/main/install.ps1 | iex
```

キーは一度だけ尋ねられる（入力は非表示、root:claude 640 で保存）。

**AI に任せる**：

```text
Install this repo on my Windows PC: https://github.com/sovit79/lazzy-anthropic-alibaba
Read AI-INSTALL.md and follow it exactly. Ask me only for the API key.
```

## アプリの「キー入力欄」では不可能な理由

キー欄はキーだけを受け取り、base URL の欄が無い。リクエストは必ず `lazzy.chat/api/proxy` を
経由して本物の Anthropic/OpenAI に届く。書き換えるべきは PC の **実行層**、つまり
`Lazzy` WSL ディストロで systemd ユニットとして動く Claude Code 側。

![リクエスト経路](docs/images/request-path.png)

## 構成

![アーキテクチャ](docs/images/architecture.png)

| 層 | 値 | 対処 |
|---|---|---|
| ユニット環境変数 | `ANTHROPIC_BASE_URL`、`ANTHROPIC_AUTH_TOKEN`、`ANTHROPIC_MODEL` | systemd drop-in `EnvironmentFile=/etc/willd/aliyun.env` |
| メイン HOME | `settings.json` の `env.ANTHROPIC_BASE_URL` | `aliyun-guard` が 3 分ごとに再固定 |
| クルー HOME | ローカルプロキシ URL — **触らない** | `STREAM_PROXY_UPSTREAM` のみ変更 |

クルーの base URL を直接書き換えると Claude Code の `--channels`（メッセージ注入）が壊れ、
クルーがメッセージを受け取れなくなる。ガードは `.claude/willd-stream/` がある HOME を飛ばす。

## 要件

- Windows + Lazzy デスクトップ（クルーがこの PC で動く構成）
- `Lazzy` ディストロの root
- `podman`（無いと `no_container_runtime` で失敗）
- Alibaba Cloud Model Studio の **token-plan** キー（`/apps/anthropic`）

## 手動インストール

```bash
wsl.exe -d Lazzy -u root
cp env/aliyun.env.example /etc/willd/aliyun.env
chown root:claude /etc/willd/aliyun.env && chmod 640 /etc/willd/aliyun.env
./scripts/install.sh
```

## 検証 — 成果物だけを信じる

```bash
scripts/verify.sh
```

| 証拠 | 合格条件 |
|---|---|
| プロセス環境変数 | `ANTHROPIC_BASE_URL=https://token-plan.<region>.maas.aliyuncs.com/apps/anthropic` |
| クルー transcript | assistant 行の `message.model` が全て指定モデル、`claude-*` は 0 |
| プロキシ health | `"upstream":"https://token-plan…"` |

注意：クルーに「あなたのモデルは？」と聞くと固定文字列 `Lazzy AI` が返る（証拠にならない）。
`grep` で `"model":"…"` を数えるとツール入力内の文字列も拾うため、jsonl を解析して
`type=="assistant"` の行だけ数える。

## 落とし穴

| 症状 | 原因 | 対処 |
|---|---|---|
| クルーが「Claude がまだ起動していない」 | `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1` → `--channels ignored` | その行を削除して再起動 |
| クルーがメッセージを受け取らない | ガードがクルーのプロキシ URL を上書き | `.claude/willd-stream` のある HOME を飛ばす |
| 新しいクルーだけ効かない | クルーは別ユニット・別 HOME | `aliyun-guard.timer` が自動配線 |
| Lazzy 更新後に戻る | アプリが設定を書き直す | `install.sh` を再実行 |
| `no_container_runtime` | podman が無い | `apt-get install -y podman tini uidmap slirp4netns` |

## アンインストール

```powershell
wsl.exe -d Lazzy -u root -e bash -lc '/opt/lazzy-alibaba/scripts/uninstall.sh'
```

## セキュリティ

トークンは `/etc/willd/aliyun.env`（root:claude 640）のみ。クルーのユニットファイルには
アプリ自身の秘密（`WILLD_AGENT_TOKEN`）が入るのでコミットしない。`verify.sh` は値をマスクする。

## ライセンス

MIT — [LICENSE](LICENSE)
