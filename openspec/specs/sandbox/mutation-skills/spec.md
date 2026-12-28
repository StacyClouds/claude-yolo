# sandbox/mutation-skills Specification

## Purpose
Gives every build of the sandbox the same mutation testing and test integrity skills, without depending on what an earlier machine installed.

## Requirements

### Requirement: Mutation and test integrity skills are baked into the image
The image SHALL contain the skills `stryker-mutation-test` and `test-integrity-sweep` under `/opt/skills`, from the repo's `skills/` folder.

#### Scenario: Skills are packaged
- **WHEN** the repo and Dockerfile are inspected
- **THEN** both `SKILL.md` files exist with `name` and `description` front matter, and the Dockerfile copies each to `/opt/skills`

### Requirement: Stryker.NET results come from the JSON report
The `stryker-mutation-test` skill SHALL run Stryker.NET with the JSON reporter and SHALL say not to rely on a text report.

#### Scenario: Reporter is named
- **WHEN** the skill is read
- **THEN** it gives `dotnet stryker --reporter json` and reads the report with `jq`

### Requirement: Baked skills stay current
On every start, the entrypoint SHALL replace each skill in `~/.claude/skills` that the image bakes under `/opt/skills`, unless the host provides a skill of the same name. Other skills SHALL be left alone.

#### Scenario: Older copy replaced
- **WHEN** the volume holds an older copy of a baked skill and the host has none
- **THEN** after start-up it has the baked content

#### Scenario: Host copy and unrelated skills kept
- **WHEN** the host provides a skill of a baked name, and the volume holds a skill the image does not bake
- **THEN** the host's content is used and the other skill is unchanged
