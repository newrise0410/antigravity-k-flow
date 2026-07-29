#!/usr/bin/env bash
# agy-write.sh — 브리프 파일을 agy CLI에 넘겨 한국어 본문을 생성한다.
# 자료는 명령줄 인자로 인라인 전달한다(파일 읽기 권한 프롬프트 회피 + 속도).
set -u

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SKILL_DIR=$(dirname "$SCRIPT_DIR")

MODEL="gemini-3.1-pro-high"
STYLE="$SKILL_DIR/prompts/write.ko.md"
BRIEF=""
OUT=""
CID=""
TIMEOUT="240s"   # Bash 도구 타임아웃(300s)보다 먼저 끝나야 읽을 수 있는 에러가 남는다
WITH_STYLE=0
MAX_BYTES=28000   # Windows 명령줄 한도(약 32KB) 대비 여유분

usage() {
  cat <<'USAGE'
usage: agy-write.sh --brief <file> [options]

  --brief <file>        브리프 파일 (필수). <자료> 블록을 담은 텍스트.
  --out <file>          결과 저장 경로. 없으면 stdout으로 본문 출력.
  --model <name>        기본 gemini-3.1-pro-high (agy models 로 목록 확인)
  --style <file|none>   지침 파일. 기본 prompts/write.ko.md, none이면 미첨부.
  --conversation <id>   이어쓰기. 지정하면 지침을 다시 보내지 않는다.
  --with-style          --conversation 과 함께 지침을 강제로 다시 보낼 때.
  --timeout <dur>       agy --print-timeout 값. 기본 240s.

본문은 --out 파일(또는 stdout)로, 아래 요약은 stderr로 나간다:
  CID=<conversation_id>
  STATUS=<SUCCESS|...>
  CHARS=<생성 글자 수>
  OUT=<저장 경로 또는 ->
USAGE
}

# 값이 필요한 옵션인데 값이 없으면 shift 2 가 실패하고 루프가 무한히 돈다.
need_val() {
  [ "$2" -ge 2 ] || { echo "ERROR: $1 옵션에 값이 없다." >&2; exit 2; }
}

while [ $# -gt 0 ]; do
  case "$1" in
    --brief)        need_val "$1" "$#"; BRIEF="$2"; shift 2;;
    --out)          need_val "$1" "$#"; OUT="$2"; shift 2;;
    --model)        need_val "$1" "$#"; MODEL="$2"; shift 2;;
    --style)        need_val "$1" "$#"; STYLE="$2"; shift 2;;
    --conversation) need_val "$1" "$#"; CID="$2"; shift 2;;
    --timeout)      need_val "$1" "$#"; TIMEOUT="$2"; shift 2;;
    --with-style)   WITH_STYLE=1; shift;;
    -h|--help)      usage; exit 0;;
    *) echo "ERROR: 알 수 없는 옵션: $1" >&2; usage >&2; exit 2;;
  esac
done

command -v agy >/dev/null 2>&1 || {
  echo "ERROR: agy CLI를 찾을 수 없다. Antigravity CLI 설치 후 PATH 확인." >&2; exit 3; }

[ -n "$BRIEF" ] || { echo "ERROR: --brief 는 필수." >&2; exit 2; }
[ -f "$BRIEF" ] || { echo "ERROR: 브리프 파일 없음: $BRIEF" >&2; exit 2; }

# 존재하지 않아도 되는 경로까지 정규화한다(--out 은 아직 없는 파일일 수 있다).
abspath() {
  local d b
  d=$(dirname -- "$1"); b=$(basename -- "$1")
  d=$(cd -- "$d" 2>/dev/null && pwd) || { echo "$1"; return; }
  echo "$d/$b"
}

if [ -n "$OUT" ]; then
  OUT_DIR=$(dirname -- "$OUT")
  [ -d "$OUT_DIR" ] || mkdir -p -- "$OUT_DIR" 2>/dev/null
  [ -d "$OUT_DIR" ] || { echo "ERROR: --out 상위 디렉터리를 만들 수 없다: $OUT_DIR" >&2; exit 2; }
  # 입력 파일을 결과로 덮어쓰면 원본이 사라진다.
  for src in "$BRIEF" "$STYLE"; do
    [ "$src" = "none" ] && continue
    if [ "$(abspath "$OUT")" = "$(abspath "$src")" ]; then
      echo "ERROR: --out 이 입력 파일과 같다: $OUT" >&2; exit 2
    fi
  done
fi

# 지침 첨부 여부: 이어쓰기면 기본 미첨부(이미 대화 맥락에 있음)
ATTACH_STYLE=1
[ "$STYLE" = "none" ] && ATTACH_STYLE=0
[ -n "$CID" ] && [ "$WITH_STYLE" -eq 0 ] && ATTACH_STYLE=0

if [ "$ATTACH_STYLE" -eq 1 ]; then
  [ -f "$STYLE" ] || { echo "ERROR: 지침 파일 없음: $STYLE" >&2; exit 2; }
  PROMPT=$(cat "$STYLE"; printf '\n\n'; cat "$BRIEF")
else
  PROMPT=$(cat "$BRIEF")
fi

BYTES=$(printf '%s' "$PROMPT" | wc -c | tr -d ' ')
if [ "$BYTES" -gt "$MAX_BYTES" ]; then
  echo "ERROR: 프롬프트 ${BYTES}바이트 (한글 약 $((BYTES / 3))자). 한도 ${MAX_BYTES}바이트 초과." >&2
  echo "       브리프를 섹션 단위로 나눠 --conversation 으로 이어서 호출할 것." >&2
  exit 4
fi

# Windows 스토어의 python.exe 스텁처럼 PATH 에는 있으나 실행되지 않는 것을 걸러낸다.
PY=""
for c in python python3 py; do
  if command -v "$c" >/dev/null 2>&1 && "$c" -c "pass" >/dev/null 2>&1; then PY="$c"; break; fi
done

ARGS=(--print-timeout "$TIMEOUT" --model "$MODEL")
[ -n "$CID" ] && ARGS+=(--conversation "$CID")

ERRFILE=$(mktemp)
RAWFILE=$(mktemp)
trap 'rm -f "$ERRFILE" "$RAWFILE"' EXIT

if [ -n "$PY" ]; then
  agy "${ARGS[@]}" --output-format json -p "$PROMPT" >"$RAWFILE" 2>"$ERRFILE"
else
  agy "${ARGS[@]}" --output-format text -p "$PROMPT" >"$RAWFILE" 2>"$ERRFILE"
fi
RC=$?

if [ "$RC" -ne 0 ]; then
  # 실패해도 JSON 이면 error 필드에 사람이 읽을 이유가 들어 있다. 원본 JSON을 통째로 뱉지 않는다.
  MSG=""
  if [ -n "$PY" ] && [ "$(head -c 1 "$RAWFILE" 2>/dev/null)" = "{" ]; then
    MSG=$("$PY" -c '
import io, json, sys
try:
    sys.stdout.reconfigure(encoding="utf-8")
except Exception:
    pass
try:
    d = json.load(io.open(sys.argv[1], encoding="utf-8"))
    sys.stdout.write(d.get("error") or d.get("status") or "")
except Exception:
    pass
' "$RAWFILE" 2>/dev/null)
  fi
  echo "ERROR: agy 실행 실패 (exit $RC)${MSG:+ — $MSG}" >&2
  head -20 "$ERRFILE" >&2
  [ -n "$MSG" ] || head -5 "$RAWFILE" >&2
  exit 5
fi

# 권한 거부 감지. 본문 어디든 검사하면 원고에 'auto-denied' 같은 단어가 있을 때
# 오탐하므로, agy가 실패 메시지만 단독으로 뱉는 첫 줄에서만 판정한다.
# JSON 모드({로 시작)는 아래 파서가 status와 본문 첫 줄로 판정한다.
FIRST_LINE=$(head -1 "$RAWFILE" 2>/dev/null)
case "$FIRST_LINE" in
  \{*) ;;
  *"no output produced"*|*"auto-denied"*)
    echo "ERROR: agy가 권한 문제로 응답을 내지 못했다. 브리프에 파일을 읽거나 명령을 실행하라는 지시가 없는지 확인할 것." >&2
    head -5 "$RAWFILE" >&2
    exit 6;;
esac

if [ -n "$PY" ]; then
  "$PY" - "$RAWFILE" "${OUT:--}" <<'PYEOF'
import io, json, sys

# Windows 기본 코드페이지로 나가면 한글 메시지가 깨진다.
for _s in (sys.stderr, sys.stdout):
    try:
        _s.reconfigure(encoding="utf-8")
    except Exception:
        pass

raw_path, out_path = sys.argv[1], sys.argv[2]
raw = io.open(raw_path, encoding="utf-8", errors="replace").read()

try:
    data = json.loads(raw)
except Exception:
    sys.stderr.write("ERROR: agy JSON 응답 파싱 실패\n" + raw[:500] + "\n")
    sys.exit(7)

status = data.get("status", "UNKNOWN")
cid = data.get("conversation_id", "")
text = (data.get("response") or "").strip("\n")

# 모델이 글 전체를 코드펜스로 감싼 경우만 벗겨낸다
lines = text.split("\n")
if len(lines) >= 2 and lines[0].lstrip().startswith("```") and lines[-1].strip() == "```":
    text = "\n".join(lines[1:-1])
text = text.strip("\n") + "\n"

if status != "SUCCESS":
    sys.stderr.write("ERROR: agy status=%s\n%s\n" % (status, raw[:500]))
    sys.exit(8)
if not text.strip():
    # JSON 모드에서 권한이 거부되면 status=SUCCESS 인데 response 가 빈 문자열로 온다.
    sys.stderr.write("ERROR: agy가 빈 응답을 냈다. 브리프가 파일 읽기나 명령 실행을 "
                     "요구하면 권한이 거부돼 이렇게 된다. 자료를 브리프 안에 직접 넣을 것.\n")
    sys.exit(6)

# 텍스트 모드에서는 권한 거부 메시지가 본문 대신 단독 한 줄로 온다. 첫 줄에서만 판정해 오탐을 막는다.
first_line = text.strip().split("\n", 1)[0]
if "no output produced" in first_line or "auto-denied" in first_line:
    sys.stderr.write("ERROR: agy가 권한 문제로 응답을 내지 못했다. "
                     "브리프에 파일을 읽거나 명령을 실행하라는 지시가 없는지 확인할 것.\n"
                     + first_line + "\n")
    sys.exit(6)

if out_path != "-":
    with io.open(out_path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)

sys.stderr.write("CID=%s\nSTATUS=%s\nCHARS=%d\nOUT=%s\n"
                 % (cid, status, len(text.replace("\n", "")), out_path))
if out_path == "-":
    sys.stdout.write(text)
PYEOF
  PRC=$?
  [ "$PRC" -ne 0 ] && exit "$PRC"
else
  # python 없음: 텍스트 모드 폴백 (conversation_id 사용 불가)
  if [ -z "$(tr -d '[:space:]' < "$RAWFILE")" ]; then
    echo "ERROR: 빈 응답" >&2; exit 9
  fi
  if [ -n "$OUT" ]; then cp "$RAWFILE" "$OUT"; else cat "$RAWFILE"; fi
  {
    echo "CID="
    echo "STATUS=SUCCESS"
    echo "CHARS=$(tr -d '\n' < "$RAWFILE" | wc -m | tr -d ' ')"
    echo "OUT=${OUT:--}"
  } >&2
fi

exit 0
