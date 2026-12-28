#!/bin/sh
# Rewrites the packaged modern-web-guidance SKILL.md to call the baked command.
# npx or pnpx would fetch a newer release and run it without the wrapper's
# --telemetry=false.
#
# Usage: wrap-web-guidance-skill.sh <SKILL.md>
set -eu

file="$1"

# Drop the whole "Using npx / pnpx" section, then rewrite the examples.
# The backticks are literal text in the skill.
# shellcheck disable=SC2016
awk '/^## / { skip = /^## Using npx/ } !skip' "$file" \
    | sed -E \
        -e 's/(npx|pnpx)( -y| --offline)? modern-web-guidance@latest/modern-web-guidance/g' \
        -e 's/ directly with `npx`/ directly/' \
    > "$file.tmp"
mv "$file.tmp" "$file"

# A new upstream wording must fail the build, not skip the telemetry opt-out.
if grep -nE 'npx|modern-web-guidance@' "$file"; then
    echo "wrap-web-guidance-skill: $file still has an unwrapped call" >&2
    exit 1
fi
