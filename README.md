# Lazzy × Alibaba Cloud Model Studio (Anthropic-compatible)

Lazzy 데스크톱 앱의 Claude 세션(메인 세션 + 크루)을 **Anthropic 대신 Alibaba Cloud Model Studio의
Anthropic 호환 엔드포인트**로 라우팅한다. 앱 UI는 여전히 "Claude 크루 정상"으로 보고하고,
실제 추론은 사용자가 지정한 모델(예: `deepseek-v4.1-flash`, `qwen3.8-max`, `glm-5.4`)이 수행한다.

> 이 저장소는 개인 PC에서 검증한 구성 절차만 담는다. 토큰은 저장소에 없다(템플릿만 제공).
> 사용하는 구독/키의 약관을 준수하는 것은 사용자 책임이다.

---

## 1. 왜 앱의 "Claude 키 / ChatGPT 키" 입력칸으로는 안 되는가

Lazzy의 키 입력칸은 **키만** 받고 base URL 입력란이 없다. 그래서 무엇을 넣든 요청은
`lazzy.chat/api/proxy/...` 로 나가 진짜 Anthropic/OpenAI에 도달한다. 즉 그 칸은 우회 지점이 아니다.

우회 지점은 앱이 아니라 **PC 안의 실행 계층**이다. Lazzy는 로컬 WSL distro(`Lazzy`)에서
systemd 유닛으로 Claude Code를 띄운다:

```
claude-session.service                 메인 세션
claude-session-crew-<id>.service       크루마다 하나 (별도 HOME)
```

이 유닛들의 환경변수와 각 HOME의 `.claude/settings.json`, 그리고 크루별 로컬
스트림 프록시(`.claude/willd-stream/`)의 upstream을 알리바바로 돌리면 추론 경로가 바뀐다.

## 2. 구조

```
Lazzy 앱 (Electron, Windows)
  └─ WSL distro "Lazzy"
       ├─ willd-agent            (lazzy.chat 연결, 터널)
       ├─ claude-session         메인 Claude Code 세션
       │    HOME=/home/claude
       │      .claude/settings.json  env.ANTHROPIC_BASE_URL
       └─ claude-session-crew-*  크루 세션 (크루당 1개)
            HOME=/home/claude/lazzy-sub-crew-<id>
              .claude/settings.json       → http://127.0.0.1:<port>/<secret>  (로컬 프록시)
              .claude/willd-stream/       → 로컬 → upstream
```

세 계층을 각각 잡아야 한다.

| 계층 | 값 | 잡는 방법 |
|---|---|---|
| 유닛 환경변수 | `ANTHROPIC_BASE_URL`, `ANTHROPIC_AUTH_TOKEN`, `ANTHROPIC_MODEL` … | systemd drop-in `EnvironmentFile=/etc/willd/aliyun.env` |
| 메인 홈 | `settings.json` 의 `env.ANTHROPIC_BASE_URL` | `aliyun-guard` 가 주기적으로 재고정 |
| 크루 홈 | 로컬 프록시 URL (**건드리면 안 됨**) | `STREAM_PROXY_UPSTREAM` 으로 프록시 upstream만 교체 |

크루 홈의 base URL을 직접 알리바바로 덮으면 Claude Code의 `--channels`(텔레그램 주입) 경로가
죽어 크루가 메시지를 받지 못한다. 그래서 가드는 프록시가 있는 홈은 건드리지 않는다.

## 3. 요구사항

- Windows + Lazzy 데스크톱(크루가 이 PC에서 실행되는 구성)
- WSL distro `Lazzy` 에 대한 root 접근
- `podman` (크루 프로비저닝용. 없으면 앱이 `no_container_runtime` 으로 실패)
- Alibaba Cloud Model Studio **token-plan** API 키 (Anthropic 호환 경로 `/apps/anthropic`)

## 4. 설치

```bash
# 1) 이 저장소를 Windows 쪽으로 복사한 뒤, Lazzy distro 안에서 실행
wsl.exe -d Lazzy -u root

mkdir -p /opt/lazzy-alibaba
# (저장소 파일을 /opt/lazzy-alibaba 로 복사)
cd /opt/lazzy-alibaba

# 2) 환경파일 생성 — 키는 여기서만 입력한다 (레포에 절대 커밋하지 않는다)
cp env/aliyun.env.example /etc/willd/aliyun.env
vi /etc/willd/aliyun.env          # ANTHROPIC_AUTH_TOKEN / ANTHROPIC_API_KEY 채우기
chown root:claude /etc/willd/aliyun.env && chmod 640 /etc/willd/aliyun.env

# 3) 적용
./scripts/install.sh
```

`install.sh` 가 하는 일:

1. 스크립트를 `/usr/local/bin` 에 설치
2. 모든 `claude-session*.service` 에 `60-aliyun.conf` drop-in 작성 후 `daemon-reload`
3. 유닛 재시작
4. `aliyun-guard.service` + `aliyun-guard.timer`(3분) 설치 — 새 크루 유닛 자동 배선, 메인 홈 재고정

## 5. 검증 (성공 판정은 결과물로만)

```bash
# (a) 프로세스가 실제로 어떤 base URL / 모델을 들고 있는가
PID=$(pgrep -x claude | head -1)
tr '\0' '\n' < /proc/$PID/environ | grep -E '^(ANTHROPIC_BASE_URL|ANTHROPIC_MODEL|CLAUDE_MODEL)'
# 기대: ANTHROPIC_BASE_URL=https://token-plan.<region>.maas.aliyuncs.com/apps/anthropic

# (b) 크루 트랜스크립트에 기록된 실제 응답 모델 (assistant 행의 message.model만 집계)
#     raw grep으로 세면 본문/도구 입력에 들어 있는 "model":"sonnet" 문자열까지 잡혀 오탐이 난다.
python3 -c '
import json,glob,sys,collections
c=collections.Counter()
for f in glob.glob(sys.argv[1]+"/*.jsonl"):
    for line in open(f,errors="replace"):
        try: r=json.loads(line)
        except Exception: continue
        if r.get("type")=="assistant":
            m=(r.get("message") or {}).get("model")
            if m: c[m]+=1
print(c.most_common())' $HOME/.claude/projects/*/
# 기대: 전부 사용자가 지정한 모델 (claude-* 가 0건)

# (c) 크루 로컬 프록시 upstream
curl -s http://127.0.0.1:<port>/<secret>/__stream_proxy/health
# 기대: "upstream":"https://token-plan...","ok":true
```

주의: 크루에게 "너 무슨 모델이야?" 라고 물으면 하네스 고정 문구(`Lazzy AI`)로 답한다.
그 답은 모델 증거가 아니다. 위 (a)(b)(c)만 증거로 인정한다.

`scripts/verify.sh` 가 위 세 가지를 한 번에 수집한다.

## 6. 함정 (실측)

| 증상 | 원인 | 해결 |
|---|---|---|
| 크루가 `컴퓨터는 연결됐는데 크루(Claude)가 아직 시작하지 못했어요` | env에 `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1` → `--channels ignored`, `Channels are not currently available` | 그 변수를 **삭제**하고 유닛 재시작 |
| 크루가 메시지를 못 받음 | 가드가 크루 홈 `settings.json` 의 로컬 프록시 URL을 알리바바로 덮음 | 가드는 `.claude/willd-stream` 이 있는 홈을 건너뛰어야 함 |
| 새 크루만 우회가 안 됨 | 크루는 별도 유닛/별도 HOME → 기존 drop-in 미적용 | `aliyun-guard.timer` 가 새 유닛을 자동 배선 |
| Lazzy 업데이트 후 원복 | 앱이 `/etc/willd/claude.env`, `settings.json` 을 다시 씀 | `aliyun-lazzy-apply` / `aliyun-apply-all`, 가드 타이머 |
| 크루 생성 실패 `no_container_runtime` | WSL에 podman 없음 | `apt-get install -y podman tini uidmap slirp4netns` 후 앱에서 재시도 |
| `x-api-key` 헤더 경로로 나감 | `ANTHROPIC_API_KEY` 미설정 | `ANTHROPIC_AUTH_TOKEN` 과 같은 값으로 설정 |

## 7. 파일

```
env/aliyun.env.example        환경변수 템플릿 (키 없음)
scripts/aliyun-claude-launch  메인 세션 실행 래퍼 (willd env → aliyun.env 순서로 로드)
scripts/aliyun-lazzy-apply    메인 세션 재적용 (앱 업데이트 후)
scripts/aliyun-apply-all      전 유닛(메인+크루) drop-in 작성 + 재시작
scripts/aliyun-guard          주기 유지보수 (새 크루 자동 배선, 메인 홈 재고정)
scripts/install.sh            설치
scripts/verify.sh             검증 수집
scripts/uninstall.sh          제거
systemd/aliyun-guard.service  유지보수 유닛
systemd/aliyun-guard.timer    3분 주기
```

## 8. 제거

```bash
./scripts/uninstall.sh
# 앱을 재시작하면 Lazzy가 자기 설정(원래 Anthropic 경로)으로 되돌린다
```

## 9. 보안

- 토큰은 `/etc/willd/aliyun.env` (root:claude, 640) 한 곳에만 둔다. 저장소·로그·채팅에 남기지 않는다.
- 크루 유닛 파일에는 `WILLD_AGENT_TOKEN` 등 앱 자체 비밀이 들어 있다 → **유닛 파일을 그대로 커밋하지 말 것**.
- 이 저장소의 스크립트는 비밀을 읽기만 하고 출력하지 않는다(`verify.sh` 는 값을 마스킹한다).

## License

MIT — `LICENSE` 참조.