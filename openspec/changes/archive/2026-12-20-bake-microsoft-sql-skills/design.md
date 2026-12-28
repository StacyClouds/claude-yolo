## Context

`npx skills add` (the `skills` npm package, version 1.11.0) copies skills from a GitHub repository into an agent's skills folder. With `-g -a claude-code -y` it writes each skill to `~/.claude/skills/<name>` and a lock file to `~/.agents/.skill-lock.json`, with no prompts. The `microsoft/microsoft-sql` repository holds 115 skills across several plugins.

Claude Code puts the description of every skill in `~/.claude/skills` into every session. The 115 descriptions total about 27,500 characters, roughly 7,000 tokens. A skill outside that folder costs nothing until something reads it.

The image already bakes skills under `/opt/skills`, and `entrypoint.sh` backfills them into `~/.claude/skills` on every start, with a same-named host skill winning. Only the router skill goes through that path, so the entrypoint does not change.

## Decisions

- **Keep the skills out of the skill list.** The Dockerfile installs them with `HOME=/tmp/mssql-skills DO_NOT_TRACK=1 npx -y skills add microsoft/microsoft-sql -g -a claude-code -y`, moves `$HOME/.claude/skills/*` to `/opt/sql-skills/`, removes the scratch home (and with it the lock file) and chowns the folder to `node`. The CLI never touches the real `~/.claude`.
- **A grep-able index.** `scripts/build-sql-skills-index.sh <skills-dir>` writes `INDEX.tsv` with `name<TAB>description` per skill, read from each `SKILL.md` front matter with `awk`. A search such as `grep -i migration /opt/sql-skills/INDEX.tsv` returns a few lines instead of the whole file. The script is separate from the Dockerfile so a test can run it on a small fixture.
- **One router skill.** `skills/microsoft-sql/SKILL.md` is written for this sandbox and baked like `host-services`. Its description holds the triggers (Azure SQL, SQL Server, migration, local SQL containers). Its body is short: the path, how to search the index, read only the matching `SKILL.md`, and that `references/` and `scripts/` sit next to it.
- **Telemetry off with `DO_NOT_TRACK=1` on that one step.** The `skills` package also reads `DISABLE_TELEMETRY`, but Claude Code reads that name too, so it stays out of the image environment. This follows the choice made for `modern-web-guidance`.
- **Cache break on a new commit.** An `ADD https://api.github.com/repos/microsoft/microsoft-sql/commits/HEAD /tmp/mssql-skills-head.json` line sits before the install, so a new commit invalidates the layer, the same way the web skills use an `ADD` of the registry document.
- **Floating, not pinned.** The install takes the repository's default branch, like the other baked skills.
- **All skills.** The request is for the exact `npx skills add microsoft/microsoft-sql` result. Because they sit outside the skill list, there is no per-session cost for keeping them all.
- **No collision check.** The skills live in their own folder, so a name shared with another baked skill cannot overwrite it.

## Risks / Trade-offs

- **Search instead of slash list:** Claude picks a skill by searching the index, so a poor match on the description can miss one. The router description and the index lines keep the Microsoft descriptions as written.
- **Build depends on GitHub and npm** being reachable, as the other baked skills already do.
- **Skills run with full agent permissions**, as the CLI itself warns. They come from a Microsoft-owned repository, and the image takes updates without reviewing each one.
