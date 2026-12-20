#!/bin/sh
# The baked web skills (see openspec/changes/bake-web-skills). The image is
# not built here.
#
# Usage: sh test/web-skills.test.sh
set -eu

DOCKERFILE="$(cd "$(dirname "$0")/.." && pwd)/Dockerfile"
PASS=0
FAIL=0
check() {
    msg="$1"
    shift
    if "$@" >/dev/null 2>&1; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); echo "FAIL: $msg"; fi
}
has() { grep -qF -- "$1" "$DOCKERFILE"; }
# before <text> <text>: the first line holding $1 comes before that of $2
before() {
    a="$(grep -nF -- "$1" "$DOCKERFILE" | head -n1 | cut -d: -f1)"
    b="$(grep -nF -- "$2" "$DOCKERFILE" | head -n1 | cut -d: -f1)"
    [ -n "$a" ] && [ -n "$b" ] && [ "$a" -lt "$b" ]
}

check "installs modern-web-guidance" has 'npm install -g modern-web-guidance@latest'
check "a new release reruns the install" before 'ADD https://registry.npmjs.org/modern-web-guidance/latest ' 'npm install -g modern-web-guidance@latest'
check "copies the packaged skill" has '/skills/modern-web-guidance/SKILL.md" /opt/skills/modern-web-guidance/'
check "command turns telemetry off" has '--telemetry=false'
check "Claude Code's telemetry variable is not set" sh -c "! grep -qE '^ENV +DISABLE_TELEMETRY' '$DOCKERFILE'"
check "fetches frontend-design" has '/opt/skills/frontend-design/SKILL.md'
check "a changed frontend-design is fetched again" before 'ADD https://raw.githubusercontent.com/anthropics/skills/main/skills/frontend-design/SKILL.md ' 'mkdir -p /opt/skills/frontend-design'

echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
