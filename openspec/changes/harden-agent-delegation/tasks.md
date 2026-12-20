## 1. Rules and runner (Red-Green-Green)

- [x] 1.1 Red: add checks to `test/agent-delegation.test.sh` for the new rule and runner text. Run it and see it fail.
- [x] 1.2 Green: update `rules/agent-delegation.md` (under 4,000 bytes) and `agents/command-runner.md`. Run every `test/*.test.sh` and see them pass.

## 2. Real session

- [ ] 2.1 After an image rebuild, check one session: no agent output file read, no runner reply before its command finished, no Sonnet builder without a single-behaviour reason.
