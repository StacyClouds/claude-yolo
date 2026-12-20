#!/bin/sh
# The index of baked Microsoft SQL skills (see openspec/changes/bake-microsoft-sql-skills).
#
# Usage: sh test/microsoft-sql-skills.test.sh
set -eu

SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/scripts/build-sql-skills-index.sh"
PASS=0
FAIL=0
check() {
    msg="$1"
    shift
    if "$@" >/dev/null 2>&1; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); echo "FAIL: $msg"; fi
}

DOCKERFILE="$(cd "$(dirname "$0")/.." && pwd)/Dockerfile"
has() { grep -qF -- "$1" "$DOCKERFILE"; }
absent() { ! grep -qE "$1" "$DOCKERFILE"; }
# before <text> <text>: the first line holding $1 comes before that of $2
before() {
    a="$(grep -nF -- "$1" "$DOCKERFILE" | head -n1 | cut -d: -f1)"
    b="$(grep -nF -- "$2" "$DOCKERFILE" | head -n1 | cut -d: -f1)"
    [ -n "$a" ] && [ -n "$b" ] && [ "$a" -lt "$b" ]
}

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/skills/zeta" "$TMP/skills/alpha"
printf '%s\n' '---' 'name: zeta' 'description: "Quoted zeta description"' '---' 'body' > "$TMP/skills/zeta/SKILL.md"
printf '%s\n' '---' 'name: alpha' 'description: Plain alpha description' '---' 'body' > "$TMP/skills/alpha/SKILL.md"

OUT="$TMP/skills/INDEX.tsv"
run_index() { sh "$SCRIPT" "$TMP/skills"; }

check "script exists" test -f "$SCRIPT"
check "runs on the skills dir" run_index
check "index has exactly 2 lines" sh -c "[ \"\$(wc -l < '$OUT')\" -eq 2 ]"
check "lines are tab-separated" sh -c "[ \"\$(grep -c \"$(printf '\t')\" '$OUT')\" -eq 2 ]"
check "first line is alpha with unquoted description" sh -c "[ \"\$(sed -n 1p '$OUT')\" = \"$(printf 'alpha\tPlain alpha description')\" ]"
check "second line is zeta with quotes stripped" sh -c "[ \"\$(sed -n 2p '$OUT')\" = \"$(printf 'zeta\tQuoted zeta description')\" ]"

check "missing dir exits non-zero" sh -c "! sh '$SCRIPT' '$TMP/does-not-exist' 2>/dev/null"

ROUTER="$(cd "$(dirname "$0")/.." && pwd)/skills/microsoft-sql/SKILL.md"
check "router skill exists" test -f "$ROUTER"
check "router: name in front matter" grep -qx "name: microsoft-sql" "$ROUTER"
check "router: non-empty description" grep -qE '^description: .+' "$ROUTER"
for term in "Azure SQL" "SQL Server" "migration" "SQL container"; do
    check "router: description mentions $term" sh -c "grep '^description: ' '$ROUTER' | grep -q '$term'"
done
for term in "/opt/sql-skills" "INDEX.tsv" "grep" "references/" "scripts/"; do
    check "router: body mentions $term" grep -qF "$term" "$ROUTER"
done

check "router says about 115 skills" grep -qF "Many Microsoft SQL skills (about 115)" "$ROUTER"

check "fetches the microsoft-sql repo HEAD" has 'ADD https://api.github.com/repos/microsoft/microsoft-sql/commits/HEAD '
check "a new commit reruns the install" before 'ADD https://api.github.com/repos/microsoft/microsoft-sql/commits/HEAD ' 'skills add microsoft/microsoft-sql'
check "installs the skills with telemetry off and a scratch home" has 'HOME=/tmp/mssql-skills DO_NOT_TRACK=1 npx -y skills add microsoft/microsoft-sql -g -a claude-code -y'
check "moves the skills to /opt/sql-skills" has 'mv /tmp/mssql-skills/.claude/skills/* /opt/sql-skills/'
check "removes the scratch home" has 'rm -rf /tmp/mssql-skills'
check "builds the index in /opt/sql-skills" has 'sh /tmp/build-sql-skills-index.sh /opt/sql-skills'
check "copies the index script into the image" has 'COPY scripts/build-sql-skills-index.sh /tmp/build-sql-skills-index.sh'
check ".dockerignore keeps the index script" grep -qx '!scripts/build-sql-skills-index.sh' "$(dirname "$DOCKERFILE")/.dockerignore"
check "copies the router skill" has 'COPY --chown=node:node skills/microsoft-sql /opt/skills/microsoft-sql'
check "Claude Code's telemetry variable is not set" absent '^ENV +DISABLE_TELEMETRY'
check "sql-skills is never under /opt/skills" absent '/opt/skills/[^ ]*sql-skills'
check "nothing copies into ~/.claude/skills" absent '^(COPY|ADD) .*\.claude/skills|(cp|mv|ln) .*\.claude/skills/?$'

echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
