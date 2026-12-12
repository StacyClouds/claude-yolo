## Context

The sandbox copies the host's `~/.claude` (CLAUDE.md, settings, agents, skills, rules) into the container at start-up. The `backfill` function in `entrypoint.sh` already adds baked skills from `/opt/skills` without overriding host items, so baked agents and rules can use the same mechanism. The host defines no agents (`~/.claude/agents` is empty), so every delegation uses the built-in `general-purpose` agent. That agent has every tool, has no reply limit, and runs on whatever model the main thread passes.

These are measured costs from transcripts in `~/.claude/projects/-workspace/`:

- A sub-agent's first turn costs about 23k context tokens.
- A 61-turn build agent ended at about 200k context and used 8.8M cache-read tokens.
- Review agents returned up to 12,600 characters.
- The `context-mode` plugin adds about 4,000 characters to every agent prompt. That plugin is host-configured and is left alone here.

## Goals / Non-Goals

**Goals:**
- Agent spawns default to small chunks, Haiku, short briefs and short replies, through mechanisms the model cannot simply ignore: model defaults, tool lists and reply formats. Memory notes alone are not enough.
- Main-thread context stays bounded.
- Everything can be overridden from the host by placing a file of the same name.

**Non-Goals:**
- Changing the host's CLAUDE.md, memory files or plugins.
- Limiting or blocking the `Agent` tool through hooks.
- Per-project agent definitions. Those stay in each repo's `.claude/agents`.

## Decisions

1. **Three narrow agents, not one general one.**
   - `chunk-builder`: Read, Grep, Glob, Edit, Write, Bash.
   - `chunk-reviewer`: Read, Grep, Glob, plus Bash for `git diff` only.
   - `command-runner`: Bash and Read.

   A narrow tool list removes whole classes of work. The reviewer cannot fix code and the runner cannot edit. No agent can spawn agents. The alternative was one `worker` agent with a mode flag in the brief, but the model ignores a flag more easily than a tool list.

2. **`model: haiku` in each definition, plus `CLAUDE_CODE_SUBAGENT_MODEL=haiku` in the image.** The frontmatter covers the named agents. The environment variable covers `general-purpose` and any other agent spawned with no model. Stepping up is an explicit per-call `model: sonnet`, which the rule file limits to after a Haiku failure or for design judgement.

3. **A rule file, not a skill.** A skill loads only when its description triggers, and delegation happens in the middle of other work. `~/.claude/rules/*.md` loads in every session, which costs tokens every turn, so the file is capped at 4,000 bytes (about 1k tokens). The rules in the 2026-12-12 memory note are condensed into it, with numbers in place of adjectives: about 1,500-character briefs, about 15 turns, 5-line replies.

4. **The inline-or-delegate rule depends on cost, not habit.** Agent cost is roughly turns × context, starting from 23k. Main-thread inline cost is roughly tool calls × main context.
   - When the main context is small and the task needs a few calls, doing it inline is cheaper.
   - When the task needs many turns, or produces output that would sit in the main context for the rest of the session (build and test logs), an agent is cheaper.

   The rule states both cases so the model weighs them each time and does not default to always delegating or never delegating.

5. **`CLAUDE_AUTOCOMPACT_PCT_OVERRIDE=25`.** With a 1M window this compacts at about 250k, not about 950k. In session `d397c6f5` the main thread sat at 500k to 590k for its last 90 turns. Compacting earlier trades some recall for 2 to 3 times cheaper turns. The rule file pairs this with `/clear` at stage boundaries, with state kept on disk in OpenSpec tasks, so compaction is rarely the thing that loses work. The value is an image `ENV`, so `docker run -e` overrides it.

6. **Replace on every start, host wins.** `~/.claude` lives on the persistent `claude-yolo-home` volume. The existing `backfill` copies only missing names, so the first copy would stay there for good and a rebuilt image's files would never take effect. The new step checks the host folder, not the local one: if the host has no file of that name, the baked file is copied over whatever is there. A same-named host file still wins, so Stace can try a different agent without rebuilding.

7. **The Claude Code install layer depends on npm's latest record.** `ADD https://registry.npmjs.org/@anthropic-ai/claude-code/latest` comes before the `npm install -g` step. Docker fetches a remote `ADD` on every build and only reuses the cache when the content has not changed. The install therefore reruns exactly when a new release is out, for any kind of build. The existing `CLAUDE_CODE_CACHE_BUST` argument stays, so `claude-yolo rebuild` still forces a reinstall.

## Verified mechanisms (Claude Code 2.1.325)

- `CLAUDE_CODE_SUBAGENT_MODEL` is a known environment variable. The model order for a spawn is: per-call `model`, then the agent definition's `model`, then this variable. A separate `CLAUDE_CODE_SUBAGENT_MODEL_FORCE` also exists. It is not used, because it would block stepping up to Sonnet.
- `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE` is a known environment variable read by auto-compact.
- `~/.claude/rules/<file>` is a user memory location next to `~/.claude/CLAUDE.md`.

## Risks / Trade-offs
- **Haiku may fail on chunks that are too large.** The builder's `too big` stop and the step-up rule cover this. One failed Haiku attempt costs less than one oversized Sonnet run.
- **Compacting at 25% may drop detail Stace wanted kept.** The threshold can be overridden, and the rule pushes state to disk before stage boundaries.
- **The rule file is loaded every turn.** The 4,000-byte cap is enforced by a test.
