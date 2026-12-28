# Sandbox for running `claude --dangerously-skip-permissions` (YOLO mode) safely.
#
# Isolation model:
#   - Only /workspace (the mounted project folders) is writable project data.
#   - A real `git` binary is installed, but `/usr/local/bin/git` shadows it on
#     PATH with a wrapper that blocks `push` (and its plumbing equivalent
#     `send-pack`) to any remote, however invoked, while delegating every
#     other subcommand to the real binary at /usr/bin/git. Claude can branch,
#     stage, commit, and read history freely against a repository anywhere
#     under /workspace (including a workspace holding several repos, nested
#     or as siblings), but cannot send refs to a remote. No host git config,
#     credentials, or SSH keys are copied in regardless, so even an unblocked
#     push would have nothing to authenticate with against a private remote.
#     See openspec/changes/add-restricted-git for the full rationale.
#   - Plugin/settings/agent/skill configuration is NOT baked into the image.
#     It comes from a read-only, run-time mount of the host's `~/.claude`
#     folder (see the claude-yolo script) - the sandbox uses the same plugins
#     and settings as the host's own Claude Code. A build-time-baked opsx
#     fallback still exists below for when the host has no `~/.claude`.
#   - The host mount lands at /home/node/.claude-host, not directly on
#     /home/node/.claude: entrypoint.sh copies just the config items (CLAUDE.md,
#     settings, agents, skills, plugins, commands, ...) into the writable
#     /home/node/.claude on every start, so Claude's own runtime state there
#     (login credentials, sessions, project trust, todos) stays on the
#     persistent claude-yolo-home volume instead of being shadowed by the
#     read-only host mount. See entrypoint.sh for the full item list.
#   - entrypoint.sh also pre-accepts the workspace-trust dialog for /workspace
#     (the project mount is always at that fixed in-container path) and backfills
#     the Anthropic "frontend-design" skill if the host didn't already provide
#     one, so neither has to be repeated by hand on every fresh container/volume.
#
# Build:  docker build -t claude-yolo .
# Run:    claude-yolo   (see the claude-yolo script alongside this file)

# serena's plugin-provided MCP config (from the official marketplace) launches
# it via `uvx --from git+https://github.com/oraios/serena serena
# start-mcp-server`. Left as-is, that would re-clone and re-resolve the
# package from GitHub on every single container start, rather than once.
# This throwaway stage has a real `git` purely to pre-install serena once at
# build time; only its *output* (a self-contained tool install, no git
# involved) is copied into the final stage. It's a public repo, so — unlike
# the plugin-marketplace builder stage removed elsewhere in this change — no
# SSH/credentials are needed here either.
FROM node:22-bookworm-slim AS serena-builder
SHELL ["/bin/bash", "-o", "pipefail", "-c"]
RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates curl git python3 \
    && rm -rf /var/lib/apt/lists/*
RUN curl -LsSf https://astral.sh/uv/install.sh | sh
ENV PATH="/root/.local/bin:${PATH}"
# Baked outside /home/node (see the frontend-design skill and openspec-baked
# comments further below for why: /home/node is the claude-yolo-home named
# volume, which shadows anything baked straight into it after the volume's
# first init).
ENV UV_TOOL_DIR=/opt/serena-tool/tools
ENV UV_TOOL_BIN_DIR=/opt/serena-tool/bin
# Not `--from git+URL serena` (the pattern the plugin's own `uvx` invocation
# uses): for `uvx`, the trailing name is the *entry-point/command* to run,
# but for `uv tool install` the positional name must match the package's own
# name - which this repo's pyproject.toml calls `serena-agent`, not `serena`,
# and passing `--from` alongside a mismatched name is a hard error. Installing
# the URL directly lets uv resolve the package name itself; it still exposes
# every console-script entry point the package defines (including `serena`,
# which is what entrypoint.sh actually invokes) into UV_TOOL_BIN_DIR.
RUN uv tool install git+https://github.com/oraios/serena

FROM node:22-bookworm-slim
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# Set early (not just before USER node) so every root-run step below that
# writes into a user home directory — e.g. `dotnet tool install -g` — lands
# under /home/node instead of /root.
ENV HOME=/home/node

# A real `git` is installed below, but /usr/local/bin/git (earlier than
# /usr/bin/git on the default Debian PATH, same trick the old stub relied on)
# is git-wrapper.sh: a wrapper that blocks only `push` and its plumbing
# equivalent `send-pack` - to any remote, however invoked, not just one named
# `origin` - and delegates every other subcommand to the real binary at
# /usr/bin/git. See git-wrapper.sh itself for how it resolves the actual
# subcommand, and openspec/changes/add-restricted-git for the full rationale.
# safe.directory is set to `*` (not just /workspace) and a fallback identity
# is configured globally so this works with no manual setup against any
# repository anywhere under /workspace, including a workspace holding several
# repos, nested or as siblings - ownership-mismatch protection isn't a
# meaningful boundary in this single-user, single-purpose container.
# python3 is here for the `uv`/`uvx` install below, not for git-adjacent
# reasons - uv can also fetch its own Python, but a system python3 avoids
# relying on that network fetch every time a fresh container starts.
RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates curl bash tini python3 jq git sudo procps \
    && rm -rf /var/lib/apt/lists/* \
    && git config --system --add safe.directory '*' \
    && git config --system user.name 'Claude Sandbox' \
    && git config --system user.email 'sandbox@localhost' \
    && echo 'node ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/node \
    && chmod 0440 /etc/sudoers.d/node
COPY --chown=root:root git-wrapper.sh /usr/local/bin/git
RUN chmod +x /usr/local/bin/git

ARG OPENSPEC_VERSION=1.11.0
# opencode-ai is the npm package for the `opencode` CLI (opencode.ai), used by
# the opencode-yolo script/entrypoint - see openspec/changes/add-opencode-yolo.
ARG OPENCODE_VERSION=1.18.34
# claude-code is deliberately unpinned (@latest, not an ARG-pinned version
# like openspec/opencode above) so image builds pick up whatever Anthropic
# has published most recently - see openspec/changes/float-claude-code-version.
# Docker caches this layer by instruction text, so "@latest" alone would go
# stale; `claude-yolo rebuild` passes a fresh CLAUDE_CODE_CACHE_BUST value to
# force the install to rerun - see openspec/changes/rebuild-refreshes-claude-code.
ARG CLAUDE_CODE_CACHE_BUST=
# Fetch npm's "latest" record for claude-code. Docker re-fetches a remote ADD
# on every build and keeps the cache only if the content is unchanged, so a
# new release reruns the install below on ANY build (plain `docker build`,
# first build), not only `claude-yolo rebuild`. See
# openspec/changes/agent-token-budget.
ADD https://registry.npmjs.org/@anthropic-ai/claude-code/latest /tmp/claude-code-latest.json
# chown the npm global prefix to "node" (it's root-owned by default) so the
# unprivileged "node" user this container runs as can `npm install -g`
# itself at runtime, not just during this root-run build step.
RUN npm install -g \
        @anthropic-ai/claude-code@latest \
        @fission-ai/openspec@${OPENSPEC_VERSION} \
        opencode-ai@${OPENCODE_VERSION} \
    && chown -R node:node "$(npm config get prefix)"

# claude-code floats to whatever's newest at build time (above); Claude
# Code's own background auto-updater would otherwise silently upgrade it
# again on every start (and re-check periodically while running), drifting
# the running container away from that build-time version. This only
# disables the background check/install — `claude update` still works if
# you deliberately want to move off the version this image was built with.
ENV DISABLE_AUTOUPDATER=1

# Anthropic's official "frontend-design" skill (github.com/anthropics/skills),
# fetched at build time into a path outside /home/node so it survives the
# claude-yolo-home volume mount (which shadows everything baked in under
# /home/node after the volume's first init). entrypoint.sh copies it into
# /home/node/.claude/skills on every start, unless the host's own ~/.claude
# already provides a skill by that name.
# A remote ADD is re-fetched on every build, so a changed skill reruns the
# download below.
ADD https://raw.githubusercontent.com/anthropics/skills/main/skills/frontend-design/SKILL.md /tmp/frontend-design-latest.md
RUN mkdir -p /opt/skills/frontend-design \
    && curl -fsSL -o /opt/skills/frontend-design/SKILL.md \
        https://raw.githubusercontent.com/anthropics/skills/main/skills/frontend-design/SKILL.md \
    && curl -fsSL -o /opt/skills/frontend-design/LICENSE.txt \
        https://raw.githubusercontent.com/anthropics/skills/main/skills/frontend-design/LICENSE.txt \
    && chown -R node:node /opt/skills

# Google Chrome's "modern-web-guidance" skill and the command it calls, from
# the same npm package so their versions match. The command is wrapped to turn
# off usage telemetry, which would send search queries to Google. The flag is
# used rather than DISABLE_TELEMETRY, which Claude Code also reads.
ADD https://registry.npmjs.org/modern-web-guidance/latest /tmp/modern-web-guidance-latest.json
COPY scripts/wrap-web-guidance-skill.sh /tmp/wrap-web-guidance-skill.sh
RUN npm install -g modern-web-guidance@latest \
    && pkg="$(npm root -g)/modern-web-guidance" \
    && mkdir -p /opt/skills/modern-web-guidance \
    && cp "$pkg/skills/modern-web-guidance/SKILL.md" /opt/skills/modern-web-guidance/ \
    && sh /tmp/wrap-web-guidance-skill.sh /opt/skills/modern-web-guidance/SKILL.md \
    && rm /tmp/wrap-web-guidance-skill.sh \
    && rm "$(npm config get prefix)/bin/modern-web-guidance" \
    && printf '#!/bin/sh\nexec node %s "$@" --telemetry=false\n' "$pkg/skills/modern-web-guidance/modern-web.mjs" \
        > "$(npm config get prefix)/bin/modern-web-guidance" \
    && chmod +x "$(npm config get prefix)/bin/modern-web-guidance" \
    && chown -R node:node "$pkg" /opt/skills/modern-web-guidance

# Microsoft SQL skills, kept in /opt/sql-skills rather than /opt/skills so they
# stay outside the skill list (no per-session token cost). The router skill is
# the only one listed. DO_NOT_TRACK is set on this step only, because Claude
# Code also reads DISABLE_TELEMETRY and that must not be set for the session.
# A new commit on the repo reruns the install.
ADD https://api.github.com/repos/microsoft/microsoft-sql/commits/HEAD /tmp/microsoft-sql-latest.json
COPY scripts/build-sql-skills-index.sh /tmp/build-sql-skills-index.sh
RUN HOME=/tmp/mssql-skills DO_NOT_TRACK=1 npx -y skills add microsoft/microsoft-sql -g -a claude-code -y \
    && mkdir -p /opt/sql-skills \
    && mv /tmp/mssql-skills/.claude/skills/* /opt/sql-skills/ \
    && rm -rf /tmp/mssql-skills \
    && sh /tmp/build-sql-skills-index.sh /opt/sql-skills \
    && rm /tmp/build-sql-skills-index.sh \
    && chown -R node:node /opt/sql-skills

# Skills written for this sandbox, kept in the repo and baked outside
# /home/node for the same reason as frontend-design above. entrypoint.sh
# backfills them into ~/.claude/skills on every start.
COPY --chown=node:node skills/host-services /opt/skills/host-services
COPY --chown=node:node skills/stryker-mutation-test /opt/skills/stryker-mutation-test
COPY --chown=node:node skills/test-integrity-sweep /opt/skills/test-integrity-sweep
COPY --chown=node:node skills/microsoft-sql /opt/skills/microsoft-sql

# Small-chunk sub-agents (Haiku, no Agent tool, short fixed replies) and the
# always-loaded rule file that tells the main thread how to brief and size
# work for them. Baked outside /home/node like the skills above;
# entrypoint.sh backfills them into ~/.claude/agents and ~/.claude/rules, so
# a same-named host file wins.
COPY --chown=node:node agents /opt/agents
COPY --chown=node:node rules /opt/rules
COPY --chown=node:node hooks /opt/hooks

# Sub-agents spawned without a model run on Haiku, not on the main thread's
# model. A per-call `model` still overrides this, which is how a chunk steps
# up to Sonnet. Override with `docker run -e`.
ENV CLAUDE_CODE_SUBAGENT_MODEL=haiku
# Compact the main thread at about 25% of its context window. Every turn
# re-reads the whole context, so a 500k-token thread costs ~10x a 50k one.
ENV CLAUDE_AUTOCOMPACT_PCT_OVERRIDE=25

# uv/uvx: general-purpose Python tool runner, kept available at runtime for
# any plugin or ad-hoc script that wants it (e.g. `uvx <tool>`). Not what
# actually runs serena any more — see the serena-tool copy below — which
# avoids re-cloning and re-resolving serena's package from GitHub on every
# single container start.
# chown: this installer runs as root (USER node isn't set until later in
# this file) with HOME=/home/node, so it creates /home/node/.local root-owned
# in this image layer. A brand-new named volume mounted at /home/node is
# seeded from that layer, preserving that ownership - harmless for Claude
# Code (which only ever writes under ~/.claude), but opencode writes its own
# state under ~/.local/share/opencode and fails with EACCES as the
# unprivileged node user without this.
RUN curl -LsSf https://astral.sh/uv/install.sh | sh \
    && chown -R node:node /home/node/.local
ENV PATH="${PATH}:/home/node/.local/bin"

# Baked by the serena-builder stage above at a pinned version. entrypoint.sh
# rewrites the serena plugin's own .mcp.json to invoke this directly, instead
# of its default `uvx --from git+...` command, so starting serena's MCP
# server doesn't re-fetch the package from GitHub on every container start.
COPY --from=serena-builder /opt/serena-tool /opt/serena-tool
RUN chown -R node:node /opt/serena-tool
ENV PATH="${PATH}:/opt/serena-tool/bin"

# .NET SDKs (8, 9, 10 and 11, all GA) via
# Microsoft's official install script. Not apt: Microsoft's Debian feed
# only publishes dotnet-sdk packages for amd64, and this image is built
# on arm64 (Apple Silicon) too. Each GA --channel pins the major.minor
# band and floats to the latest patch within it on every build.
#
# libicu72: node:*-slim ships no ICU globalization data, and .NET aborts
# outright without it (not just for culture-aware formatting/sorting —
# `dotnet build` itself won't run). Installed rather than opting into
# DOTNET_SYSTEM_GLOBALIZATION_INVARIANT, so mounted projects behave the
# same here as on a normal dev machine.
RUN apt-get update && apt-get install -y --no-install-recommends libicu72 \
    && rm -rf /var/lib/apt/lists/* \
    && curl -sSL -o /tmp/dotnet-install.sh https://dot.net/v1/dotnet-install.sh \
    && chmod +x /tmp/dotnet-install.sh \
    && /tmp/dotnet-install.sh --channel 8.0 --install-dir /usr/share/dotnet \
    && /tmp/dotnet-install.sh --channel 9.0 --install-dir /usr/share/dotnet \
    && /tmp/dotnet-install.sh --channel 10.0 --install-dir /usr/share/dotnet \
    && /tmp/dotnet-install.sh --channel 11.0 --install-dir /usr/share/dotnet \
    && rm /tmp/dotnet-install.sh
ENV DOTNET_ROOT=/usr/share/dotnet
ENV PATH="${PATH}:/usr/share/dotnet"

# dotnet-stryker (mutation testing), installed as a global dotnet tool.
# Deliberately unpinned — always whatever's newest on NuGet at build time,
# same floating approach already used for the .NET SDK channels.
#
# `dotnet` picks the highest installed SDK to run its own CLI commands
# unless a global.json says otherwise, which here means the 11.0 SDK.
# The 11 preview build (confirmed: 11.0.100-rc.1.26425.128) hung indefinitely
# partway through `tool install` — package signature verification/extraction
# never completes. Pinning this command to the 10.0 GA SDK via a scratch
# global.json sidestepped it (not re-tested on the GA SDK). The installed tool
# itself still runs fine later under whichever SDK a mounted project uses.
WORKDIR /tmp/stryker-install
RUN printf '{"sdk":{"version":"10.0.100","rollForward":"latestFeature"}}' > global.json \
    && dotnet tool install -g dotnet-stryker \
    && rm -f global.json
WORKDIR /
RUN rm -rf /tmp/stryker-install
ENV PATH="${PATH}:/home/node/.dotnet/tools"

# Writable dotnet home for the node user. The default ~/.dotnet can be
# permission-denied here, and a long path breaks the template-engine mutex.
# Set as image ENV (not just a profile.d/.bashrc edit) so non-interactive
# processes — e.g. Claude Code spawning the Aspire MCP server — get it too.
# entrypoint.sh re-creates the dir on every start, since /home/node is the
# claude-yolo-home volume and may predate this image.
ENV DOTNET_CLI_HOME=/home/node/dn
ENV DOTNET_NOLOGO=1
ENV ASPIRE_CLI_TELEMETRY_OPTOUT=1
RUN mkdir -p /home/node/dn && chown node:node /home/node/dn \
    && printf 'export DOTNET_CLI_HOME=/home/node/dn\nexport DOTNET_NOLOGO=1\nexport ASPIRE_CLI_TELEMETRY_OPTOUT=1\n' \
        > /etc/profile.d/dotnet-home.sh

# Aspire CLI (a dotnet tool; provides `aspire` and `aspire agent mcp` for the
# Aspire MCP server). 17.0.2 is the latest stable on NuGet at time of writing;
# bump it to match the Aspire.AppHost.Sdk version of mounted projects.
# Installed with --tool-path under /opt (not ~/.dotnet/tools) so the
# claude-yolo-home volume can't shadow it, then symlinked into
# /usr/local/bin so non-interactive processes (which don't source any shell
# profile) find it. `tool update` installs when absent, so this is idempotent.
# Pinned to the 10.0 SDK via scratch global.json for the same reason as the
# stryker install above. `aspire agent init` is deliberately NOT run: it
# writes project files (.mcp.json, skills, hooks) into the mounted workspace.
ARG ASPIRE_CLI_VERSION=17.0.2
WORKDIR /tmp/aspire-install
RUN printf '{"sdk":{"version":"10.0.100","rollForward":"latestFeature"}}' > global.json \
    && dotnet tool update Aspire.Cli --tool-path /opt/aspire-cli --version "${ASPIRE_CLI_VERSION}" \
    && rm -f global.json \
    && ln -sf /opt/aspire-cli/aspire /usr/local/bin/aspire \
    && chown -R node:node /opt/aspire-cli /home/node/dn
WORKDIR /
RUN rm -rf /tmp/aspire-install

# Hadolint (Dockerfile linter), as the upstream static binary. Release assets
# are named by uname-style arch (x86_64 / arm64), hence the dpkg mapping — the
# image builds on both amd64 and arm64. Pinned via ARG (bump deliberately;
# 2.15.1 is the latest release at time of writing). Picks up /workspace's
# .hadolint.yaml automatically when run from a mounted project.
ARG HADOLINT_VERSION=2.15.1
RUN case "$(dpkg --print-architecture)" in \
        amd64) HADOLINT_ARCH=x86_64 ;; \
        arm64) HADOLINT_ARCH=arm64 ;; \
        *) echo "unsupported architecture" >&2; exit 1 ;; \
    esac \
    && curl -fsSL -o /usr/local/bin/hadolint \
        "https://github.com/hadolint/hadolint/releases/download/v${HADOLINT_VERSION}/hadolint-linux-${HADOLINT_ARCH}" \
    && chmod +x /usr/local/bin/hadolint

# Go: always the newest stable release at build time. The ADD is re-fetched on
# every build, so a new release reruns the install below.
ADD https://go.dev/VERSION?m=text /tmp/go-version
RUN curl -fsSL "https://go.dev/dl/$(head -n1 /tmp/go-version).linux-$(dpkg --print-architecture).tar.gz" \
        | tar -C /usr/local -xz
# /home/node/go/bin: where the node user's own `go install` puts binaries.
ENV PATH="${PATH}:/usr/local/go/bin:/home/node/go/bin"
# Language server, debugger and linter. HOME and GOPATH point at /tmp so this
# root-run step leaves no root-owned folders under /home/node.
RUN export HOME=/tmp/go-build GOPATH=/tmp/go-build/path GOBIN=/usr/local/bin \
    && go install golang.org/x/tools/gopls@latest \
    && go install github.com/go-delve/delve/cmd/dlv@latest \
    && go install github.com/go-gremlins/gremlins/cmd/gremlins@latest \
    && curl -fsSL https://raw.githubusercontent.com/golangci/golangci-lint/HEAD/install.sh \
        | sh -s -- -b /usr/local/bin \
    && chmod -R u+w /tmp/go-build \
    && rm -rf /tmp/go-build /tmp/go-version

# C compiler for cgo (`go test -race`) and Python packages built from source.
# Python: pip and venv for system python3, and ruff (lint and format). Kept
# under /opt so the claude-yolo-home volume can't shadow it.
RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential python3-pip python3-venv \
    && rm -rf /var/lib/apt/lists/* \
    && UV_CACHE_DIR=/tmp/uv-cache UV_TOOL_DIR=/opt/python-tools UV_TOOL_BIN_DIR=/usr/local/bin \
        uv tool install ruff \
    && rm -rf /tmp/uv-cache

# mutmut (Python mutation testing) imports the project's own code and tests, so
# an isolated tool install can't see their dependencies. This wrapper adds it to
# the project's environment for the run instead.
RUN printf '#!/bin/sh\nexec uv run --with mutmut mutmut "$@"\n' > /usr/local/bin/mutmut \
    && chmod +x /usr/local/bin/mutmut

# Svelte: the framework itself is a per-project dependency; these are the
# package manager and editor support around it.
RUN npm install -g pnpm@latest typescript@latest svelte-language-server@latest \
    && chown -R node:node "$(npm config get prefix)"

# Bake OpenSpec's Claude Code integration — the `opsx:*` commands
# (.claude/commands/opsx) and openspec-* skills (.claude/skills) — into
# /opt, NOT into /home/node/.claude directly. /home/node is the
# claude-yolo-home named volume: Docker only seeds a brand-new *empty*
# volume from the image's content, so anything baked straight into
# /home/node/.claude would never reach an already-existing volume (the
# normal case, since the volume outlives image rebuilds) — same reasoning
# as the frontend-design skill above. entrypoint.sh backfills from here into
# /home/node/.claude on every start, filling in only what the host's own
# ~/.claude doesn't already provide.
RUN openspec init --tools claude --force --no-animation /opt/openspec-baked \
    && chown -R node:node /opt/openspec-baked

# Default status line, baked outside /home/node for the same reason as the
# OpenSpec content above (the claude-yolo-home volume would shadow it).
# entrypoint.sh installs it into /home/node/.claude when the host has no
# statusline-command.sh of its own.
COPY --chown=root:root statusline-command.sh /opt/statusline/statusline-command.sh

COPY --chown=root:root entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

# Used only by the opencode-yolo script (via `docker run --entrypoint`), never
# by claude-yolo - see openspec/changes/add-opencode-yolo. Baked in here
# regardless, same as entrypoint.sh above, so one image serves both scripts.
COPY --chown=root:root opencode-entrypoint.sh /usr/local/bin/opencode-entrypoint.sh
RUN chmod +x /usr/local/bin/opencode-entrypoint.sh

USER node
WORKDIR /workspace

# claude and its mode flags (--dangerously-skip-permissions or not) are
# supplied by the claude-yolo script's `docker run` command, not baked in
# here, so the same image serves both "yolo" and "run" modes. entrypoint.sh
# syncs the host-config items from /home/node/.claude-host (if mounted) into
# /home/node/.claude before exec-ing into tini.
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
