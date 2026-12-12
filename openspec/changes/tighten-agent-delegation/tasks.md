## 1. Chunk definition (Red-Green-Green)

- [x] 1.1 Red: in `test/agent-delegation.test.sh`, check that `chunk-builder.md` says one behaviour may touch the files it needs and no longer says `one file and its test`. Run it and see it fail.
- [x] 1.2 Green: update the description, opening line and "Too big" section of `agents/chunk-builder.md`. Run the test and see it pass.

## 2. Delegation rules (Red-Green-Green)

- [x] 2.1 Red: add checks that `rules/agent-delegation.md` offers only splitting or `chunk-builder` with `model: sonnet` after `too big`, forbids building with `general-purpose` and "do not split" briefs, requires one behaviour per brief, gives the 14k and 36k start costs (replacing the `23k` check), and no longer says `one file and its test`. Run it and see it fail.
- [x] 2.2 Green: update the rule file, keeping it under 4,000 bytes. Run the test and see it pass.

## 3. Unchanged briefs (Red-Green-Green)

- [x] 3.1 Red: in `test/entrypoint.test.sh`, add cases for the three scenarios of "Agent briefs reach the agent unchanged", including both a cache and a marketplace copy. Run it and see it fail.
- [x] 3.2 Green: in `entrypoint.sh`, after the plugin sync, remove the `Agent` entry from context-mode's `hooks.json` files. Run the test and see it pass.

## 4. Docs and verification

- [x] 4.1 Update the README's delegation section, including that context-mode no longer adds text to agent briefs. Run every `test/*.test.sh` and `hadolint Dockerfile`, then the `test-integrity-sweep` skill over the diff.
- [ ] 4.2 After an image rebuild, Stace checks one real session with delegation: no `context_window_protection` block in any agent's brief, and no `general-purpose` agent used for building.
