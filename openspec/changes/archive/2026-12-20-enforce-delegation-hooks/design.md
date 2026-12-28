## Decisions

- One script with a mode argument (`agent`, `bash`, `context`), registered three times, so the logic lives in one tested file.
- The guard matches keywords in the description and prompt (`implement`, `build`, `tests`, `tdd`, `mutation`, `stryker`, `red-green`, `refactor`, `wire`, `finish`). Research and search briefs do not match and pass. A false positive is fixed by rewording or by using a baked agent.
- Denial uses exit code 2 with the reason on stderr. Nudges and warnings print `hookSpecificOutput.additionalContext` JSON and exit 0.
- Sub-agent calls are recognised by an `agent_id` field in the hook input and skipped for the nudge and the warning.
- Context size is the last assistant message's `input_tokens + cache_creation_input_tokens + cache_read_input_tokens` in the transcript. The last warned level is kept in `${TMPDIR:-/tmp}/claude-delegation-<session_id>` so each band warns once.
- Thresholds can be overridden with `DELEGATION_CONTEXT_WARN` (default 120000) and `DELEGATION_CONTEXT_STEP` (default 40000).
- A missing `jq`, unreadable input or missing transcript makes the hook allow and stay silent.
