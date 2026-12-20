## Why

A session on the tightened rules still wasted work: the main thread read an agent's whole transcript to find a five-line answer, `command-runner` replied while its runs were still going, a brief with four jobs was refused and resent whole to Sonnet, and builders started on Sonnet without a Haiku attempt.

## What Changes

- The rules say never to read an agent's output file or transcript.
- The rules say a brief with more than one behaviour is split, and Sonnet is only for a single behaviour.
- The rules say writing code or tests from a brief is not design judgement.
- `command-runner` replies only after its commands have finished, and reports `failed` when an expected output file is missing.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `sandbox/agent-delegation`: model and chunk rules, reading agent output, and when the runner replies.

## Impact

`rules/agent-delegation.md`, `agents/command-runner.md`, `test/agent-delegation.test.sh`.
