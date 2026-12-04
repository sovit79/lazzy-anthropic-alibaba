# Lazzy를 내 알리바바 모델로 돌리기 — 앱은 못 고쳐도 실행 계층은 고칠 수 있다

> 이 글은 실제로 한 대의 PC에서 끝까지 검증한 절차를 정리한 것이다. 앱 이름·내부 경로는 그대로 적었고,
> 토큰 값은 어디에도 없다. 재현용 스크립트는 [github.com/sovit79/lazzy-anthropic-alibaba](https://github.com/sovit79/lazzy-anthropic-alibaba)에 있다.

## 1. Lazzy가 뭘 하는 앱인지부터

Lazzy는 "AI 크루를 채팅으로 부리는" 데스크톱 앱이다. 채팅창에서 말을 걸면, 내 PC에서 돌아가는
에이전트가 파일을 읽고, 명령을 실행하고, 결과를 다시 채팅으로 보낸다. 클라우드에서 도는 봇이 아니라
**내 컴퓨터의 자원을 쓰는 로컬 에이전트**라는 점이 핵심이다.

구조를 열어 보면 이렇게 되어 있다.

```
Lazzy 앱 (Electron, Windows)
  └─ WSL 배포판 "Lazzy"
       ├─ willd-agent          앱 서버(lazzy.chat)와 연결, 터널 유지
       ├─ claude-session       메인 Claude Code 세션  (HOME=/home/claude)
       └─ claude-session-crew-<id>   크루마다 하나  (크루별 HOME)
```

즉 앱 화면은 얇은 껍데기고, 실제 대화를 처리하는 것은 WSL 안에서 systemd 유닛으로 뜬
Claude Code 프로세스다. 크루를 하나 만들 때마다 유닛이 하나, HOME 디렉터리가 하나 더 생긴다.

여기서 첫 번째 사실이 나온다. **앱이 "Claude 크루"라고 부르는 것은 이름표일 뿐이고,
진짜 모델은 그 유닛의 환경변수가 결정한다.**

## 2. 모델을 바꾸고 싶어서 생긴 문제

내가 원한 것은 두 가지였다.

- 이미 갖고 있는 Alibaba Cloud Model Studio(token-plan) 키로 돌리고 싶다. 그 엔드포인트는
  Anthropic 호환이라 Claude Code가 그대로 붙을 수 있다.
- 모델은 `deepseek-v4.1-flash` 같은 것으로 쓰고 싶다.

당연히 앱 설정의 "Claude 키 입력칸"을 먼저 만졌다. 안 된다. 이유는 간단하다.
**그 칸은 키만 받고 base URL 칸이 없다.** 무엇을 넣든 요청은 `lazzy.chat/api/proxy`를 거쳐
진짜 Anthropic으로 나간다. 키를 바꿔 봐야 "누구 이름으로 요금을 낼지"만 바뀐다.

그래서 결론은 이랬다. 앱 UI는 우회 지점이 아니다. 우회 지점은 **실행 계층**, 즉 WSL 안의
systemd 유닛과 각 HOME의 설정 파일이다.

## 3. 세 계층을 각각 잡아야 한다

![아키텍처](https://raw.githubusercontent.com/sovit79/lazzy-anthropic-alibaba/main/docs/images/architecture.png)

| 계층 | 무엇을 정하나 | 어떻게 잡나 |
|---|---|---|
| 유닛 환경변수 | `ANTHROPIC_BASE_URL`, `ANTHROPIC_AUTH_TOKEN`, `ANTHROPIC_MODEL` | systemd drop-in `EnvironmentFile=/etc/willd/aliyun.env` |
| 메인 HOME | `~/.claude/settings.json`의 `env.ANTHROPIC_BASE_URL` | 3분 주기 가드가 재고정 |
| 크루 HOME | 로컬 스트림 프록시 URL | **건드리면 안 됨.** 프록시 upstream만 교체 |

세 번째가 이 작업의 유일한 함정이고, 동시에 이 글에서 제일 중요한 부분이다.

크루 세션은 `~/.claude/settings.json`의 base URL이 `http://127.0.0.1:<port>/<secret>`인
**로컬 프록시**를 가리킨다. 이 프록시가 앱 서버와 Claude Code 사이에서 메시지를 흘려보내는
통로다. 여기를 알리바바 주소로 직접 덮으면 Claude Code가 `--channels`(메시지 주입)를 포기하고,
크루는 대화를 받지 못한다. 화면에는 "컴퓨터는 연결됐는데 크루가 아직 시작하지 못했어요"가 뜬다.

올바른 방법은 프록시는 그대로 두고, **그 프록시가 바라보는 upstream만** 알리바바로 바꾸는 것이다.
`STREAM_PROXY_UPSTREAM` 환경변수가 그 역할을 한다.

## 4. 두 번째 함정: 기능을 끄는 환경변수

우회를 하다 보면 "불필요한 트래픽을 끄자"는 유혹이 생긴다.
`CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1`.

이걸 넣으면 Claude Code가 채널 기능 자체를 비활성화한다. 로그에 `--channels ignored`가 찍히고,
크루는 메시지를 영영 받지 못한다. 이 변수는 **절대 넣지 않는다.** 넣었다면 지우고 유닛을 재시작해야 한다.

## 5. 세 번째 함정: 새로 만든 크루

크루는 별도 유닛, 별도 HOME이다. 지금 존재하는 크루에 drop-in을 넣어도, 내일 새 크루를 만들면
그 크루는 원래 경로(진짜 Anthropic)로 돈다. 그래서 유지보수가 자동이어야 한다.

해결은 systemd 타이머 하나다. 3분마다 도는 `aliyun-guard`가

- `claude-session*.service` 중 drop-in이 없는 유닛을 찾아 자동으로 추가하고,
- 프록시가 없는 HOME(메인)의 `settings.json` base URL을 다시 고정한다.

Lazzy 업데이트가 설정을 덮어써도 몇 분 안에 원상복구된다. "한 번 설정하고 잊는" 구성이 아니라
"주기적으로 다시 맞추는" 구성이라는 점이 실무적으로 중요했다.

## 6. 검증: 무엇을 증거로 인정할 것인가

여기가 취향이 갈리는 부분이다. 많은 사람이 크루에게 "너 무슨 모델이야?"라고 묻는다.
**그 답은 증거가 아니다.** 이 앱의 크루는 어떤 모델을 쓰든 하네스 고정 문구(`Lazzy AI`)로 답한다.
내가 직접 확인했다. 실제 모델은 `deepseek-v4.1-flash`였고, 대화 답변은 `Lazzy AI`였다.

증거로 인정할 것은 세 가지뿐이다.

```bash
# 1) 프로세스가 실제로 들고 있는 값
tr '\0' '\n' < /proc/<claude pid>/environ | grep ANTHROPIC_BASE_URL
# → https://token-plan.<region>.maas.aliyuncs.com/apps/anthropic

# 2) 크루 트랜스크립트에 기록된 응답 모델 (assistant 행만)
#    raw grep은 도구 입력 안의 "model":"sonnet" 문자열까지 잡아 오탐이 난다
python3 - <<'PY'
import json,glob,collections
c=collections.Counter()
for f in glob.glob('/home/claude/lazzy-sub-*/.claude/projects/*/*.jsonl'):
    for line in open(f,errors='replace'):
        try: r=json.loads(line)
        except Exception: continue
        if r.get('type')=='assistant':
            m=(r.get('message') or {}).get('model')
            if m: c[m]+=1
print(c.most_common())
PY
# → [('deepseek-v4.1-flash', 179)]

# 3) 프록시 upstream
curl -s http://127.0.0.1:<port>/<secret>/__stream_proxy/health
# → "upstream":"https://token-plan...","ok":true
```

두 번째 항목에서 실제로 한 번 속았다. `grep '"model":"sonnet"'`으로 세니 2건이 나왔고,
"일부는 Anthropic으로 샜다"고 판단할 뻔했다. 열어 보니 그 문자열은 도구 호출 입력 안에 들어 있던
텍스트였다. assistant 행의 `message.model`만 세도록 바꾸니 179건 전부 내 모델이었다.
**측정 도구가 틀리면 결론도 틀린다.**

## 7. 설치: 링크 하나로 끝내기

여기까지가 원리이고, 실제로는 세 번 반복할 일이 아니다. 그래서 스크립트로 묶었다.

```powershell
irm https://raw.githubusercontent.com/sovit79/lazzy-anthropic-alibaba/main/install.ps1 | iex
```

키를 한 번 물으면(입력은 화면에 안 보인다) 끝난다. 내부적으로는 배포판 안에 파일을 내려받고,
키를 `/etc/willd/aliyun.env`(root:claude 640)에 쓰고, drop-in을 만들고, 유닛을 재시작하고,
검증까지 출력한다.

AI에게 맡기는 경로도 만들었다. 링크와 함께 이 한 줄을 주면 된다.

```text
Install this repo on my Windows PC: https://github.com/sovit79/lazzy-anthropic-alibaba
Read AI-INSTALL.md and follow it exactly. Ask me only for the API key.
```

`AI-INSTALL.md`에는 AI가 따라야 할 순서, 통과 조건, 그리고 **하면 안 되는 일**(키 출력 금지,
크루 프록시 URL 덮어쓰기 금지, 검증 전 성공 보고 금지)이 적혀 있다. 에이전트에게 일을 맡길 때
계약서를 같이 주는 것과 안 주는 것의 차이가 크다.

## 8. 결과와 한계

- 메인 세션과 크루 모두 `deepseek-v4.1-flash`로 돌아간다. 트랜스크립트 179건 전부 일치.
- 앱 UI는 여전히 "Claude 크루"라고 말한다. 이름표는 바뀌지 않는다. 정상이다.
- 앱 업데이트는 설정을 덮어쓸 수 있다. 가드 타이머가 몇 분 안에 되돌린다.
- 이 구성은 **내 키, 내 PC, 내 책임**이다. 사용하는 구독·키의 약관을 지키는 것은 사용자 몫이고,
  이 글이 그 판단을 대신하지 않는다.
- 앱을 개조한 것이 아니다. 앱이 쓰는 실행 환경의 환경변수를 바꿨을 뿐이고, 제거하면 원래대로 돌아간다.

## 9. 정리

우회는 "앱의 키 칸을 속이는 일"이 아니라 "실행 계층의 좌표를 바꾸는 일"이었다.
그리고 세 계층 중 하나(크루 프록시)는 건드리면 안 되는 곳이었다. 이 차이를 모르면
크루가 조용히 죽는다.

전체 스크립트·도해·5개 언어 문서는 여기 있다.

- 저장소: https://github.com/sovit79/lazzy-anthropic-alibaba
- 바로 설치: `irm https://raw.githubusercontent.com/sovit79/lazzy-anthropic-alibaba/main/install.ps1 | iex`
- 검증: `verify.sh` (증거 3종을 한 번에)