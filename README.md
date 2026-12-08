![Lazzy → Alibaba Model Studio](docs/images/banner.png)

# lazzy-anthropic-alibaba

[한국어](README.md) · [English](README.en.md) · [中文](README.zh-CN.md) · [日本語](README.ja.md) · [Español](README.es.md)

![license](https://img.shields.io/badge/license-MIT-22d3ee) ![platform](https://img.shields.io/badge/platform-Windows%20%2B%20WSL-0ea5e9) ![model](https://img.shields.io/badge/model-any%20Anthropic--compatible-f59e0b)

Lazzy 데스크톱 앱의 Claude 세션(메인 + 크루)을 **Anthropic 대신 Alibaba Cloud Model Studio의
Anthropic 호환 엔드포인트**로 라우팅한다. 앱 UI는 그대로 "Claude 크루 정상"이라고 말하고,
실제 추론은 사용자가 지정한 모델(`deepseek-v4.1-flash`, `qwen3.8-max`, `glm-5.4` …)이 한다.

이 저장소는 한 대의 PC에서 검증한 절차만 담는다. 토큰은 저장소에 없다(템플릿만 제공).
사용하는 구독·키의 약관을 지키는 것은 사용자 책임이다.

📝 배경 설명 글: **https://sovit79.github.io/lazzy-anthropic-alibaba/** (Lazzy 구조부터 세 함정까지) ·
[markdown 원본](blog/lazzy-alibaba-bypass.md)

---

## 30초 설치

**Windows PowerShell**:

```powershell
irm https://raw.githubusercontent.com/sovit79/lazzy-anthropic-alibaba/main/install.ps1 | iex
```

키를 물으면 붙여넣으면 된다. 입력은 화면에 보이지 않고, 파일은 root:claude 640으로 저장된다.

**AI에게 맡기기**: 아래 링크를 AI(Claude Code / Cursor / Codex / ChatGPT)에게 주면 끝난다.

```text
Install this repo on my Windows PC: https://github.com/sovit79/lazzy-anthropic-alibaba
Read AI-INSTALL.md and follow it exactly. Ask me only for the API key.
```

[`AI-INSTALL.md`](AI-INSTALL.md) 는 AI가 그대로 따라 하는 설치 계약서다. 확인 절차와 금지 사항이 들어 있다.

---

## 왜 앱의 "키 입력칸"으로는 안 되는가

Lazzy의 키 칸은 **키만** 받고 base URL 칸이 없다. 무엇을 넣든 요청은 `lazzy.chat/api/proxy`를
거쳐 진짜 Anthropic/OpenAI로 나간다. 그 칸은 우회 지점이 아니다. 우회 지점은 앱이 아니라
**PC 안의 실행 계층**이다.

![요청 경로](docs/images/request-path.png)

## 구조

![아키텍처](docs/images/architecture.png)

세 계층을 각각 잡아야 한다.

| 계층 | 값 | 잡는 방법 |
|---|---|---|
| 유닛 환경변수 | `ANTHROPIC_BASE_URL`, `ANTHROPIC_AUTH_TOKEN`, `ANTHROPIC_MODEL` | systemd drop-in `EnvironmentFile=/etc/willd/aliyun.env` |
| 메인 홈 | `settings.json` 의 `env.ANTHROPIC_BASE_URL` | `aliyun-guard` 가 3분마다 재고정 |
| 크루 홈 | 로컬 프록시 URL (**건드리면 안 됨**) | `STREAM_PROXY_UPSTREAM` 으로 upstream만 교체 |

크루 홈의 base URL을 알리바바로 직접 덮으면 Claude Code의 `--channels`(텔레그램 주입) 경로가
죽어 크루가 메시지를 못 받는다. 그래서 가드는 프록시가 있는 홈은 건너뛴다.

## 요구사항

- Windows + Lazzy 데스크톱(크루가 이 PC에서 실행되는 구성)
- WSL distro `Lazzy` 에 대한 root 접근
- `podman` (크루 프로비저닝용. 없으면 앱이 `no_container_runtime` 으로 실패)
- Alibaba Cloud Model Studio **token-plan** 키 (Anthropic 호환 경로 `/apps/anthropic`)

## 수동 설치

```bash
wsl.exe -d Lazzy -u root          # distro 안으로
cp env/aliyun.env.example /etc/willd/aliyun.env
vi /etc/willd/aliyun.env          # ANTHROPIC_AUTH_TOKEN / ANTHROPIC_API_KEY
chown root:claude /etc/willd/aliyun.env && chmod 640 /etc/willd/aliyun.env
./scripts/install.sh
```

`install.sh`: 스크립트를 `/usr/local/bin` 에 설치 → 모든 `claude-session*.service` 에
`60-aliyun.conf` drop-in → `daemon-reload` + 재시작 → `aliyun-guard.timer`(3분) 설치.

## 검증 — 성공 판정은 결과물로만

```bash
scripts/verify.sh
```

| 증거 | 통과 조건 |
|---|---|
| 프로세스 env | `ANTHROPIC_BASE_URL=https://token-plan.<region>.maas.aliyuncs.com/apps/anthropic` |
| 크루 트랜스크립트 | assistant 행의 `message.model` 이 전부 지정 모델, `claude-*` 0건 |
| 프록시 health | `"upstream":"https://token-plan…"` |

주의 두 가지:

- 크루에게 "너 무슨 모델이야?" 라고 물으면 하네스 고정 문구(`Lazzy AI`)로 답한다. 증거가 아니다.
- 트랜스크립트를 `grep '"model":"[^"]*"'` 로 세면 도구 입력 안의 문자열까지 잡혀 오탐이 난다.
  반드시 jsonl을 파싱해 `type=="assistant"` 행의 `message.model` 만 센다(`verify.sh` 가 그렇게 한다).

## 함정 (실측)

| 증상 | 원인 | 해결 |
|---|---|---|
| 크루가 "Claude가 아직 시작하지 못했어요" | env에 `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1` → `--channels ignored` | 그 줄 **삭제** 후 재시작 |
| 크루가 메시지를 못 받음 | 가드가 크루 홈 `settings.json` 을 알리바바로 덮음 | 가드는 `.claude/willd-stream` 있는 홈을 건너뛰어야 함 |
| 새 크루만 우회 안 됨 | 크루는 별도 유닛·별도 HOME | `aliyun-guard.timer` 가 새 유닛 자동 배선 |
| Lazzy 업데이트 후 원복 | 앱이 `/etc/willd/claude.env`, `settings.json` 재작성 | `aliyun-guard` 또는 `install.sh` 재실행 |
| 크루 생성 실패 `no_container_runtime` | WSL에 podman 없음 | `apt-get install -y podman tini uidmap slirp4netns` |
| `x-api-key` 경로로 나감 | `ANTHROPIC_API_KEY` 미설정 | `ANTHROPIC_AUTH_TOKEN` 과 같은 값으로 설정 |

## 파일

```
install.ps1                  Windows 원라이너
AI-INSTALL.md                AI가 따라 하는 설치 계약서
env/aliyun.env.example       환경변수 템플릿 (키 없음)
scripts/bootstrap.sh         원샷 설치 (다운로드 + install.sh)
scripts/aliyun-claude-launch 메인 세션 실행 래퍼
scripts/aliyun-lazzy-apply   메인 세션 재적용
scripts/aliyun-apply-all     전 유닛 drop-in 작성 + 재시작
scripts/aliyun-guard         주기 유지보수 (새 크루 배선, 메인 홈 재고정)
scripts/install.sh / uninstall.sh / verify.sh
systemd/aliyun-guard.service / .timer
docs/images/                 배너·아키텍처·요청경로 도해 (svg + png)
```

## 제거

```powershell
wsl.exe -d Lazzy -u root -e bash -lc '/opt/lazzy-alibaba/scripts/uninstall.sh'
```

## 보안

- 토큰은 `/etc/willd/aliyun.env` (root:claude, 640) 한 곳에만. 저장소·로그·채팅에 남기지 않는다.
- 크루 유닛에는 앱 자체 비밀(`WILLD_AGENT_TOKEN`)이 들어 있다 → 유닛 파일을 그대로 커밋하지 말 것.
- 이 저장소의 스크립트는 비밀을 읽기만 하고 출력하지 않는다(`verify.sh` 는 마스킹한다).

## 관련 프로젝트

- [sovit79/jcode-alibaba-token-plan](https://github.com/sovit79/jcode-alibaba-token-plan) — 같은 token-plan 키를 jcode 코딩 에이전트에 연결 (Windows 검증, 5함정 기록)
- 배경 글: https://sovit79.github.io/jcode-alibaba-token-plan/

## License

MIT — [LICENSE](LICENSE)


---

## ☕ 후원 (Solana)

```
7ezFFRe8fvEPPFySXcgUZoh9sHWN7De7gDCEVceVgDGm
```

SOL·USDC·USDT 모두 이 주소 하나로 받는다 (SPL 네트워크). **SPL 외 네트워크로 보내면 회수 불가**이며, 이 주소와 다른 주소를 요구하는 사람은 전부 사기다. 유료 애는 스토어 구매가 가장 좋은 후원, 코인은 그 다음이다.
