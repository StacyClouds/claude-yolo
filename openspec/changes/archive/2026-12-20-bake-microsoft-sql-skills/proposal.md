## Why

The Microsoft SQL skills (`npx skills add microsoft/microsoft-sql`) are not in the image, so a fresh build cannot help with Azure SQL work until someone installs them by hand. Installing all 115 into `~/.claude/skills` would add about 7,000 tokens of descriptions to every session, including sessions with no SQL work.

## What Changes

- The image installs every skill from `microsoft/microsoft-sql` into `/opt/sql-skills`, a folder Claude Code does not scan, and writes a searchable index of their names and descriptions beside them.
- One small router skill, `microsoft-sql`, is baked like the other skills. It tells Claude where the SQL skills live, to search the index, and to read only the matching `SKILL.md`.
- The install runs with the skills CLI's usage telemetry off.
- A build installs them again when the repository has a new commit.
- The README describes the layout.

## Capabilities

### New Capabilities

- `sandbox/microsoft-sql-skills`: the Microsoft SQL skills in the image, loaded on demand.

### Modified Capabilities

None.

## Impact

`Dockerfile`, `skills/microsoft-sql/SKILL.md`, a build script for the index, `test/microsoft-sql-skills.test.sh`, `README.md`. Needs network access to the npm registry and GitHub at build time. Each session pays for one skill description instead of 115.
