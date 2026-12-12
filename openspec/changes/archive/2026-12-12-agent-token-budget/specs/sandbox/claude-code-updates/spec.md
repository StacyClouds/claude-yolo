## MODIFIED Requirements

### Requirement: Image build installs the latest Claude Code release
The sandbox image build SHALL install the latest available `@anthropic-ai/claude-code` release from npm, rather than a pinned version number. This SHALL hold for every build, including a plain `docker build` or a first build that reuses cached layers, and not only for `claude-yolo rebuild`. The install layer SHALL be invalidated whenever npm's latest release changes.

#### Scenario: Building the image
- **WHEN** the sandbox image is built
- **THEN** the `npm install -g` step SHALL resolve and install the newest `@anthropic-ai/claude-code` release available on npm at that time

#### Scenario: Cached build after a new release
- **WHEN** the Dockerfile is inspected
- **THEN** before the `npm install -g` step it fetches npm's `latest` record for `@anthropic-ai/claude-code` with a remote `ADD`, so a new release changes that layer's content and forces the install to rerun
