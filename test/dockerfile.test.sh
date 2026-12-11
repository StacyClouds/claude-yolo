#!/bin/sh
# Text checks on the Dockerfile (see openspec/changes/add-procps-tools).
# The image is not built here; building is checked manually.
#
# Usage: sh test/dockerfile.test.sh
set -eu

SCRIPT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DOCKERFILE="$SCRIPT_DIR/Dockerfile"

# The final stage is everything after the last FROM line.
final_stage="$(awk '/^FROM /{buf=""} {buf=buf $0 "\n"} END{printf "%s", buf}' "$DOCKERFILE" | sed ':a;/\\$/{N;s/\\\n/ /;ba}')"

passed=0
failed=0
if printf '%s' "$final_stage" | grep -qE "apt-get install [^&]* procps( |$)"; then
    passed=$((passed + 1))
else
    echo "FAIL: final stage must apt-get install procps"
    failed=$((failed + 1))
fi

if printf '%s' "$final_stage" | grep -qE 'npm install -g .*@anthropic-ai/claude-code@latest([[:space:]]|$)'; then
    passed=$((passed + 1))
else
    echo "FAIL: final stage must install the latest Claude Code"
    failed=$((failed + 1))
fi

echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
