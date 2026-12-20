## MODIFIED Requirements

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

## ADDED Requirements

### Requirement: The command runner replies after its commands finish
`command-runner` SHALL reply only after every command in its brief has finished, including one run in the background. It SHALL report `failed` when an output file the brief expects is missing.

#### Scenario: Runner waits
- **WHEN** `agents/command-runner.md` is read
- **THEN** it says not to reply until every command has finished, and to report `failed` when an expected output file is missing
