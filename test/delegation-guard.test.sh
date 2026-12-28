#!/bin/sh
# Tests for hooks/delegation-guard.sh (see openspec/changes/enforce-delegation-hooks).
# Usage: sh test/delegation-guard.test.sh
set -eu

SCRIPT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
HOOK="$SCRIPT_DIR/hooks/delegation-guard.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
export TMPDIR="$WORK"

PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $1"; }

# run <mode> <json>: sets CODE, OUT, ERR
run() {
    CODE=0
    printf '%s' "$2" | sh "$HOOK" "$1" >"$WORK/out" 2>"$WORK/err" || CODE=$?
    OUT="$(cat "$WORK/out")"
    ERR="$(cat "$WORK/err")"
}
expect_code() { if [ "$CODE" -eq "$1" ]; then ok; else bad "$2 (exit $CODE, wanted $1)"; fi; }
expect_silent() { if [ -z "$OUT" ] && [ -z "$ERR" ]; then ok; else bad "$1 (out='$OUT' err='$ERR')"; fi; }
expect_out() { if printf '%s' "$OUT" | grep -q -- "$1"; then ok; else bad "$2 (out='$OUT')"; fi; }

[ -f "$HOOK" ] || { echo "FAIL: hooks/delegation-guard.sh missing"; exit 1; }

agent_json() { jq -cn --arg t "$1" --arg d "$2" --arg p "$3" '{tool_name:"Agent",tool_input:({description:$d,prompt:$p} + (if $t=="" then {} else {subagent_type:$t} end))}'; }

# --- agent guard ---
run agent "$(agent_json general-purpose 'Svelte front end live updates' 'Implement the live update component with tests')"
expect_code 2 "general-purpose building brief is denied"
if printf '%s' "$ERR" | grep -q chunk-builder && printf '%s' "$ERR" | grep -q command-runner; then ok; else bad "denial names chunk-builder and command-runner ($ERR)"; fi

run agent "$(agent_json '' 'Back end mutation testing' 'Run stryker and fix survivors')"
expect_code 2 "default type with mutation work is denied"

run agent "$(agent_json general-purpose 'Find usages' 'Search the repo for where PubSub tokens are minted and report the files')"
expect_code 0 "general-purpose research brief passes"
expect_silent "research brief prints nothing"

run agent "$(agent_json chunk-builder 'Build the thing' 'Implement it with tests')"
expect_code 0 "chunk-builder is never denied"

run agent 'not json'
expect_code 0 "unreadable input is allowed"

# --- bash nudge ---
bash_json() { jq -cn --arg c "$1" --argjson extra "${2:-{\}}" '{tool_name:"Bash",tool_input:{command:$c}} + $extra'; }
for c in 'dotnet test src/X' 'cd a && dotnet build' 'go test ./...' 'pytest -q' 'npm test' 'npm run test' 'dotnet stryker' 'npx stryker run'; do
    run bash "$(bash_json "$c")"
    expect_code 0 "nudge never blocks: $c"
    expect_out command-runner "main thread nudged for: $c"
done
run bash "$(bash_json 'ls -la')"
expect_silent "ordinary command is silent"
run bash "$(bash_json "dotnet test" '{"agent_type":"chunk-builder"}')"
expect_silent "agent_type alone marks a sub-agent"
run bash "$(bash_json 'dotnet test' '{"agent_id":"a1"}')"
expect_silent "sub-agent test run is silent"


run agent "$(agent_json '' 'Go wiring' 'Implement it' | jq -c '.tool_input.subagent_type=""')"
expect_code 2 "empty type counts as general-purpose"
run bash "$(bash_json 'dotnet   test')"
expect_out command-runner "extra spaces still nudge"
# --- context warning ---
transcript() { # transcript <tokens>
    jq -cn --argjson n "$1" '{type:"assistant",message:{usage:{input_tokens:1,cache_creation_input_tokens:0,cache_read_input_tokens:($n-1),output_tokens:5}}}' > "$WORK/t.jsonl"
}
ctx_json() { jq -cn --arg s "$1" --arg t "$WORK/t.jsonl" '{tool_name:"Read",session_id:$s,transcript_path:$t}'; }

transcript 50000
run context "$(ctx_json s1)"
expect_silent "small context is silent"

transcript 125000
run context "$(ctx_json s1)"
expect_code 0 "warning never blocks"
expect_out '/clear' "first crossing of 120k warns"
run context "$(ctx_json s1)"
expect_silent "same band does not warn twice"

transcript 165000
run context "$(ctx_json s1)"
expect_out '/clear' "next 40k band warns again"

transcript 200000
run context "$(ctx_json s2)"
expect_out '/clear' "new session warns independently"

transcript 200000
run context "$(jq -cn --arg t "$WORK/t.jsonl" '{session_id:"s3",transcript_path:$t,agent_id:"a1"}')"
expect_silent "sub-agent context is not warned"

transcript 200000
if (export DELEGATION_CONTEXT_STEP=0; run context "$(ctx_json s9)"; [ "$CODE" -eq 0 ]); then ok; else bad "zero step does not crash"; fi
run context "$(jq -cn '{session_id:"s4",transcript_path:"/nonexistent"}')"
expect_code 0 "missing transcript is allowed"
expect_silent "missing transcript is silent"

echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
