#!/bin/sh
# The check patterns are meant literally, so single quotes are intended.
# shellcheck disable=SC2016
# The baked mutation testing and test integrity skills
# (see openspec/changes/bake-mutation-skills). The image is not built here.
#
# Usage: sh test/mutation-skills.test.sh
set -eu

SCRIPT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
PASS=0
FAIL=0
check() {
    msg="$1"
    shift
    if "$@" >/dev/null 2>&1; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); echo "FAIL: $msg"; fi
}

for skill in stryker-mutation-test test-integrity-sweep; do
    f="$SCRIPT_DIR/skills/$skill/SKILL.md"
    check "$skill: name in front matter" grep -qx "name: $skill" "$f"
    check "$skill: has a description" grep -qE '^description: .{40,}' "$f"
    check "$skill: Dockerfile copies it" grep -qE "^COPY .*skills/$skill /opt/skills/$skill\$" "$SCRIPT_DIR/Dockerfile"
done

f="$SCRIPT_DIR/skills/stryker-mutation-test/SKILL.md"
check "stryker: JSON reporter for .NET" grep -q 'dotnet stryker --reporter json' "$f"
check "stryker: no text report" grep -qi 'never rely on a text report' "$f"
check "stryker: reads with jq" grep -q '`jq`' "$f"

echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
