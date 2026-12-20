## ADDED Requirements

### Requirement: Host hooks work in the container
The sandbox SHALL sync the host's `~/.claude/hooks` folder and SHALL rewrite hook commands in `settings.json` and `settings.local.json` that point into a host `~/.claude` folder (`/Users/<name>/.claude/` or `/home/<name>/.claude/`) to the container's `~/.claude`.

#### Scenario: Hook with a host path
- **WHEN** the host's settings run a hook from `/Users/someone/.claude/hooks/x.mjs`
- **THEN** the container's settings run it from its own `~/.claude/hooks/x.mjs`, and that file exists

#### Scenario: Other paths
- **WHEN** a hook command does not point into a host `~/.claude` folder
- **THEN** it is left unchanged
