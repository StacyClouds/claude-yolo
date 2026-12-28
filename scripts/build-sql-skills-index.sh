#!/bin/sh
# Writes <skills-dir>/INDEX.tsv: one line per <skills-dir>/*/SKILL.md,
# "<folder name>TAB<description>", sorted by folder name.
#
# Usage: sh scripts/build-sql-skills-index.sh <skills-dir>
set -eu

if [ "$#" -ne 1 ]; then
    echo "usage: $0 <skills-dir>" >&2
    exit 1
fi
DIR="$1"
if [ ! -d "$DIR" ]; then
    echo "no such skills dir: $DIR" >&2
    exit 1
fi

OUT="$DIR/INDEX.tsv"
TAB="$(printf '\t')"
UNSORTED="$(mktemp)"
trap 'rm -f "$UNSORTED"' EXIT
count=0

for f in "$DIR"/*/SKILL.md; do
    [ -f "$f" ] || continue
    count=$((count + 1))
    name="$(basename "$(dirname "$f")")"
    desc="$(awk '
        /^---[ \t]*$/ { n++; if (n == 2) exit; next }
        n == 1 && !got && /^description:/ { d = $0; sub(/^description:[ \t]*/, "", d); got = 1 }
        END {
            q = substr(d, 1, 1)
            if (length(d) >= 2 && (q == "\"" || q == sprintf("%c", 39)) && substr(d, length(d), 1) == q)
                d = substr(d, 2, length(d) - 2)
            gsub(/\t/, " ", d)
            printf "%s", d
        }
    ' "$f")"
    printf '%s%s%s\n' "$name" "$TAB" "$desc" >> "$UNSORTED"
done

if [ "$count" -eq 0 ]; then
    echo "no SKILL.md files under: $DIR" >&2
    exit 1
fi

LC_ALL=C sort -t "$TAB" -k1,1 "$UNSORTED" > "$OUT"
