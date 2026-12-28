## Why

Hook commands in the host's `settings.json` use absolute host paths such as `/Users/<name>/.claude/hooks/...`. These do not exist in the container, so the hooks fail on startup with `not found`.

## What Changes

- On start, hook commands pointing into a host `~/.claude` folder are rewritten to the container's `~/.claude`.
- The host's `hooks` folder is synced into the container, like `agents` and `skills`.

## Capabilities

### Modified Capabilities
- `sandbox/host-claude-config`: host hooks work inside the container.

## Impact

`entrypoint.sh`, `test/entrypoint.test.sh`. Needs an image rebuild. The host's files are not changed.
