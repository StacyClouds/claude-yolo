## Why

The delegation rules are text, and the main thread can ignore them. In a stage 2 session (303 turns, about 42M tokens read from cache) the rules were loaded and the main thread still started 10 `general-purpose` Sonnet agents for building and mutation work, ran builds and tests directly in the main thread, and carried a context of 140k tokens per turn on average (peak 243k) without clearing.

## What Changes

- A baked hook script `hooks/delegation-guard.sh` is added with three checks:
  - **Agent guard:** a call to the `general-purpose` agent (named or defaulted) whose description or prompt is about building, testing or mutation work is denied, with a message pointing to `chunk-builder`, `chunk-reviewer` or `command-runner`.
  - **Test run nudge:** the main thread running `dotnet test`, `dotnet build`, `go test`, `pytest`, `npm test` or Stryker through Bash gets a reminder to use `command-runner`. The command still runs.
  - **Context warning:** when the main thread's context passes 120k tokens, and again for each further 40k, it gets a reminder to finish the chunk and have the user `/clear`.
- Calls made by sub-agents are never nudged or warned.
- `entrypoint.sh` registers the three hooks in the container's own `settings.json` on every start, without duplicating them and without touching other hooks.
- The Dockerfile bakes `hooks/` to `/opt/hooks`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `sandbox/agent-delegation`: the rules are backed by hooks.

## Impact

`hooks/delegation-guard.sh` (new), `entrypoint.sh`, `Dockerfile`, `test/delegation-guard.test.sh` (new), `test/entrypoint.test.sh`, `test/dockerfile.test.sh`, `README.md`.
