## Context

context-mode 1.0.169 registers a `PreToolUse` hook with the matcher `Agent` in `hooks/hooks.json`. Its only action is to append its instruction block to the agent's prompt. It offers no environment variable or setting to turn this off. The entrypoint already copies the host's plugins into `~/.claude` on each start and rewrites serena's `.mcp.json` there.

## Goals / Non-Goals

**Goals:** see proposal.md.

**Non-Goals:**
- Changing context-mode's other hooks, or its MCP server.
- Changing the 15-turn limit.
- Limiting how much a single front-end or documentation agent is given, beyond the one-behaviour rule.

## Decisions

1. **Remove the `Agent` entry from context-mode's `hooks.json` with `jq` at start-up.** The files are found by path (`*context-mode*/hooks/hooks.json` under `~/.claude/plugins`), which covers both the cache and marketplace copies. Alternatives: a second hook that strips the block (hooks that rewrite the same input have no guaranteed order); disabling the plugin (loses its value in the main thread); asking the main thread to counteract it (the block is added after the brief is written).
2. **No opt-out variable.** Nothing needs it yet.
3. **The `too big` rules live in the rule file, not in a hook that blocks `general-purpose`.** `general-purpose` is still right for research, and a hook cannot tell building from research.

## Risks / Trade-offs

- [A plugin update during a session installs an unpatched copy] → It is patched at the next start.
- [context-mode's own repair or upgrade steps put the entry back] → Same; task 4.2 checks a real session after its MCP server has started.
- [A new release injects the block another way] → Task 4.2 repeats after a plugin update; the test only covers the current file shape.
- [The rules are instructions and may still be ignored] → Task 4.2 checks a real session.
