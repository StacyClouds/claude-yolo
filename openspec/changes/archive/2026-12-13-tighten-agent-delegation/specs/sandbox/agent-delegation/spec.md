## MODIFIED Requirements

### Requirement: Builder takes one behaviour per call
`chunk-builder` SHALL be told to do one behaviour per call, including whatever files that behaviour needs, following Red-Green-Green (failing test first). If the brief holds more than one behaviour, or will take more than about 15 turns, it SHALL stop and report `too big` with a suggested split instead of carrying on. Needing several files SHALL NOT by itself make a chunk too big.

#### Scenario: Oversized work is handed back
- **WHEN** the builder definition is read
- **THEN** it limits work to one behaviour, requires the failing test first, and says to stop and report `too big` with a suggested split

#### Scenario: One behaviour across several files is accepted
- **WHEN** the builder definition is read
- **THEN** it says one behaviour may touch the files it needs, and does not limit a chunk to one file and its test

### Requirement: Always-loaded delegation rules for the main thread
The image SHALL contain `/opt/rules/agent-delegation.md`, and that file SHALL stay under 4,000 bytes because it is loaded into every session. It SHALL tell the main thread:
- **Cost:** each agent turn re-reads the agent's whole context. A baked agent starts at about 14k tokens and a `general-purpose` agent at about 36k.
- **When to delegate:** do the work inline when it needs only a few tool calls and the main context is small. Delegate when it needs many turns or produces large output, such as builds, test runs and mutation runs.
- **Chunk size:** one behaviour per builder brief, with the files it needs. Split the work by what each piece needs to know.
- **Too big:** after a `too big` reply, either split the chunk, or send it to `chunk-builder` with `model: sonnet`. Never send building work to `general-purpose`, and never tell an agent not to split.
- **Briefs:** the main thread extracts the facts (names, paths, signatures, commands, the exact rules) into a brief of about 1,500 characters or less. It never tells an agent to read the docs.
- **Models:** do not pass `model` by default. Step up to Sonnet only after a Haiku attempt failed or replied `too big`, or when the chunk needs design judgement. Never use Opus for a sub-agent.
- **Reviews:** a small scoped review goes to `chunk-reviewer` with the diff and the few rules it must check. In-depth or cross-cutting reviews stay in the main thread.
- **Follow-ups:** a small fix goes back to the same agent through `SendMessage`. Start a fresh agent once the old one has run a long time.
- **Parallel work:** run agents in parallel only for file-disjoint work.
- **Clearing:** at a phase or stage boundary, once the state is on disk, tell the user that `/clear` is safe.

#### Scenario: Rule file content and size
- **WHEN** `rules/agent-delegation.md` is inspected
- **THEN** it is under 4,000 bytes, names all three baked agents, says never to tell an agent to read the docs, says not to pass `model` by default and never to use Opus for sub-agents, and mentions `/clear`

#### Scenario: Handling a too big reply
- **WHEN** `rules/agent-delegation.md` is inspected
- **THEN** it offers only splitting or `chunk-builder` with `model: sonnet`, says never to build with `general-purpose`, and says never to tell an agent not to split

#### Scenario: Rule file is packaged
- **WHEN** the Dockerfile is inspected
- **THEN** it copies the repo's `rules/` folder to `/opt/rules`

## ADDED Requirements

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
