## 1. Confirm Claude Code mechanisms

- [x] 1.1 In the running container, confirm against the installed Claude Code version (docs or `claude --help`/changelog):
  - (a) `CLAUDE_CODE_SUBAGENT_MODEL` sets the default sub-agent model
  - (b) `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE` sets the auto-compact threshold
  - (c) `~/.claude/rules/*.md` is loaded into every session

  Record the result in design.md. If any of these fails, update the spec and the tasks below before going on.

## 2. Agent definitions (Red-Green-Green)

- [x] 2.1 Red: create `test/agent-delegation.test.sh` in the `host-services-skill.test.sh` style. It checks for each of `agents/chunk-builder.md`, `chunk-reviewer.md` and `command-runner.md`:
  - the file exists
  - the front matter has `name`, a `description` and `model: haiku`
  - the `tools` line does not contain `Agent`
  - the reviewer and runner `tools` lines contain neither `Edit` nor `Write`
  - the reply limit text is present (5 lines, or 10 findings)
  - it says not to return code, diffs or raw output
  - it says not to read whole docs, specs or design files

  Run it and see it fail.
- [x] 2.2 Green: write the three agent files to meet the spec. The builder also says one behaviour or file per call, failing test first, and to stop with `too big` and a suggested split. Run the test and see it pass.
- [x] 2.3 Red: add Dockerfile checks to the test (copies `agents/` to `/opt/agents`). Run it and see it fail. Green: add the `COPY` line next to the `skills/host-services` one. Run it and see it pass.

## 3. Delegation rule file (Red-Green-Green)

- [x] 3.1 Red: add checks for `rules/agent-delegation.md`:
  - the file exists and is under 4,000 bytes
  - it names all three agents
  - it says never to tell an agent to read the docs
  - it says no `model` by default and never Opus for sub-agents
  - it mentions `/clear`
  - it mentions `SendMessage`
  - the Dockerfile copies `rules/` to `/opt/rules`

  Run them and see them fail.
- [x] 3.2 Green: write the rule file covering every item in the "Always-loaded delegation rules" requirement, and add the Dockerfile `COPY`. Run the test and see it pass.

## 4. Image environment defaults (Red-Green-Green)

- [x] 4.1 Red: add checks that the Dockerfile has `ENV CLAUDE_CODE_SUBAGENT_MODEL=haiku` and `ENV CLAUDE_AUTOCOMPACT_PCT_OVERRIDE=25`. Run them and see them fail. Green: add both lines, each with a short comment giving the reason. Run the test and see it pass.

## 5. Start-up backfill (Red-Green-Green)

- [x] 5.1 Red: in `test/entrypoint.test.sh`, following its existing baked-skills cases, add cases for agents and rules:
  - they are backfilled when the host has none
  - a host `agents/chunk-builder.md` and `rules/agent-delegation.md` keep the host's content

  Add `CLAUDE_YOLO_BAKED_AGENTS` and `CLAUDE_YOLO_BAKED_RULES` overrides to point the test at fixtures. Run the test and see it fail.
- [x] 5.2 Green: in `entrypoint.sh`, add the two variables (defaulting to `/opt/agents` and `/opt/rules`) and two `backfill` calls next to the skills ones. Run `test/entrypoint.test.sh` and see it pass.

## 6. Docs and verification

- [x] 6.1 Add a README section: the three agents, the rule file, the two environment defaults, and how to override each one from the host (same-name file in `~/.claude/agents` or `~/.claude/rules`, or `-e` for the environment variables).
- [x] 6.2 Run every `test/*.test.sh` and `hadolint Dockerfile`, and confirm they all pass. Run the `test-integrity-sweep` skill over the diff.

## 7. Rebuilt image takes effect (Red-Green-Green)

- [x] 7.1 Red: in `test/entrypoint.test.sh`, add a case where `~/.claude/agents/chunk-builder.md` holds old content, the host has none and the baked file is newer. Expect the baked content after start-up. Run it and see it fail.
- [x] 7.2 Green: in `entrypoint.sh`, replace the two `backfill` calls for agents and rules with a step that copies each baked file unless `$HOST_CLAUDE` has the same name. Run `test/entrypoint.test.sh` and confirm all cases pass, including host-wins.
- [x] 7.3 Red: in `test/dockerfile.test.sh`, add a check that an `ADD https://registry.npmjs.org/@anthropic-ai/claude-code/latest` line comes before the `@anthropic-ai/claude-code@latest` install line. Run it and see it fail. Green: add the `ADD` line, then run the test and see it pass.
- [x] 7.4 Update the README to say that baked agents and rules refresh on every start, and that every build picks up the latest Claude Code. Run every `test/*.test.sh` and `hadolint Dockerfile`.

## 8. Manual check

- [ ] 8.1 After an image rebuild, Stace checks one real delegation in a sandbox session: the agent runs on Haiku, the brief is short and the reply fits the limit. Compare its token use with the `d397c6f5` figures in the proposal.
