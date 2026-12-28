# sandbox/microsoft-sql-skills Specification

## Purpose
Gives every build of the sandbox the Microsoft SQL skills for Azure SQL development, operations, migration and local containers, loaded only when a task needs them, without depending on what an earlier machine installed.

## Requirements

### Requirement: Microsoft SQL skills are baked outside the skill list
The image SHALL install every skill from the `microsoft/microsoft-sql` repository with the `skills` command into `/opt/sql-skills`, one folder per skill, and SHALL NOT place them under `/opt/skills` or `~/.claude/skills`. A build SHALL install them again when the repository has a new commit.

#### Scenario: Skills are packaged
- **WHEN** the Dockerfile is inspected
- **THEN** it runs `skills add microsoft/microsoft-sql` for Claude Code in a scratch home and copies the installed skills to `/opt/sql-skills`

#### Scenario: Not in the session skill list
- **WHEN** a container starts and `~/.claude/skills` is listed
- **THEN** no Microsoft SQL skill other than `microsoft-sql` is in it

#### Scenario: New commit is picked up
- **WHEN** the repository has a new commit since the last build
- **THEN** the install step runs again instead of using a cached layer

### Requirement: An index lists the skills
The build SHALL write `/opt/sql-skills/INDEX.tsv` with one line per installed skill, holding its folder name and its description, so it can be searched with `grep`.

#### Scenario: Index matches the skills
- **WHEN** the index is generated from a folder of skills
- **THEN** it has one tab-separated line per `SKILL.md`, with the name and the description from its front matter

### Requirement: A router skill loads them on demand
The image SHALL bake a skill named `microsoft-sql` under `/opt/skills`. Its description SHALL name Azure SQL, SQL Server, migration and local SQL containers as the triggers. Its body SHALL give the path `/opt/sql-skills`, tell Claude to search `INDEX.tsv` with `grep` and to read only the matching `SKILL.md`, and say that a skill's `references/` and `scripts/` sit beside it.

#### Scenario: Router is packaged
- **WHEN** the repo and Dockerfile are inspected
- **THEN** `skills/microsoft-sql/SKILL.md` exists with `name` and `description` front matter, and the Dockerfile copies it to `/opt/skills/microsoft-sql`

#### Scenario: Router points at the folder
- **WHEN** the router skill is read
- **THEN** it names `/opt/sql-skills` and `INDEX.tsv`

### Requirement: The skills command sends no usage data
The install SHALL run with the `skills` command's telemetry off, without setting `DISABLE_TELEMETRY` in the image environment, which Claude Code also reads.

#### Scenario: Install opts out
- **WHEN** the Dockerfile is inspected
- **THEN** the install step sets `DO_NOT_TRACK=1` for that step only, and no `ENV DISABLE_TELEMETRY` exists
