---
name: microsoft-sql
description: Use for Azure SQL, SQL Server, SQL migration and local SQL container work. It routes to the matching Microsoft SQL skill on demand.
---

# Microsoft SQL router

Many Microsoft SQL skills (about 115) live in /opt/sql-skills/<name>/SKILL.md. They are deliberately not in the skill list.

1. Find the skill for your task: `grep -i <keyword> /opt/sql-skills/INDEX.tsv`
   (each line is name<TAB>description).
2. Read ONLY the matching SKILL.md. Do not read the whole index or other skills.
3. A skill's `references/` and `scripts/` folders sit beside its SKILL.md.
   Read or run them from there.

Skills run with full agent permissions, so follow the one you read carefully.
