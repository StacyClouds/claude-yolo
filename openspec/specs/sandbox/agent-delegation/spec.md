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
`chunk-builder` SHALL be told to do one behaviour or one file and its test per call, following Red-Green-Green (failing test first). If the brief needs more than that, or more than about 15 turns, it SHALL stop and report `too big` with a suggested split instead of carrying on.

#### Scenario: Oversized work is handed back
- **WHEN** the builder definition is read
- **THEN** it limits work to one behaviour or file, requires the failing test first, and says to stop and report `too big` with a suggested split

### Requirement: Agents work from the brief, not from documentation
Each baked agent definition SHALL tell the agent to rely on the facts in its brief, read only files it must edit or check, and never read whole documentation, spec or design files unless the brief names a section to read.

#### Scenario: Doc reading is limited
- **WHEN** each agent file is read
- **THEN** it says to work from the brief's facts and not to read whole docs, specs or design files

### Requirement: Always-loaded delegation rules for the main thread
The image SHALL contain `/opt/rules/agent-delegation.md`, and that file SHALL stay under 4,000 bytes because it is loaded into every session. It SHALL tell the main thread:
- **Cost:** each agent turn re-reads the agent's whole context, and each spawn starts at about 23k tokens.
- **When to delegate:** do the work inline when it needs only a few tool calls and the main context is small. Delegate when it needs many turns or produces large output, such as builds, test runs and mutation runs.
- **Chunk size:** one behaviour or one file per builder call. Split the work by what each piece needs to know.
- **Briefs:** the main thread extracts the facts (names, paths, signatures, commands, the exact rules) into a brief of about 1,500 characters or less. It never tells an agent to read the docs.
- **Models:** do not pass `model` by default. Step up to Sonnet only after a Haiku attempt failed, or when the chunk needs design judgement. Never use Opus for a sub-agent.
- **Reviews:** a small scoped review goes to `chunk-reviewer` with the diff and the few rules it must check. In-depth or cross-cutting reviews stay in the main thread.
- **Follow-ups:** a small fix goes back to the same agent through `SendMessage`. Start a fresh agent once the old one has run a long time.
- **Parallel work:** run agents in parallel only for file-disjoint work.
- **Clearing:** at a phase or stage boundary, once the state is on disk, tell the user that `/clear` is safe.

#### Scenario: Rule file content and size
- **WHEN** `rules/agent-delegation.md` is inspected
- **THEN** it is under 4,000 bytes, names all three baked agents, says never to tell an agent to read the docs, says not to pass `model` by default and never to use Opus for sub-agents, and mentions `/clear`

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
