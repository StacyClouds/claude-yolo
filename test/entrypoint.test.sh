#!/bin/sh
# Tests for entrypoint.sh's default status line (see
# openspec/changes/bake-statusline-into-image). entrypoint.sh is run against
# temporary host/local/baked directories, selected through its
# CLAUDE_YOLO_* path overrides, with a stub `tini` on PATH so the final
# `exec tini -- "$@"` returns immediately. No Docker daemon is needed.
#
# Usage: sh test/entrypoint.test.sh
set -eu

SCRIPT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
ENTRYPOINT="$SCRIPT_DIR/entrypoint.sh"

PASS_COUNT=0
FAIL_COUNT=0

pass() {
    PASS_COUNT=$((PASS_COUNT + 1))
}

fail() {
    FAIL_COUNT=$((FAIL_COUNT + 1))
    echo "FAIL: $1"
}

# entrypoint.sh rewrites settings.json and .claude.json under its configured
# paths. Without overrides those are the real /home/node paths, so refuse to
# run any scenario unless every path is overridable.
for var in HOST_CLAUDE LOCAL_CLAUDE CLAUDE_JSON BAKED_SKILLS BAKED_AGENTS BAKED_RULES BAKED_HOOKS BAKED_STATUSLINE OPENSPEC_BAKED SERENA_BIN ASPIRE_BIN; do
    if grep -qE "^$var=\"\\$\\{CLAUDE_YOLO_$var:-" "$ENTRYPOINT"; then
        pass
    else
        fail "entrypoint.sh must set $var from CLAUDE_YOLO_$var, defaulting to its current value"
    fi
done
if [ "$FAIL_COUNT" -ne 0 ]; then
    echo "Refusing to run scenarios against real paths: $FAIL_COUNT failed, $PASS_COUNT passed"
    exit 1
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

STUB_BIN="$WORK/bin"
mkdir -p "$STUB_BIN"
printf '#!/bin/sh\nexit 0\n' > "$STUB_BIN/tini"
chmod +x "$STUB_BIN/tini"

DEFAULT_STATUS_COMMAND='bash ~/.claude/statusline-command.sh'

# new_sandbox <name>: fresh host/local/baked directories under $WORK/<name>,
# with a baked default script and no host content yet.
new_sandbox() {
    SB="$WORK/$1"
    HOST="$SB/host"
    LOCAL="$SB/local"
    BAKED="$SB/baked-statusline"
    mkdir -p "$HOST" "$LOCAL" "$BAKED"
    echo '# baked default' > "$BAKED/statusline-command.sh"
    mkdir -p "$SB/baked-hooks"
    echo "# stub" > "$SB/baked-hooks/delegation-guard.sh"
}

run_entrypoint() {
    HOST_ARG="${1:-$HOST}"
    PATH="$STUB_BIN:$PATH" \
    CLAUDE_YOLO_HOST_CLAUDE="$HOST_ARG" \
    CLAUDE_YOLO_LOCAL_CLAUDE="$LOCAL" \
    CLAUDE_YOLO_CLAUDE_JSON="$SB/claude.json" \
    CLAUDE_YOLO_BAKED_SKILLS="${SKILLS_STUB:-$SB/no-baked-skills}" \
    CLAUDE_YOLO_BAKED_AGENTS="${AGENTS_STUB:-$SB/no-baked-agents}" \
    CLAUDE_YOLO_BAKED_RULES="${RULES_STUB:-$SB/no-baked-rules}" \
    CLAUDE_YOLO_BAKED_HOOKS="${HOOKS_STUB:-$SB/baked-hooks}" \
    CLAUDE_YOLO_BAKED_STATUSLINE="$BAKED" \
    CLAUDE_YOLO_OPENSPEC_BAKED="$SB/no-openspec-baked" \
    CLAUDE_YOLO_SERENA_BIN="$SB/no-serena" \
    CLAUDE_YOLO_ASPIRE_BIN="${ASPIRE_STUB:-$SB/no-aspire}" \
        sh "$ENTRYPOINT" true >"$SB/out" 2>"$SB/err" || {
            fail "$CURRENT: entrypoint exited non-zero: $(cat "$SB/err")"
            return 1
        }
}

expect_file_content() {
    # expect_file_content <file> <expected> <message>
    if [ -f "$1" ]; then
        got="$(cat "$1")"
    else
        got='<missing>'
    fi
    if [ "$got" = "$2" ]; then
        pass
    else
        fail "$CURRENT: $3 (expected '$2', got '$got')"
    fi
}

expect_status_line() {
    # expect_status_line <command> <message>
    actual="$(jq -c '.statusLine' "$LOCAL/settings.json" 2>/dev/null || echo '<unreadable>')"
    want="$(jq -cn --arg c "$1" '{type: "command", command: $c, padding: 0}')"
    if [ "$actual" = "$want" ]; then
        pass
    else
        fail "$CURRENT: $2 (expected $want, got $actual)"
    fi
}

# --- Host provides neither script nor setting ---
CURRENT="neither script nor setting"
new_sandbox neither
echo '{"theme":"dark"}' > "$HOST/settings.json"
if run_entrypoint; then
    expect_file_content "$LOCAL/statusline-command.sh" '# baked default' "default script is installed"
    expect_status_line "$DEFAULT_STATUS_COMMAND" "statusLine runs the script"
fi

# --- No host ~/.claude folder ---
CURRENT="no host folder"
new_sandbox nohost
if run_entrypoint "$SB/does-not-exist"; then
    expect_file_content "$LOCAL/statusline-command.sh" '# baked default' "default script is installed"
    expect_status_line "$DEFAULT_STATUS_COMMAND" "statusLine runs the script"
fi

# --- Host provides its own script ---
CURRENT="host script"
new_sandbox hostscript
echo '# host script' > "$HOST/statusline-command.sh"
echo '{}' > "$HOST/settings.json"
if run_entrypoint; then
    expect_file_content "$LOCAL/statusline-command.sh" '# baked default' "host script is ignored in favour of the baked one"
fi

# --- Host provides its own statusLine setting ---
CURRENT="host statusLine"
new_sandbox hostsetting
echo '{"statusLine":{"type":"command","command":"echo custom","padding":2}}' > "$HOST/settings.json"
if run_entrypoint; then
    actual="$(jq -c '.statusLine' "$LOCAL/settings.json")"
    want="$(jq -cn --arg c "$DEFAULT_STATUS_COMMAND" '{type: "command", command: $c, padding: 0}')"
    if [ "$actual" = "$want" ]; then
        pass
    else
        fail "$CURRENT: host statusLine must be replaced by the container's (got $actual)"
    fi
fi

# --- Host provides a script but no statusLine setting ---
CURRENT="host script without setting"
new_sandbox scriptnosetting
echo '# host script' > "$HOST/statusline-command.sh"
echo '{}' > "$HOST/settings.json"
if run_entrypoint; then
    expect_file_content "$LOCAL/statusline-command.sh" '# baked default' "baked script is used"
    expect_status_line "$DEFAULT_STATUS_COMMAND" "statusLine runs the baked script"
fi

# --- Default script is refreshed on a volume that holds an older default ---
CURRENT="stale default"
new_sandbox stale
echo '{}' > "$HOST/settings.json"
echo '# old default' > "$LOCAL/statusline-command.sh"
if run_entrypoint; then
    expect_file_content "$LOCAL/statusline-command.sh" '# baked default' "a newer baked default replaces the old one"
fi

# --- Repeated starts on the same volume ---
CURRENT="repeated starts"
new_sandbox repeat
echo '{}' > "$HOST/settings.json"
if run_entrypoint; then
    first="$(jq -S . "$LOCAL/settings.json")"
    if run_entrypoint; then
        second="$(jq -S . "$LOCAL/settings.json")"
        if [ "$first" = "$second" ] && [ "$(jq '[.statusLine] | length' "$LOCAL/settings.json")" -eq 1 ]; then
            pass
        else
            fail "$CURRENT: settings.json must be identical after a second start"
        fi
        expect_status_line "$DEFAULT_STATUS_COMMAND" "statusLine is unchanged after a second start"
    fi
fi

# --- --ports: port plan in CLAUDE.md ---
run_entrypoint_ports() {
    CLAUDE_YOLO_BASE_PORT="$1" CLAUDE_YOLO_PORT_COUNT=20 run_entrypoint
}

CURRENT="ports requested"
new_sandbox ports
echo '# host rules' > "$HOST/CLAUDE.md"
if run_entrypoint_ports 5100; then
    if grep -qF "5100-5119" "$LOCAL/CLAUDE.md" && grep -qF "# host rules" "$LOCAL/CLAUDE.md" \
        && grep -qF "http://0.0.0.0:5102" "$LOCAL/CLAUDE.md"; then pass; else fail "$CURRENT: port plan appended after host CLAUDE.md"; fi
fi

CURRENT="ports rerun does not duplicate"
if run_entrypoint_ports 5100; then
    n="$(grep -c 'claude-yolo-ports:begin' "$LOCAL/CLAUDE.md")"
    if [ "$n" = 1 ]; then pass; else fail "$CURRENT: expected 1 block, got $n"; fi
fi

CURRENT="ports not requested strips stale block"
new_sandbox noports
printf '# mine\n<!-- claude-yolo-ports:begin -->\nstale\n<!-- claude-yolo-ports:end -->\n' > "$LOCAL/CLAUDE.md"
if run_entrypoint; then
    expect_file_content "$LOCAL/CLAUDE.md" '# mine' "stale port block removed, rest kept"
fi


# --- Aspire MCP server registration (openspec/changes/register-aspire-mcp) ---
new_aspire_stub() {
    ASPIRE_STUB="$SB/aspire-stub"
    printf '#!/bin/sh\nexit 0\n' > "$ASPIRE_STUB"
    chmod +x "$ASPIRE_STUB"
}
want_aspire() {
    jq -cn --arg c "$1" '{command: $c, args: ["agent","mcp"], env: {}, type: "stdio"}'
}

CURRENT="aspire registered when binary exists"
new_sandbox aspire
new_aspire_stub
if (cd "$SB" && run_entrypoint); then
    got="$(jq -c '.mcpServers.aspire' "$SB/claude.json")"
    if [ "$got" = "$(want_aspire "$ASPIRE_STUB")" ]; then pass; else fail "$CURRENT: got $got"; fi
    if [ ! -e "$SB/.mcp.json" ]; then pass; else fail "$CURRENT: .mcp.json must not be created"; fi
fi

CURRENT="aspire stale entry replaced, serena kept"
new_sandbox aspirestale
new_aspire_stub
echo '{"mcpServers":{"aspire":{"command":"old","args":[]},"serena":{"command":"s"}}}' > "$SB/claude.json"
if run_entrypoint; then
    got="$(jq -c '.mcpServers.aspire' "$SB/claude.json")"
    if [ "$got" = "$(want_aspire "$ASPIRE_STUB")" ]; then pass; else fail "$CURRENT: stale entry not replaced, got $got"; fi
    got="$(jq -r '.mcpServers.serena.command' "$SB/claude.json")"
    if [ "$got" = "s" ]; then pass; else fail "$CURRENT: serena entry lost, got $got"; fi
fi

CURRENT="aspire skipped when binary missing"
new_sandbox aspiremissing
unset ASPIRE_STUB
if run_entrypoint; then
    if [ "$(jq '.mcpServers.aspire // "none"' "$SB/claude.json")" = '"none"' ]; then pass; else fail "$CURRENT: aspire must not be registered"; fi
fi

# --- host-services skill backfill (openspec/changes/add-host-services-skill) ---
CURRENT="host-services skill backfilled when host has none"
new_sandbox skillfill
unset ASPIRE_STUB
SKILLS_STUB="$SCRIPT_DIR/skills"
if run_entrypoint; then
    if [ -f "$LOCAL/skills/host-services/SKILL.md" ]; then pass; else fail "$CURRENT: skill not copied"; fi
fi

CURRENT="host-provided host-services skill wins"
new_sandbox skillhost
mkdir -p "$HOST/skills/host-services"
echo 'host version' > "$HOST/skills/host-services/SKILL.md"
if run_entrypoint; then
    expect_file_content "$LOCAL/skills/host-services/SKILL.md" 'host version' "host skill must not be overridden"
fi
unset SKILLS_STUB

# --- baked skills stay current (openspec/changes/bake-mutation-skills) ---
CURRENT="older copy of a baked skill is replaced"
new_sandbox skillrefresh
SKILLS_STUB="$SCRIPT_DIR/skills"
mkdir -p "$LOCAL/skills/stryker-mutation-test" "$LOCAL/skills/mine"
echo 'old version' > "$LOCAL/skills/stryker-mutation-test/SKILL.md"
echo 'my skill' > "$LOCAL/skills/mine/SKILL.md"
mkdir -p "$HOST/skills/test-integrity-sweep"
echo 'host version' > "$HOST/skills/test-integrity-sweep/SKILL.md"
if run_entrypoint; then
    expect_file_content "$LOCAL/skills/stryker-mutation-test/SKILL.md" "$(cat "$SKILLS_STUB/stryker-mutation-test/SKILL.md")" "baked skill must replace the older copy"
    expect_file_content "$LOCAL/skills/test-integrity-sweep/SKILL.md" 'host version' "host skill must win"
    expect_file_content "$LOCAL/skills/mine/SKILL.md" 'my skill' "other skills must be left alone"
fi
unset SKILLS_STUB

# --- baked agents and delegation rule backfill (openspec/changes/agent-token-budget) ---
CURRENT="baked agents and delegation rule backfilled when host has none"
new_sandbox agentfill
AGENTS_STUB="$SCRIPT_DIR/agents"
RULES_STUB="$SCRIPT_DIR/rules"
if run_entrypoint; then
    for f in agents/chunk-builder.md agents/chunk-reviewer.md agents/command-runner.md rules/agent-delegation.md; do
        if [ -f "$LOCAL/$f" ]; then pass; else fail "$CURRENT: $f not copied"; fi
    done
fi

CURRENT="host-provided agent and rule files win"
new_sandbox agenthost
mkdir -p "$HOST/agents" "$HOST/rules"
echo 'host agent' > "$HOST/agents/chunk-builder.md"
echo 'host rule' > "$HOST/rules/agent-delegation.md"
if run_entrypoint; then
    expect_file_content "$LOCAL/agents/chunk-builder.md" 'host agent' "host agent must not be overridden"
    expect_file_content "$LOCAL/rules/agent-delegation.md" 'host rule' "host rule must not be overridden"
fi
CURRENT="rebuilt image's agent and rule files replace older copies on the volume"
new_sandbox agentstale
mkdir -p "$LOCAL/agents" "$LOCAL/rules"
echo 'old image agent' > "$LOCAL/agents/chunk-builder.md"
echo 'old image rule' > "$LOCAL/rules/agent-delegation.md"
if run_entrypoint; then
    if cmp -s "$LOCAL/agents/chunk-builder.md" "$AGENTS_STUB/chunk-builder.md"; then pass; else fail "$CURRENT: stale agent kept"; fi
    if cmp -s "$LOCAL/rules/agent-delegation.md" "$RULES_STUB/agent-delegation.md"; then pass; else fail "$CURRENT: stale rule kept"; fi
fi
unset AGENTS_STUB RULES_STUB

# --- --secrets guardrails (openspec/changes/share-host-user-secrets) ---
SECRET_RULE='Read(//home/node/.microsoft/usersecrets/**)'
SECRET_BEGIN='<!-- claude-yolo-secrets:begin -->'

CURRENT="secrets guardrails added"
new_sandbox secrets
echo '# host rules' > "$HOST/CLAUDE.md"
echo '{"permissions":{"deny":["Bash(rm -rf *)"]}}' > "$HOST/settings.json"
CLAUDE_YOLO_SECRETS=1
export CLAUDE_YOLO_SECRETS
if run_entrypoint && run_entrypoint; then
    n="$(grep -cF "$SECRET_BEGIN" "$LOCAL/CLAUDE.md" || true)"
    if [ "$n" = 1 ]; then pass; else fail "$CURRENT: expected exactly 1 CLAUDE.md block after two starts, got $n"; fi
    if grep -qF '# host rules' "$LOCAL/CLAUDE.md" && grep -qF '/home/node/.microsoft/usersecrets' "$LOCAL/CLAUDE.md" \
        && grep -qi 'never' "$LOCAL/CLAUDE.md"; then pass; else fail "$CURRENT: block must name the folder and say never, and keep host content"; fi
    n="$(jq --arg r "$SECRET_RULE" '[(.permissions.deny // [])[] | select(. == $r)] | length' "$LOCAL/settings.json")"
    if [ "$n" = 1 ]; then pass; else fail "$CURRENT: expected the Read rule exactly once, got $n"; fi
    n="$(jq '[(.permissions.deny // [])[] | select(startswith("Grep(") or startswith("Glob("))] | length' "$LOCAL/settings.json")"
    if [ "$n" = 0 ]; then pass; else fail "$CURRENT: no Grep/Glob rules may be added (Claude Code ignores them)"; fi
    if jq -e '(.permissions.deny // []) | index("Bash(rm -rf *)")' "$LOCAL/settings.json" >/dev/null; then pass; else fail "$CURRENT: unrelated deny rule lost"; fi
fi
unset CLAUDE_YOLO_SECRETS

CURRENT="secrets guardrails removed when not requested"
new_sandbox nosecrets
printf '# mine\n%s\nstale\n<!-- claude-yolo-secrets:end -->\n' "$SECRET_BEGIN" > "$LOCAL/CLAUDE.md"
jq -n --arg r "$SECRET_RULE" '{permissions:{deny:["Bash(rm -rf *)", $r]}}' > "$LOCAL/settings.json"
if run_entrypoint; then
    if grep -qF "$SECRET_BEGIN" "$LOCAL/CLAUDE.md" || grep -qF stale "$LOCAL/CLAUDE.md"; then fail "$CURRENT: stale CLAUDE.md block must be removed"; else pass; fi
    if grep -qF '# mine' "$LOCAL/CLAUDE.md"; then pass; else fail "$CURRENT: other CLAUDE.md content must stay"; fi
    if jq -e --arg r "$SECRET_RULE" '(.permissions.deny // []) | index($r)' "$LOCAL/settings.json" >/dev/null; then fail "$CURRENT: stale deny rule must be removed"; else pass; fi
    if jq -e '(.permissions.deny // []) | index("Bash(rm -rf *)")' "$LOCAL/settings.json" >/dev/null; then pass; else fail "$CURRENT: unrelated deny rule must stay"; fi
fi


# --- Host hooks (openspec/changes/rewrite-host-hook-paths) ---
CURRENT="host hook paths"
new_sandbox hooks
mkdir -p "$HOST/hooks"
echo '// hook' > "$HOST/hooks/heal.mjs"
jq -n '{hooks:{SessionStart:[{hooks:[
    {type:"command", command:"\"/Users/someone/.claude/hooks/heal.mjs\""},
    {type:"command", command:"node /home/other/.claude/hooks/heal.mjs"},
    {type:"command", command:"/Users/someone/project/.claude/hooks/keep.sh"}]}]}}' > "$HOST/settings.json"
if run_entrypoint; then
    got="$(jq -r '.hooks.SessionStart[0].hooks[].command' "$LOCAL/settings.json")"
    want="\"$LOCAL/hooks/heal.mjs\"
node $LOCAL/hooks/heal.mjs
/Users/someone/project/.claude/hooks/keep.sh"
    if [ "$got" = "$want" ]; then pass; else fail "$CURRENT: expected '$want', got '$got'"; fi
    expect_file_content "$LOCAL/hooks/heal.mjs" '// hook' "host hooks folder must be synced"
fi

# --- context-mode's brief rewriting (openspec/changes/tighten-agent-delegation) ---
# write_hooks <file>: a plugin hook file with Agent, Bash and Read entries
write_hooks() {
    mkdir -p "$(dirname "$1")"
    jq -n '{hooks:{PreToolUse:[{matcher:"Agent"},{matcher:"Bash"},{matcher:"Read"}],Stop:[{matcher:""}]}}' > "$1"
}
matchers() {
    jq -r '[.hooks.PreToolUse[].matcher] | join(",")' "$1"
}
CACHE_HOOKS=plugins/cache/context-mode/context-mode/1.0.0/hooks/hooks.json
MARKET_HOOKS=plugins/marketplaces/context-mode/hooks/hooks.json
OTHER_HOOKS=plugins/cache/other/other/1.0.0/hooks/hooks.json

CURRENT="context-mode Agent hook removed"
new_sandbox ctxhook
for f in "$CACHE_HOOKS" "$MARKET_HOOKS" "$OTHER_HOOKS"; do write_hooks "$HOST/$f"; done
if run_entrypoint; then
    for f in "$CACHE_HOOKS" "$MARKET_HOOKS"; do
        got="$(matchers "$LOCAL/$f")"
        if [ "$got" = "Bash,Read" ]; then pass; else fail "$CURRENT: $f has '$got'"; fi
        got="$(jq '.hooks.Stop | length' "$LOCAL/$f")"
        if [ "$got" = 1 ]; then pass; else fail "$CURRENT: $f lost its other hooks"; fi
        got="$(matchers "$HOST/$f")"
        if [ "$got" = "Agent,Bash,Read" ]; then pass; else fail "$CURRENT: host $f changed to '$got'"; fi
    done
    got="$(matchers "$LOCAL/$OTHER_HOOKS")"
    if [ "$got" = "Agent,Bash,Read" ]; then pass; else fail "$CURRENT: another plugin's hooks changed to '$got'"; fi
fi

CURRENT="context-mode not installed"
new_sandbox ctxnone
if run_entrypoint; then pass; fi

CURRENT="unreadable context-mode hook file"
new_sandbox ctxbad
mkdir -p "$(dirname "$HOST/$CACHE_HOOKS")"
echo 'not json' > "$HOST/$CACHE_HOOKS"
write_hooks "$HOST/$MARKET_HOOKS"
if run_entrypoint; then
    expect_file_content "$LOCAL/$CACHE_HOOKS" 'not json' "unreadable file must be left as it was"
    got="$(matchers "$LOCAL/$MARKET_HOOKS")"
    if [ "$got" = "Bash,Read" ]; then pass; else fail "$CURRENT: readable copy not patched, got '$got'"; fi
fi

# --- delegation hooks (openspec/changes/enforce-delegation-hooks) ---
hook_commands() { jq -r --arg e "$1" '[.hooks[$e][]? | .matcher + "|" + (.hooks[]?.command)] | join(";")' "$LOCAL/settings.json" 2>/dev/null; }

CURRENT="delegation hooks registered"
new_sandbox hooks1
echo '{"hooks":{"PreToolUse":[{"matcher":"Read","hooks":[{"type":"command","command":"echo mine"}]}]}}' > "$HOST/settings.json"
if run_entrypoint; then
    got="$(hook_commands PreToolUse)"
    case "$got" in *"Agent|"*"delegation-guard.sh agent"*) pass ;; *) fail "$CURRENT: agent hook missing: $got" ;; esac
    case "$got" in *"Bash|"*"delegation-guard.sh bash"*) pass ;; *) fail "$CURRENT: bash hook missing: $got" ;; esac
    case "$got" in *"Read|echo mine"*) pass ;; *) fail "$CURRENT: host hook lost: $got" ;; esac
    got="$(hook_commands PostToolUse)"
    case "$got" in *"delegation-guard.sh context"*) pass ;; *) fail "$CURRENT: context hook missing: $got" ;; esac
    run_entrypoint
    n="$(jq '[.hooks[][]?.hooks[]?.command | select(contains("delegation-guard.sh"))] | length' "$LOCAL/settings.json")"
    if [ "$n" = "3" ]; then pass; else fail "$CURRENT: expected 3 registrations after two runs, got $n"; fi
fi

CURRENT="delegation hooks with no host settings"
new_sandbox hooks2
if run_entrypoint; then
    n="$(jq '[.hooks[][]?.hooks[]?.command | select(contains("delegation-guard.sh"))] | length' "$LOCAL/settings.json")"
    if [ "$n" = "3" ]; then pass; else fail "$CURRENT: expected 3 registrations, got $n"; fi
fi

CURRENT="a hook grouped with the guard is kept"
new_sandbox hooks3
echo '{"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"sh /old/delegation-guard.sh bash"},{"type":"command","command":"echo grouped"}]}]}}' > "$HOST/settings.json"
if run_entrypoint; then
    got="$(hook_commands PreToolUse)"
    case "$got" in *"Bash|echo grouped"*) pass ;; *) fail "$CURRENT: grouped hook lost: $got" ;; esac
    case "$got" in *"/old/delegation-guard.sh"*) fail "$CURRENT: old guard kept: $got" ;; *) pass ;; esac
    n="$(jq '[.hooks.PreToolUse[] | select(.hooks | length == 0)] | length' "$LOCAL/settings.json")"
    if [ "$n" = "0" ]; then pass; else fail "$CURRENT: $n empty matcher entries left"; fi
fi

echo "$PASS_COUNT passed, $FAIL_COUNT failed"
[ "$FAIL_COUNT" -eq 0 ]
