#!/bin/sh
# Backs the delegation rules (rules/agent-delegation.md) with Claude Code
# hooks. Usage: delegation-guard.sh agent|bash|context, hook JSON on stdin.
# See openspec/changes/enforce-delegation-hooks. Anything unreadable is
# allowed silently.
MODE="${1:-}"
command -v jq >/dev/null 2>&1 || exit 0
INPUT="$(cat)"
printf '%s' "$INPUT" | jq -e . >/dev/null 2>&1 || exit 0

say() { # say <text>: add context for the model, never block
    jq -cn --arg e "$EVENT" --arg c "$1" '{hookSpecificOutput:{hookEventName:$e,additionalContext:$c}}'
}
is_subagent() { [ -n "$(printf '%s' "$INPUT" | jq -r '.agent_id // .agent_type // empty')" ]; }

case "$MODE" in
agent)
    type="$(printf '%s' "$INPUT" | jq -r '.tool_input.subagent_type | if . == null or . == "" then "general-purpose" else . end')"
    [ "$type" = "general-purpose" ] || exit 0
    text="$(printf '%s' "$INPUT" | jq -r '(.tool_input.description // "") + " " + (.tool_input.prompt // "")')"
    if printf '%s' "$text" | grep -qiE '\b(implement|build|tests?|tdd|mutation|stryker|red-green|refactor|wire|finish)\b'; then
        echo "Denied: general-purpose starts at about 36k tokens and must not build, test or run mutation work. Split it into one-behaviour briefs for chunk-builder, send runs to command-runner, and scoped reviews to chunk-reviewer." >&2
        exit 2
    fi
    ;;
bash)
    EVENT=PreToolUse
    is_subagent && exit 0
    cmd="$(printf '%s' "$INPUT" | jq -r '.tool_input.command // empty')"
    if printf '%s' "$cmd" | grep -qE '(dotnet[[:space:]]+(test|build)|go[[:space:]]+test|pytest|npm[[:space:]]+(run[[:space:]]+)?test|stryker)'; then
        say "This build, test or mutation run will put its whole output in the main context. Send it to command-runner and read the short reply instead."
    fi
    ;;
context)
    EVENT=PostToolUse
    is_subagent && exit 0
    tp="$(printf '%s' "$INPUT" | jq -r '.transcript_path // empty')"
    [ -f "$tp" ] || exit 0
    size="$(tail -n 200 "$tp" | jq -rs '[.[] | select(.type=="assistant") | .message.usage | select(.)] | last | ((.input_tokens // 0) + (.cache_creation_input_tokens // 0) + (.cache_read_input_tokens // 0))' 2>/dev/null)"
    case "$size" in '' | *[!0-9]*) exit 0 ;; esac
    warn="${DELEGATION_CONTEXT_WARN:-120000}"
    step="${DELEGATION_CONTEXT_STEP:-40000}"
    [ "$step" -ge 1 ] 2>/dev/null || step=40000
    [ "$size" -ge "$warn" ] || exit 0
    band=$(((size - warn) / step + 1))
    sid="$(printf '%s' "$INPUT" | jq -r '.session_id // "none"' | tr -c 'A-Za-z0-9_-' '_')"
    state="${TMPDIR:-/tmp}/claude-delegation-$sid"
    last="$(cat "$state" 2>/dev/null || echo 0)"
    [ "$band" -gt "$last" ] || exit 0
    echo "$band" > "$state"
    say "The main context is about $((size / 1000))k tokens and every turn re-reads it. Finish this chunk, keep the state on disk, and tell the user that /clear is safe."
    ;;
esac
exit 0
