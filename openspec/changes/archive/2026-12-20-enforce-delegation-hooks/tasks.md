## 1. Hook script (Red-Green-Green)

- [x] 1.1 Red: add `test/delegation-guard.test.sh` covering the agent guard, bash nudge, context warning and sub-agent skip. See it fail.
- [x] 1.2 Green: add `hooks/delegation-guard.sh`. See it pass.

## 2. Registration and packaging (Red-Green-Green)

- [x] 2.1 Red: add checks to `test/entrypoint.test.sh` (registered, idempotent, other hooks kept) and `test/dockerfile.test.sh` (`/opt/hooks`). See them fail.
- [x] 2.2 Green: update `entrypoint.sh` and `Dockerfile`; mention the hooks in `README.md`. Run every `test/*.test.sh`.

## 3. Real session

- [x] 3.1 After an image rebuild, check that a building brief to `general-purpose` is denied and that the context warning shows.
