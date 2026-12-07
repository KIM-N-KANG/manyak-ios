#!/bin/sh
# PR을 올리기 전에 로컬에서 돌리는 전체 검증입니다. 린트, 전체 단위 테스트, 시뮬레이터용 Debug 빌드, 앱 호스트 테스트를 차례로 돌립니다.
# 이 저장소에는 CI가 없어 이 스크립트가 유일한 자동 검증입니다. 통과한 출력을 PR 본문 검증 절에 남깁니다.
# 각 단계의 xcodebuild 출력은 build/verify 아래 로그 파일로 보내고 화면에는 단계별 결과와 걸린 시간만 남깁니다.
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

LOGS="build/verify"
rm -rf "$LOGS"
mkdir -p "$LOGS"

# 검증하는 동안 커밋이나 작업 트리가 바뀌면 통과 기록을 남기지 않도록 시작할 때의 상태를 적어 둡니다.
snapshot() {
    echo "$(git rev-parse HEAD) $(git status --porcelain | cksum)"
}
BEFORE="$(snapshot)"

step() {
    NAME="$1"
    LOG="$LOGS/$2.log"
    shift 2
    START="$(date +%s)"
    if "$@" > "$LOG" 2>&1; then
        echo "통과  $NAME ($(($(date +%s) - START))초)"
    else
        echo "실패  $NAME ($(($(date +%s) - START))초). 로그: $LOG" >&2
        grep -E "error:|✘|\*\* (TEST|BUILD) FAILED" "$LOG" | head -20 >&2 || true
        exit 1
    fi
}

step "린트" lint scripts/lint.sh
step "전체 단위 테스트" test scripts/test.sh
step "앱 빌드" build scripts/build.sh
step "앱 호스트 테스트" test-app scripts/test-app.sh

if [ "$(snapshot)" != "$BEFORE" ]; then
    echo "실패  검증하는 동안 커밋이나 작업 트리가 바뀌었습니다. 다시 돌립니다." >&2
    exit 1
fi

HEAD="$(git rev-parse --short HEAD)"
if [ -n "$(git status --porcelain)" ]; then
    HEAD="$HEAD + 커밋하지 않은 변경"
else
    # pre-push 훅이 같은 내용을 다시 검증하지 않도록 통과한 트리를 남깁니다. 커밋하지 않은 변경이 있으면 남기지 않습니다.
    git rev-parse "HEAD^{tree}" > "$LOGS/passed"
fi
echo "검증 통과: $HEAD"
