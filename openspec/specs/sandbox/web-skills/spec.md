# sandbox/web-skills Specification

## Purpose
Gives every build of the sandbox the current web design and web platform guidance skills, without depending on what an earlier machine installed.

## Requirements

### Requirement: Modern web guidance is in the image
The image SHALL install the latest `modern-web-guidance` package, put its command on the `PATH`, and place the skill that ships in that package under `/opt/skills/modern-web-guidance`. A build SHALL pick up a newly published release.

#### Scenario: Skill and command available
- **WHEN** a container starts from a freshly built image
- **THEN** the skill is in `~/.claude/skills` and `modern-web-guidance search "dialog"` returns guides

### Requirement: Usage telemetry is off
The `modern-web-guidance` command in the image SHALL run with telemetry disabled, without changing Claude Code's own settings or environment.

#### Scenario: Command opts out
- **WHEN** the command is run
- **THEN** the tool receives `--telemetry=false`

### Requirement: Frontend design skill is current
The image SHALL contain Anthropic's `frontend-design` skill under `/opt/skills/frontend-design`, and a build SHALL fetch it again when the published file has changed.

#### Scenario: Skill packaged and refreshed
- **WHEN** the Dockerfile is inspected
- **THEN** it fetches the skill into `/opt/skills/frontend-design` after an `ADD` of the same file that breaks the cache on change
