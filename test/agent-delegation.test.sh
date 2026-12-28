#!/bin/sh
# The check patterns are meant literally, so single quotes are intended.
# shellcheck disable=SC2016
# Checks on the baked sub-agent definitions, the delegation rule file and
# the image defaults that go with them (see
# openspec/changes/agent-token-budget). The image is not built here.
#
# Usage: sh test/agent-delegation.test.sh
set -eu

SCRIPT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
AGENTS="$SCRIPT_DIR/agents"
RULE="$SCRIPT_DIR/rules/agent-delegation.md"
DOCKERFILE="$SCRIPT_DIR/Dockerfile"

PASS=0
FAIL=0
check() {
    # check <message> <command...>
    msg="$1"
    shift
    if "$@" >/dev/null 2>&1; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); echo "FAIL: $msg"; fi
}

# front_matter <file>: the lines between the opening and closing ---
front_matter() {
    awk 'NR==1 && $0=="---" {fm=1; next} fm && $0=="---" {exit} fm' "$1"
}

for agent in chunk-builder chunk-reviewer command-runner; do
    f="$AGENTS/$agent.md"
    check "$agent: file exists" test -f "$f"
    [ -f "$f" ] || continue
    check "$agent: front matter opens the file" sh -c "head -n1 '$f' | grep -qx -- '---'"
    fm="$(front_matter "$f")"
    check "$agent: name: $agent" sh -c "printf '%s\n' \"\$1\" | grep -qx \"name: \$2\"" _ "$fm" "$agent"
    check "$agent: has a description" sh -c "printf '%s\n' \"\$1\" | grep -qE '^description: .{40,}'" _ "$fm"
    check "$agent: model: haiku" sh -c "printf '%s\n' \"\$1\" | grep -qx 'model: haiku'" _ "$fm"
    check "$agent: has a tools line" sh -c "printf '%s\n' \"\$1\" | grep -qE '^tools: '" _ "$fm"
    check "$agent: tools exclude Agent" sh -c "! printf '%s\n' \"\$1\" | grep -E '^tools: ' | grep -qw 'Agent'" _ "$fm"
    check "$agent: says not to return code, diffs or raw output" grep -qi 'no code, diffs or raw' "$f"
    check "$agent: says not to read whole docs, specs or design files" grep -qi 'never read whole docs, specs or design files' "$f"
done

for agent in chunk-reviewer command-runner; do
    f="$AGENTS/$agent.md"
    [ -f "$f" ] || continue
    fm="$(front_matter "$f")"
    check "$agent: tools exclude Edit and Write" sh -c "! printf '%s\n' \"\$1\" | grep -E '^tools: ' | grep -qwE 'Edit|Write'" _ "$fm"
done

if [ -f "$AGENTS/chunk-builder.md" ]; then
    check "chunk-builder: reply limit of 5 lines" grep -qi 'at most 5 lines' "$AGENTS/chunk-builder.md"
    check "chunk-builder: one behaviour per call" grep -qi 'one behaviour' "$AGENTS/chunk-builder.md"
    check "chunk-builder: failing test first" grep -qi 'failing test first' "$AGENTS/chunk-builder.md"
    check "chunk-builder: stops with too big" grep -q '`too big`' "$AGENTS/chunk-builder.md"
    check "chunk-builder: one behaviour may touch the files it needs" grep -qi 'may touch the files it needs' "$AGENTS/chunk-builder.md"
    check "chunk-builder: not limited to one file and its test" sh -c "! grep -qi 'one file and its test' '$AGENTS/chunk-builder.md'"
fi
if [ -f "$AGENTS/command-runner.md" ]; then
    check "command-runner: reply limit of 5 lines" grep -qi 'at most 5 lines' "$AGENTS/command-runner.md"
    check "command-runner: replies only after commands finish" grep -qi 'do not reply until every command has finished' "$AGENTS/command-runner.md"
    check "command-runner: missing output file is failed" grep -qi 'expected output file is missing' "$AGENTS/command-runner.md"
fi
if [ -f "$AGENTS/chunk-reviewer.md" ]; then
    check "chunk-reviewer: at most 10 findings" grep -qi 'at most 10 findings' "$AGENTS/chunk-reviewer.md"
    check "chunk-reviewer: file:line - problem format" grep -q 'file:line - problem' "$AGENTS/chunk-reviewer.md"
    check "chunk-reviewer: no findings reply" grep -q '`no findings`' "$AGENTS/chunk-reviewer.md"
fi

check "Dockerfile copies agents/ to /opt/agents" grep -qE '^COPY .* agents/? /opt/agents/?$' "$DOCKERFILE"
check ".dockerignore lets agents/ into the build context" grep -qx '!agents/\*\*' "$SCRIPT_DIR/.dockerignore"

# --- rule file ---
check "rule file exists" test -f "$RULE"
if [ -f "$RULE" ]; then
    check "rule file is under 4000 bytes" test "$(wc -c < "$RULE")" -lt 4000
    for agent in chunk-builder chunk-reviewer command-runner; do
        check "rule file names $agent" grep -q "$agent" "$RULE"
    done
    check "rule file: never tell an agent to read the docs" grep -qi 'never tell an agent to read the docs' "$RULE"
    check "rule file: no model by default" grep -qi 'do not pass `model`' "$RULE"
    check "rule file: never Opus for sub-agents" grep -qi 'never use opus' "$RULE"
    check "rule file: mentions /clear" grep -q '/clear' "$RULE"
    check "rule file: mentions SendMessage" grep -q 'SendMessage' "$RULE"
    check "rule file: only a single behaviour goes to sonnet after too big" grep -qi 'only a single behaviour goes to `chunk-builder` with `model: sonnet`' "$RULE"
    check "rule file: never build with general-purpose" grep -qi 'never send building work to `general-purpose`' "$RULE"
    check "rule file: never tell an agent not to split" grep -qi 'never tell an agent not to split' "$RULE"
    check "rule file: one behaviour per brief" grep -qi 'one behaviour per `chunk-builder` brief' "$RULE"
    check "rule file: baked agent start cost" grep -q '14k' "$RULE"
    check "rule file: general-purpose start cost" grep -q '36k' "$RULE"
    check "rule file: chunk not limited to one file and its test" sh -c "! grep -qi 'one file and its test' '$RULE'"
    check "rule file: file-disjoint parallel work" grep -qi 'file-disjoint' "$RULE"
    check "rule file: split a brief with more than one behaviour" grep -qi 'more than one behaviour.*split' "$RULE"
    check "rule file: Sonnet only for a single behaviour" grep -qi 'only for one behaviour' "$RULE"
    check "rule file: code or tests are not design judgement" grep -qi 'code or tests from a brief is not design judgement' "$RULE"
    check "rule file: never read agent output" grep -qi 'never read an agent.s output file or transcript' "$RULE"
fi
check "Dockerfile copies rules/ to /opt/rules" grep -qE '^COPY .* rules/? /opt/rules/?$' "$DOCKERFILE"
check "Dockerfile copies hooks/ to /opt/hooks" grep -qE '^COPY .* hooks/? /opt/hooks/?$' "$DOCKERFILE"
check ".dockerignore lets hooks/ into the build context" grep -qxF '!hooks/**' "$SCRIPT_DIR/.dockerignore"
check ".dockerignore lets rules/ into the build context" grep -qx '!rules/\*\*' "$SCRIPT_DIR/.dockerignore"

# --- image environment defaults ---
check "Dockerfile sets default sub-agent model to haiku" grep -qx 'ENV CLAUDE_CODE_SUBAGENT_MODEL=haiku' "$DOCKERFILE"
check "Dockerfile sets auto-compact threshold to 25" grep -qx 'ENV CLAUDE_AUTOCOMPACT_PCT_OVERRIDE=25' "$DOCKERFILE"

echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
