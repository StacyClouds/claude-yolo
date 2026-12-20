## Why

A session on the `agent-token-budget` image showed the builders being bypassed. Briefs held three or four behaviours, `chunk-builder` replied `too big`, and the main thread moved to `general-purpose` Sonnet agents, some told "do not split it". Those start at about 36k tokens against 13.6k for a builder. The context-mode plugin also appended about 4,600 characters to every brief, telling agents to use tools they did not use.

## What Changes

- The delegation rules say that after `too big` there are two options: split the chunk, or send it to `chunk-builder` with `model: sonnet`. Building never goes to `general-purpose`, and a brief never says not to split.
- The delegation rules require one behaviour in each builder brief, and state the measured start cost of a builder and of a `general-purpose` agent.
- A chunk is one behaviour plus whatever files it needs, replacing "one behaviour, or one file and its test".
- On every start, the sandbox removes context-mode's brief-rewriting hook from its own copy of the plugin. The host's copy is not changed. context-mode has no setting for this.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `sandbox/agent-delegation`: chunk definition, rules after `too big`, and agent briefs reaching the agent unchanged. This capability is added by `agent-token-budget`, which must be archived first.

## Impact

- `rules/agent-delegation.md`, `agents/chunk-builder.md`, `entrypoint.sh`
- `test/agent-delegation.test.sh`, `test/entrypoint.test.sh`
- `README.md`
- `general-purpose` and other agents no longer receive context-mode's instructions in their briefs. The plugin's hooks on their tool calls still apply.
