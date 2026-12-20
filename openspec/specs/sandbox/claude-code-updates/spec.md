# claude-code-updates Specification

## Purpose

Defines how the sandbox image keeps the bundled Claude Code CLI current: resolved to the latest release at build time, then held fixed for the life of a running container.

## Requirements

### Requirement: Image build installs the latest Claude Code release
The sandbox image build SHALL install the latest available `@anthropic-ai/claude-code` release from npm, rather than a pinned version number. This SHALL hold for every build, including a plain `docker build` or a first build that reuses cached layers, and not only for `claude-yolo rebuild`. The install layer SHALL be invalidated whenever npm's latest release changes.

#### Scenario: Building the image
- **WHEN** the sandbox image is built
- **THEN** the `npm install -g` step SHALL resolve and install the newest `@anthropic-ai/claude-code` release available on npm at that time

#### Scenario: Cached build after a new release
- **WHEN** the Dockerfile is inspected
- **THEN** before the `npm install -g` step it fetches npm's `latest` record for `@anthropic-ai/claude-code` with a remote `ADD`, so a new release changes that layer's content and forces the install to rerun

### Requirement: Running containers never auto-update Claude Code
Once a container is running, Claude Code's own background auto-updater SHALL remain disabled, so the version installed at build time does not change while the container is in use.

#### Scenario: Claude Code running inside a container
- **WHEN** Claude Code runs inside a started container
- **THEN** it SHALL NOT check for or install an update in the background
- **AND** the installed version SHALL remain the one resolved at build time until the image is rebuilt

### Requirement: Rebuild installs the latest Claude Code release despite cached layers
`claude-yolo rebuild` SHALL cause the Claude Code install step to run again, so the rebuilt image contains the newest `@anthropic-ai/claude-code` release regardless of which earlier build layers are cached. It SHALL also refresh the base image.

#### Scenario: Rebuilding with a warm layer cache
- **WHEN** the user runs `claude-yolo rebuild` and a previous build's layers are cached
- **THEN** the `docker build` call SHALL include a `CLAUDE_CODE_CACHE_BUST` build argument whose value differs from the previous rebuild
- **AND** the `docker build` call SHALL include `--pull`

#### Scenario: First-time build when the image is missing
- **WHEN** the user runs `claude-yolo` or `claude-yolo run` and no image exists
- **THEN** the image SHALL be built without the cache-busting argument
