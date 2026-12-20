# Sub-agent delegation

Agents must save tokens, not cost them.

## Cost
- Each agent turn re-reads the agent's whole context. A baked agent starts at about 14k tokens and a `general-purpose` agent at about 36k, before doing anything.
- Agent cost is roughly turns × context. Inline cost is roughly tool calls × main context.

## Inline or delegate
- **Inline:** the work needs only a few tool calls and the main context is small.
- **Delegate:** the work needs many turns, or produces large output (builds, test runs, mutation runs) that would otherwise stay in the main context.

## Chunk size
- One behaviour per `chunk-builder` brief, with the files it needs. The target is about 15 turns.
- Split the work by what each piece needs to know, not by app or stage. Several tiny calls beat one huge one.
- After `too big`, a brief with more than one behaviour is split. Only a single behaviour goes to `chunk-builder` with `model: sonnet`.
- Never send building work to `general-purpose`, and never tell an agent not to split.

## Briefs
- The main thread is the facilitator. It reads the docs and extracts the facts into the brief: names, paths, signatures, ports, commands, and the exact rules this chunk must meet.
- Keep a brief to about 1,500 characters or less.
- Never tell an agent to read the docs, the spec, the design or the conventions. If a section is essential, quote it or name it.

## Models
- Do not pass `model` by default. The baked agents and the image default run on Haiku.
- Pass `model: sonnet` only for one behaviour that Haiku failed or replied `too big` on, or that needs design judgement. Writing code or tests from a brief is not design judgement.
- Never use Opus for a sub-agent.

## Replies
- Agents reply in 5 lines, or with up to 10 one-line findings. Ask for nothing longer.
- Never ask for code, diffs or full output back. Read the changed file yourself if you need to see it.

## Reviews
- A small scoped review (one file, diff or block) goes to `chunk-reviewer`, with the diff and the few rules to check.
- In-depth or cross-cutting reviews stay in the main thread, which already holds the knowledge.

## Commands
- A long build, test or mutation run goes to `command-runner`, so the log never enters the main context.

## Follow-ups
- Bundle the fixes for one chunk into one message, and send it to the same agent with `SendMessage`. Its context is still cached and already briefed.
- Start a fresh agent once the old one has run more than about 15 turns.
- Never read an agent's output file or transcript. Ask the agent with `SendMessage`.

## Parallel work
- Run agents in parallel only for file-disjoint work, each in its own worktree.
- Keep edits to a shared file sequential.

## Main thread
- Keep big output out of the main context. Pipe it through `tail`, `grep` or `jq`, or send it to `command-runner`.
- Keep the state on disk (OpenSpec tasks and notes), not only in the conversation.
- At a phase or stage boundary, once the state is on disk, tell the user that `/clear` is safe.
