# AntiGravity-K-Flow

Claude Code가 한국어 산문을 직접 쓰지 않고 **Antigravity CLI(`agy`)** 에 위임하도록 만드는 Claude Code 플러그인.

Claude의 한국어 문체가 마음에 안 들 때 쓴다. Claude는 자료 수집·구조 설계·사실 검증만 맡고, 실제 한국어 문장은 `agy`가 쓴다.

```
사용자 요청
  → Claude: 자료 수집 · 구조 설계 · 브리프 작성 (.k-write/brief-*.md)
    → agy CLI (gemini-3.1-pro-high): 한국어 본문 생성
      → Claude: 브리프 대조 검증 · 조립 · 저장
```

## 설치

Claude Code에서:

```
/plugin marketplace add newrise0410/antigravity-k-flow
/plugin install k-flow@antigravity-k-flow
```

설치 후 `/k-flow:k-write`로 쓴다.

### 사전 준비

[Antigravity CLI](https://antigravity.google/)가 설치돼 있고 PATH에 잡혀야 한다.

```bash
agy models   # 목록이 나오면 준비 완료
```

## 사용

```
/k-flow:k-write 이번 주 팀 주간보고 써줘
/k-flow:k-write --revise docs/intro.md
```

슬래시 명령을 안 써도 된다. "보고서 써줘", "공지 작성해줘", "이 글 번역투 좀 걷어내줘"처럼 말하면 스킬이 자동으로 걸린다.

코드, 커밋 메시지, 짧은 대화 답변, 영어 문서에는 걸리지 않는다.

## 무엇이 달라지나

같은 사실을 주고 재작성시킨 결과.

| | 문장 |
|---|---|
| 전 | 먼저, 본 프로젝트는 매우 중요한 혁신적인 시도라고 할 수 있습니다. 또한 결제 모듈의 리팩터링을 통해 결제 실패율이 2.1%에서 0.4%로 개선되는 것이 확인되었습니다. … 종합하면, 지속적인 모니터링이 매우 중요하다고 할 수 있습니다. |
| 후 | 본 프로젝트는 새로운 시도입니다. 결제 모듈을 리팩터링하여 결제 실패율을 2.1%에서 0.4%로 개선했습니다. … 이관을 마친 뒤에도 시스템을 지속해서 모니터링하겠습니다. |

수치와 날짜는 그대로 두고 번역투(`~을 통해`, `~라고 할 수 있다`), 기계적 연결어(`먼저`, `또한`, `종합하면`), 상투적 마무리만 걷어낸다.

## 핵심 규칙

`skills/k-write/SKILL.md`에 있는 규칙 중 중요한 것.

- **Claude는 agy가 쓴 문장을 고쳐 쓰지 않는다.** 결과가 나쁘면 브리프를 고쳐 다시 호출한다. 허용되는 건 섹션 이어붙이기, 코드펜스·메타 문장 제거 같은 기계적 편집뿐이다.
- **agy는 브리프에 있는 사실만 쓴다.** 없는 사실은 `[확인 필요: …]`로 표시하고, Claude가 결과를 브리프와 대조해 검증한다.
- 브리프와 결과물은 작업 디렉터리의 `.k-write/`에 남는다. 재호출·비교용이다.

## 설계 근거 (실측)

`agy` CLI를 직접 재보고 정한 것들.

| 확인한 것 | 결과 | 설계 반영 |
|-----------|------|-----------|
| `agy -p "…"` 비대화형 실행 | 한글 입출력 정상, 약 10~30초 | 기본 호출 방식 |
| agy에게 파일을 읽게 함 | 권한 프롬프트에 막혀 auto-denied | 자료를 프롬프트에 인라인으로 넣는다 |
| `--dangerously-skip-permissions`로 파일 읽기 | 되지만 1분 48초, 출력 중복 | 쓰지 않는다 |
| stdin 파이프 | agy가 읽지 않음 | 쓰지 않는다 |
| 명령줄 길이 한도 | 12,000자 통과 / 25,000자 실패 (약 32KB) | 브리프 8,000자 상한, 초과 시 섹션 분할 |
| `--output-format json` | `conversation_id`, `status`, `response` 반환 | CID를 받아 이어쓰기에 사용 |
| `--conversation <id>` | 앞선 맥락·문체 유지 | 긴 문서를 섹션별로 나눠 써도 톤이 유지됨 |

## 구성

```
.claude-plugin/           플러그인·마켓플레이스 매니페스트
skills/k-write/
  SKILL.md                파이프라인, 브리프 템플릿, 검증 체크리스트
  prompts/write.ko.md     새로 쓸 때의 한국어 문장 지침
  prompts/revise.ko.md    다시 쓸 때의 지침 (사실·구조 보존)
  scripts/agy-write.sh    브리프 → agy 호출 → 결과 저장 + 검증
install.ps1               로컬 개발용 설치 스크립트
```

`agy-write.sh`는 Claude Code 없이 단독으로도 쓸 수 있다.

```bash
bash skills/k-write/scripts/agy-write.sh --brief brief.md --out out.md
bash skills/k-write/scripts/agy-write.sh --help
```

## 로컬 개발

플러그인 설치 대신 저장소를 `~/.claude/skills`에 직접 이어 붙인다(Windows, 관리자 권한 불필요).

```powershell
pwsh -File .\install.ps1              # 디렉터리 정션 생성 → /k-write 로 사용
pwsh -File .\install.ps1 -Copy        # 정션 대신 복사
pwsh -File .\install.ps1 -Uninstall   # 제거
```

저장소 파일을 고치면 정션을 통해 즉시 반영된다. 플러그인과 로컬 설치를 동시에 하면 `/k-flow:k-write`와 `/k-write`가 함께 뜨니 하나만 쓰는 걸 권한다.

## 요구 사항

- Antigravity CLI (`agy`)
- Git Bash — Claude Code Bash 도구 기본, 스크립트가 bash로 동작한다
- Python (선택) — 없으면 이어쓰기(`--conversation`) 없이 텍스트 모드로만 동작

## 라이선스

MIT
