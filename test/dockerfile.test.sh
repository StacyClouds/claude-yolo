#!/bin/sh
# Text checks on the Dockerfile (see openspec/changes/add-procps-tools and
# openspec/changes/agent-token-budget). The image is not built here;
# building is checked manually.
#
# Usage: sh test/dockerfile.test.sh
set -eu

SCRIPT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DOCKERFILE="$SCRIPT_DIR/Dockerfile"

PASS=0
FAIL=0
check() {
    # check <message> <command...>
    msg="$1"
    shift
    if "$@" >/dev/null 2>&1; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); echo "FAIL: $msg"; fi
}

# The final stage is everything after the last FROM line.
final_stage="$(awk '/^FROM /{buf=""} {buf=buf $0 "\n"} END{printf "%s", buf}' "$DOCKERFILE" | sed ':a;/\\$/{N;s/\\\n/ /;ba}')"

check "final stage must apt-get install procps" \
    sh -c "printf '%s' \"\$1\" | grep -qE 'apt-get install [^&]* procps( |\$)'" _ "$final_stage"

# A remote ADD of npm's latest record is re-fetched on every build and only
# reuses the cache when unchanged, so a new Claude Code release forces the
# install below it to rerun on any build, not only `claude-yolo rebuild`.
add_line="$(grep -n '^ADD https://registry.npmjs.org/@anthropic-ai/claude-code/latest ' "$DOCKERFILE" | head -n1 | cut -d: -f1)"
install_line="$(grep -n '@anthropic-ai/claude-code@latest' "$DOCKERFILE" | head -n1 | cut -d: -f1)"
check "Dockerfile ADDs npm's latest claude-code record" test -n "$add_line"
check "the ADD comes before the claude-code install" test "${add_line:-999999}" -lt "${install_line:-0}"

# Go, Svelte and Python tools (openspec/changes/add-go-svelte-python-tools).
in_stage() {
    # in_stage <extended regex>: matches somewhere in the final stage
    printf '%s' "$final_stage" | grep -qE "$1"
}
check "installs the .NET 11 channel" in_stage 'dotnet-install\.sh --channel 11\.0'
check "no .NET preview quality" sh -c "! printf %s \"\$1\" | grep -q -- '--quality preview'" _ "$final_stage"
check "installs the Go toolchain" in_stage 'go\.dev/dl/'
check "Go is on PATH" in_stage '^ENV PATH=.*/usr/local/go/bin'
check "user-installed Go tools are on PATH" in_stage '^ENV PATH=.*/home/node/go/bin'
check "installs gopls" in_stage 'golang\.org/x/tools/gopls@'
check "installs dlv" in_stage 'go-delve/delve/cmd/dlv@'
check "installs golangci-lint" in_stage 'golangci-lint.*install\.sh'
check "installs pip" in_stage 'apt-get install [^&]* python3-pip( |$)'
check "installs venv" in_stage 'apt-get install [^&]* python3-venv( |$)'
check "installs a C compiler" in_stage 'apt-get install [^&]* build-essential( |$)'
check "installs ruff" in_stage 'uv tool install ruff'
check "installs pnpm" in_stage 'npm install -g ([^&]* )?pnpm( |@)'
check "installs typescript" in_stage 'npm install -g ([^&]* )?typescript( |@)'
check "installs the Svelte language server" in_stage 'npm install -g ([^&]* )?svelte-language-server( |@)'
check "installs gremlins" in_stage 'go-gremlins/gremlins/cmd/gremlins@'
check "provides mutmut inside the project environment" in_stage 'uv run --with mutmut mutmut'

echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
