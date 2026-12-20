# sandbox/agent-delegation Specification

## Purpose
Keeps sub-agent use in the sandbox cheaper than doing the same work in the main thread: small chunks, the smallest model that can do the chunk, short briefs in, short replies out, and a bounded main-thread context.

## Requirements

### Requirement: Baked agent definitions for small chunks
The image SHALL contain three agent definitions under `/opt/agents`: `chunk-builder.md`, `chunk-reviewer.md` and `command-runner.md`. Each SHALL have front matter with `name`, a `description` that states the size of work it takes (one behaviour, one file or diff, or one command), and `model: haiku`. None SHALL list the `Agent` tool. `chunk-reviewer` and `command-runner` SHALL NOT list `Edit` or `Write`.

#### Scenario: Agent files are present and shaped correctly
- **WHEN** the repo's `agents/` folder and the Dockerfile are inspected
- **THEN** all three files exist with `name`, `description` and `model: haiku` in their front matter, no `tools` line contains `Agent`, the reviewer and runner `tools` lines contain neither `Edit` nor `Write`, and the Dockerfile copies the folder to `/opt/agents`

### Requirement: Agents reply in a fixed short format
Each baked agent definition SHALL state a reply limit and format. `chunk-builder` and `command-runner` SHALL reply in at most 5 lines: status, files changed (if any), test counts, and the first blocker or failure. `chunk-reviewer` SHALL reply with at most 10 findings, one line each, as `file:line - problem`, or `no findings`. All three SHALL be told not to include code, diffs or raw command output in the reply.

#### Scenario: Reply limits are stated
- **WHEN** each agent file is read
- **THEN** it states its line or finding limit and says not to return code, diffs or raw output

### Requirement: Builder takes one behaviour per call
`chunk-builder` SHALL be told to do one behaviour per call, including whatever files that behaviour needs, following Red-Green-Green (failing test first). If the brief holds more than one behaviour, or will take more than about 15 turns, it SHALL stop and report `too big` with a suggested split instead of carrying on. Needing several files SHALL NOT by itself make a chunk too big.

#### Scenario: Oversized work is handed back
- **WHEN** the builder definition is read
- **THEN** it limits work to one behaviour, requires the failing test first, and says to stop and report `too big` with a suggested split

#### Scenario: One behaviour across several files is accepted
- **WHEN** the builder definition is read
- **THEN** it says one behaviour may touch the files it needs, and does not limit a chunk to one file and its test

### Requirement: Agents work from the brief, not from documentation
Each baked agent definition SHALL tell the agent to rely on the facts in its brief, read only files it must edit or check, and never read whole documentation, spec or design files unless the brief names a section to read.

#### Scenario: Doc reading is limited
- **WHEN** each agent file is read
- **THEN** it says to work from the brief's facts and not to read whole docs, specs or design files

### Requirement: Always-loaded delegation rules for the main thread
The image SHALL contain `/opt/rules/agent-delegation.md`, and that file SHALL stay under 4,000 bytes because it is loaded into every session. It SHALL tell the main thread:
- **Cost:** each agent turn re-reads the agent's whole context. A baked agent starts at about 14k tokens and a `general-purpose` agent at about 36k.
- **When to delegate:** do the work inline when it needs only a few tool calls and the main context is small. Delegate when it needs many turns or produces large output, such as builds, test runs and mutation runs.
- **Chunk size:** one behaviour per builder brief, with the files it needs. Split the work by what each piece needs to know.
- **Too big:** after a `too big` reply, split a brief that holds more than one behaviour. Only a single behaviour may go to `chunk-builder` with `model: sonnet`. Never send building work to `general-purpose`, and never tell an agent not to split.
- **Briefs:** the main thread extracts the facts (names, paths, signatures, commands, the exact rules) into a brief of about 1,500 characters or less. It never tells an agent to read the docs.
- **Models:** do not pass `model` by default. Step up to Sonnet only for one behaviour that Haiku failed or replied `too big` on, or that needs design judgement. Writing code or tests from a brief is not design judgement. Never use Opus for a sub-agent.
- **Reviews:** a small scoped review goes to `chunk-reviewer` with the diff and the few rules it must check. In-depth or cross-cutting reviews stay in the main thread.
- **Follow-ups:** a small fix goes back to the same agent through `SendMessage`. Start a fresh agent once the old one has run a long time.
- **Agent output:** never read an agent's output file or transcript. Ask the agent with `SendMessage`.
- **Parallel work:** run agents in parallel only for file-disjoint work.
- **Clearing:** at a phase or stage boundary, once the state is on disk, tell the user that `/clear` is safe.

#### Scenario: Rule file content and size
- **WHEN** `rules/agent-delegation.md` is inspected
- **THEN** it is under 4,000 bytes, names all three baked agents, says never to tell an agent to read the docs, says not to pass `model` by default and never to use Opus for sub-agents, and mentions `/clear`

#### Scenario: Handling a too big reply
- **WHEN** `rules/agent-delegation.md` is inspected
- **THEN** it says to split a brief with more than one behaviour, allows `model: sonnet` only for a single behaviour, says never to build with `general-purpose`, and says never to tell an agent not to split

#### Scenario: Rule file is packaged
- **WHEN** the Dockerfile is inspected
- **THEN** it copies the repo's `rules/` folder to `/opt/rules`

### Requirement: Default sub-agent model is Haiku
The image SHALL set the environment variable Claude Code reads for the default sub-agent model to `haiku`. A sub-agent spawned with no `model` and no `model` in its definition then runs on Haiku. An explicit per-call `model` still overrides it.

#### Scenario: Default model set in the image
- **WHEN** the Dockerfile is inspected
- **THEN** it sets the default sub-agent model variable to `haiku` with an `ENV` line

### Requirement: Main-thread context is bounded
The image SHALL set Claude Code's auto-compact threshold so the main thread compacts at about 25% of the context window, not near the end of it. A `docker run -e` value SHALL override it.

#### Scenario: Threshold set in the image
- **WHEN** the Dockerfile is inspected
- **THEN** it sets the auto-compact threshold variable to `25` with an `ENV` line

### Requirement: Baked agents and rules are available at start-up without overriding the host
On every start, the entrypoint SHALL copy each file in `/opt/agents` into `~/.claude/agents` and each file in `/opt/rules` into `~/.claude/rules`. It SHALL replace any copy an earlier start left on the persistent volume, so a rebuilt image's files take effect. It SHALL NOT replace a file of the same name that the host provides.

#### Scenario: Backfilled when the host has none
- **WHEN** the entrypoint runs with the baked folders populated and no matching files from the host
- **THEN** `~/.claude/agents/chunk-builder.md`, `~/.claude/agents/chunk-reviewer.md`, `~/.claude/agents/command-runner.md` and `~/.claude/rules/agent-delegation.md` exist

#### Scenario: Host copy wins
- **WHEN** the host provides its own `agents/chunk-builder.md` or `rules/agent-delegation.md`
- **THEN** after start-up the file in `~/.claude` has the host's content, not the baked content

#### Scenario: A rebuilt image's files replace older copies
- **WHEN** `~/.claude/agents/chunk-builder.md` holds content from an earlier image, the host has no file of that name, and the entrypoint runs with a newer baked file
- **THEN** after start-up `~/.claude/agents/chunk-builder.md` has the newer baked content

### Requirement: Agent briefs reach the agent unchanged
On every start, the entrypoint SHALL remove context-mode's pre-tool-use hook for the `Agent` tool from every copy of the plugin under `~/.claude/plugins`. It SHALL leave the plugin's other hooks in place, SHALL NOT change the host's files, and SHALL start normally when the plugin is not installed or its hook file cannot be parsed.

#### Scenario: Agent hook removed, others kept
- **WHEN** the entrypoint runs with a context-mode hook file that has `Agent`, `Bash` and `Read` entries
- **THEN** the copy in `~/.claude` has the `Bash` and `Read` entries and no `Agent` entry, and the host's file is unchanged

#### Scenario: Other plugins untouched
- **WHEN** another plugin's hook file has an `Agent` entry
- **THEN** that entry is still there after start-up

#### Scenario: No plugin or unreadable file
- **WHEN** context-mode is not installed, or its hook file is not valid JSON
- **THEN** start-up succeeds and an unreadable file is left as it was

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

### Requirement: The command runner replies after its commands finish
`command-runner` SHALL reply only after every command in its brief has finished, including one run in the background. It SHALL report `failed` when an output file the brief expects is missing.

#### Scenario: Runner waits
- **WHEN** `agents/command-runner.md` is read
- **THEN** it says not to reply until every command has finished, and to report `failed` when an expected output file is missing
