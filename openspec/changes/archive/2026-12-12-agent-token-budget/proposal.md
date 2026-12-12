## Why

Delegating work to sub-agents in the sandbox costs more tokens than doing it in the main thread. Sessions from 2026-12-11/12 show why:

- Session `d397c6f5` ran 32 general-purpose sub-agents, all on Sonnet. Together they used 86.8M cache-read tokens and 1.0M output tokens, more than the main thread's own work.
- Each build or polish agent was given a whole app or stage. Those agents ran 30 to 61 turns, and each turn re-read the full context, which grew to about 200k tokens. The worst single agent used 8.8M cache-read tokens.
- Briefs ran 6,000 to 9,000 characters. Many told the agent to read whole files: conventions docs, specs, a design reference HTML file and the OpenAPI contract. Single tool results reached 16,000 characters.
- Review agents sent back 5,000 to 12,600 characters each, and all of it landed in the main thread's context.
- Every spawn starts at about 23k tokens before it does any work (system prompt, CLAUDE.md, memory index, tool list).
- The main thread was never cleared. Its context grew to 590k tokens. In the 45 minutes before the "30% in 10 minutes" report, 90 main-thread Opus turns used 48M cache-read tokens. The sub-agents used 45M in the same window.
- A memory note already holds the right rules. Agents spawned after it was written still got 8,000+ character briefs and Sonnet. Advice kept only in a memory file is not applied reliably.

## What Changes

- Bake three agent definitions into the image and backfill them into `~/.claude/agents` at start-up: a builder, a reviewer and a command runner. Each one defaults to Haiku, has no `Agent` tool, and has a fixed short reply format.
- Bake an always-loaded rule file, `~/.claude/rules/agent-delegation.md`, also backfilled at start-up. It tells the main thread:
  - when to delegate and when to do the work inline
  - how small one chunk should be
  - how to write a brief: extracted facts, never "read the docs"
  - which model to use and when to step up
  - how much an agent may send back
  - when to clear the main thread's context
- Set the image's default sub-agent model to Haiku. A sub-agent spawned without a model then runs on Haiku, not on the main thread's model.
- Make the main thread's context compact itself at a set size, so the context cannot grow to hundreds of thousands of tokens unnoticed.
- On every start, the image's agent and rule files replace older copies left on the persistent volume, so a rebuilt image takes effect. A host file with the same name is never overwritten.
- Make every image build install the latest Claude Code release. Today only `claude-yolo rebuild` forces this, so a plain or first build can reuse a cached install. The sandbox was found on 2.1.325 while npm had 2.1.346.

## Capabilities

### New Capabilities
- `sandbox/agent-delegation`: the baked agent definitions, the delegation rule file, the default sub-agent model and the main-thread context limit, and how they are made available at start-up.

### Modified Capabilities
- `sandbox/claude-code-updates`: every image build installs the latest Claude Code release, not only `claude-yolo rebuild`.

## Impact

- `Dockerfile`: copy `agents/` to `/opt/agents` and `rules/` to `/opt/rules`, and add two `ENV` lines (default sub-agent model, auto-compact threshold).
- `entrypoint.sh`: a start-up step that copies the baked agents and rules over any older copy, skipping names the host provides.
- `Dockerfile`: a remote `ADD` of npm's latest Claude Code record before the `npm install -g` step.
- New files in the repo: `agents/chunk-builder.md`, `agents/chunk-reviewer.md`, `agents/command-runner.md`, `rules/agent-delegation.md`.
- New test: `test/agent-delegation.test.sh`. `test/entrypoint.test.sh` gets backfill cases.
- `README.md`: a short section on the agents, the rule file and how to override them from the host.
- Affects every project opened in the sandbox, not only one repo.
