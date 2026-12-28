## 1. Index script (Red-Green-Green)

- [x] 1.1 Red: add `test/microsoft-sql-skills.test.sh` with a check that `scripts/build-sql-skills-index.sh` run on a temporary folder of two skills writes `INDEX.tsv` with one `name<TAB>description` line per skill. Run it and see it fail.
- [x] 1.2 Green: add `scripts/build-sql-skills-index.sh`. Run it and see it pass.

## 2. Router skill (Red-Green-Green)

- [x] 2.1 Red: add checks that `skills/microsoft-sql/SKILL.md` has `name` and `description` front matter, names the four triggers, and names `/opt/sql-skills` and `INDEX.tsv`. See them fail.
- [x] 2.2 Green: write the skill. See the checks pass.

## 3. Dockerfile (Red-Green-Green)

- [x] 3.1 Red: add checks that the Dockerfile runs `skills add microsoft/microsoft-sql -g -a claude-code -y` with `DO_NOT_TRACK=1` on that step, has no `ENV DISABLE_TELEMETRY`, has the commit `ADD` before the install, moves the skills to `/opt/sql-skills`, runs the index script, and copies the router skill to `/opt/skills/microsoft-sql`. See them fail.
- [x] 3.2 Green: update the `Dockerfile`. Run every `test/*.test.sh` and see them pass.

## 4. Docs

- [x] 4.1 Describe the layout in `README.md`: the router skill, `/opt/sql-skills`, the index, and the telemetry choice.

## 5. Real image

- [x] 5.1 After a rebuild, check that `~/.claude/skills` holds `microsoft-sql` but not `azuresql-db-container`, that `/opt/sql-skills/azuresql-db-container/SKILL.md` exists, that `INDEX.tsv` has about 115 lines, and that `grep -i container /opt/sql-skills/INDEX.tsv` finds it.
