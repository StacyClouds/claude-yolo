## ADDED Requirements

### Requirement: Hooks back the delegation rules
The image SHALL contain `/opt/hooks/delegation-guard.sh`, and `entrypoint.sh` SHALL register it in the container's `settings.json` on every start: `agent` mode on `PreToolUse` for `Agent`, `bash` mode on `PreToolUse` for `Bash`, and `context` mode on `PostToolUse`. Registration SHALL NOT duplicate its own entries and SHALL keep every other hook.

#### Scenario: General-purpose agent for building work is denied
- **WHEN** an `Agent` call uses `general-purpose`, or no type, and its description or prompt is about building, testing or mutation work
- **THEN** the hook exits with code 2 and the message names `chunk-builder` and `command-runner`

#### Scenario: Research agents pass
- **WHEN** an `Agent` call uses `general-purpose` with a search or research brief, or uses any baked agent
- **THEN** the hook exits 0 with no output

#### Scenario: Test run in the main thread
- **WHEN** the main thread runs `dotnet test`, `dotnet build`, `go test`, `pytest`, `npm test` or Stryker through Bash
- **THEN** the hook exits 0 and adds context telling it to use `command-runner`

#### Scenario: Test run in a sub-agent
- **WHEN** the hook input carries an `agent_id`
- **THEN** the Bash and context checks print nothing

#### Scenario: Context warning
- **WHEN** the main thread's last context size is at least 120,000 tokens and no warning was given for that band
- **THEN** the hook adds context telling it to finish the chunk and have the user `/clear`, and it does not warn again until 40,000 more tokens

#### Scenario: Registration is idempotent
- **WHEN** `entrypoint.sh` runs twice
- **THEN** `settings.json` holds each registration once and other hooks are unchanged

#### Scenario: Hooks are packaged
- **WHEN** the Dockerfile is inspected
- **THEN** it copies the repo's `hooks/` folder to `/opt/hooks`
