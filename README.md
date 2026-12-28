# claude-yolo

[![Lint](https://github.com/StacyClouds/claude-yolo/actions/workflows/lint.yml/badge.svg)](https://github.com/StacyClouds/claude-yolo/actions/workflows/lint.yml)

A Docker sandbox for running Claude Code with `--dangerously-skip-permissions`
(YOLO mode) safely, so Claude can act on a project without prompting for
every file edit or command.

## Why this exists

YOLO mode skips Claude Code's normal per-action permission prompts. That's
fine for throwaway edits inside a project folder, but risky if Claude can
also touch your host machine, push to your remotes, or use your credentials.
This sandbox removes those risks structurally rather than by relying on
Claude's own restraint:

- Only the mounted project folder (`/workspace`) is writable project data.
- Git works locally, but **`push` is disabled**. A wrapper shadows the real
  `git` binary and blocks `push` (and its plumbing equivalent `send-pack`) to
  any remote, however invoked — Claude can branch, stage, commit, and read
  history against any repo under `/workspace`, but can't send refs anywhere.
- No host git config, credentials, or SSH keys are copied in, so even an
  unblocked push would have nothing to authenticate with against a private
  remote.
- Nothing outside the container is reachable.

Because of this, it's safe to let Claude run unattended with permissions
skipped — the worst it can do is make a mess of (or bad commits in) the
mounted folder, and since nothing was ever pushed, that's always recoverable
by resetting to a point before the session, from the host side if needed.

## Requirements

- Docker
- A working `claude` CLI login (you'll authenticate once inside the sandbox;
  see [Login persistence](#login-persistence-and-config-from-your-host)
  below for how that survives across runs)

## Installation

Symlink the `claude-yolo` script onto your `PATH`, e.g.:

```sh
ln -s /path/to/this/repo/claude-yolo ~/.local/bin/claude-yolo
```

The script resolves its own symlink, so it finds the Dockerfile regardless
of where it's called from.

## Usage

```
claude-yolo [--help] [<workspace-path> | --workspace <path>] [--ports <base>] [--secrets] [subcommand] [-- <args for claude>]
```

Run `claude-yolo --help` for the full usage at any time.

| Subcommand | Behaviour |
|---|---|
| *(none)* | Same as `yolo`. |
| `yolo [-- args...]` | Build the image if it doesn't exist yet, then run `claude --dangerously-skip-permissions [args...]` inside it. |
| `run [-- args...]` | Same, but launches plain `claude [args...]` — normal permission prompts apply. Useful when you want the sandbox's tooling/isolation without skipping permissions. |
| `rebuild` | Force a fresh `docker build`. Doesn't start a container. Always reinstalls the latest Claude Code and pulls the newest base image (any other build also picks up a new Claude Code release, because the Dockerfile checks npm's latest version first); earlier layers (apt packages, Serena) stay cached. Run this after editing the `Dockerfile`, or to pick up newer floating package versions (e.g. a .NET SDK patch) — `run`/`yolo` reuse an existing image and never rebuild automatically. |
| `nuke` | Removes the built image **and** the `claude-yolo-home` volume (your persisted login), after confirmation. This is the only thing that clears a saved login. |

Arguments meant for `claude` itself (for `run`/`yolo` modes) must come after
a literal `--`, so they're never mistaken for a workspace path or
subcommand:

```sh
claude-yolo -- "fix the failing test in Foo.cs"
claude-yolo run -- "review this PR"
claude-yolo run -- --model opus -p "one-shot query"
```

### Choosing the workspace folder

By default, the folder mounted as `/workspace` is this script's own parent
directory. Point it at a different project with a bare path argument, or
the equivalent explicit `--workspace` flag — either must come *before* the
subcommand:

```sh
claude-yolo ~/code/some-other-project yolo
claude-yolo --workspace ~/code/some-other-project yolo
```

A directory named exactly `run`, `yolo`, `rebuild`, or `nuke` needs an
explicit form like `./run` to be used as a workspace path, since those four
words are always read as subcommands first.

No rebuild is needed — this is just a different `docker run -v` argument
each time. You can run multiple `claude-yolo` invocations concurrently
against different workspace paths; each gets its own container and
`/workspace`, while all of them share the same persisted login (see below).

### Reaching a test app from outside (`--ports`)

Nothing is published by default. To run a web app, API or Aspire dashboard
inside the sandbox and open it from your browser:

```sh
claude-yolo --ports 5100          # 5100-5119 -> http://localhost:<port>
claude-yolo ~/code/proj --ports 5100 yolo
```

This publishes 20 ports, `<base>` to `<base>+19`, bound to the host's
`127.0.0.1` only (not your LAN), mapped to the same numbers inside the
container, so URLs printed in the container work unchanged on your host. Use a
different base per concurrent instance (`5100`, `5200`, ...). Base must be
1024-65516; it must come after any workspace path and before the subcommand.

Inside the container, `entrypoint.sh` sets the Aspire env vars
(`ASPIRE_ALLOW_UNSECURED_TRANSPORT`, OTLP and resource-service endpoints) and
appends a port plan to Claude's `CLAUDE.md` telling it which port each kind of
endpoint belongs on (`<base>` main app, `+1` second app, `+2` Aspire dashboard,
`+3`/`+4` Aspire OTLP/resource service, `+5`.. others) and to bind `0.0.0.0` over
plain HTTP. The port mapping is enforced by Docker; *which port an app uses* is
Claude following those instructions, not something the container can force.

### Running apps with your .NET user secrets (`--secrets`)

Nothing is shared by default. To let apps in the container read the user
secrets they have on your machine:

```sh
claude-yolo --secrets
claude-yolo ~/code/proj --ports 5100 --secrets yolo   # either order
```

`claude-yolo` scans the workspace and mounts, read-only at the same path in the
container, only the folders from `~/.microsoft/usersecrets` (macOS and Linux
hosts) that the workspace refers to. It looks for:

- `<UserSecretsId>` in `*.csproj`, `*.fsproj`, `*.vbproj`, `*.props` and
  `*.targets` files;
- ids written in code: `AddUserSecrets("id")` and constants such as
  `private const string SiteUserSecretsId = "..."`;
- any GUID-shaped string in `*.cs`, `*.fs`, `*.vb`, `*.razor`, `*.cshtml` and
  the project files above. This is what finds an id kept in a constant and
  passed by name, as in `AddUserSecrets(SiteUserSecretsId)`.

`.git`, `node_modules`, `bin` and `obj` are skipped. A candidate is only used if
a folder of that name exists on your machine, so a stray GUID in source mounts
nothing. Start in a folder that holds several projects and the secrets of all of
them are shared; secrets for projects outside it are not. An id that is built at
run time, split over lines or kept only in another file type (`.md`, `.json`) is
not found. Read-only means `dotnet user-secrets set` fails inside the container.

**Anything running in the container can read these files, including Claude,
which has no permission prompts in `yolo` mode and can reach the network.** Two
guardrails are added, and both are advice rather than a block: a rule in the
container's `CLAUDE.md` telling Claude never to read, print or send them, and a
`Read(//home/node/.microsoft/usersecrets/**)` deny rule in its `settings.json`,
which Claude Code applies on a best-effort basis to its Grep and Glob tools and
to shell commands it recognises, such as `cat`. A shell command written another
way, or a script, can still read the files, because Claude and your app run as
the same user. In a container started with `--secrets` in `yolo` mode, Claude could not read the secret values, so the deny rule is enforced there. Share secrets only for projects you are comfortable with that.

Values that point at `localhost` (a database, an emulator) need overriding
inside the container to `host.docker.internal`, preferably with environment
variables such as `ConnectionStrings__Cosmos=...`; see the `host-services` skill.

## Login persistence and config from your host

Every `claude-yolo` invocation starts a fresh, disposable container
(`docker run --rm`) — nothing about the *container* itself is long-lived.
Two separate mechanisms make it still feel like a continuous setup:

### 1. Login and session state (`claude-yolo-home` volume)

`/home/node` inside the container is backed by a named Docker volume,
`claude-yolo-home`, that persists across every run. This is where Claude
Code keeps things like:

- your login credentials
- session/conversation history
- project trust decisions (has this folder been approved?)
- shell snapshots, todos

Because it's a volume rather than part of the disposable container, you log
in once and stay logged in across every future `claude-yolo` run — until you
explicitly run `claude-yolo nuke`, which is the only thing that removes it.

### 2. Your global Claude Code config, from the host

If you have a `~/.claude` folder on your host machine (settings, agents,
skills, plugins, custom commands, `CLAUDE.md`, etc.), it's mounted **read-only**
into the container at `/home/node/.claude-host`. On every container start,
before Claude launches, `entrypoint.sh` copies just the known config items
out of that mount into the container's writable `/home/node/.claude`:

```
CLAUDE.md, settings.json, settings.local.json, keybindings.json,
statusline-command.sh, statusline-command.ps1,
agents/, commands/, skills/, plugins/, rules/, workflows/
```

Directory items (`agents/`, `skills/`, `plugins/`, etc.) are **merged** —
your host's copy overlays what's already there, so anything you installed
from *inside* a running container (e.g. `claude plugin install`, or a skill
dropped straight into `~/.claude/skills`) still survives to the next
container, even if it isn't on your host. File items (`settings.json`, etc.)
are fully replaced from your host's copy each time.

Nothing else under `/home/node/.claude` is touched by this sync — that's
what lets your login/session state (mechanism 1, above) live at the same
path without being wiped by it. The mount is read-only, so nothing Claude
does inside the sandbox can ever modify your actual host `~/.claude` folder;
edit it on the host and the change shows up on the *next* container start,
no rebuild required.

If your host has no `~/.claude` folder at all, none of this applies — the
sandbox just starts with no plugins/settings/agents/skills sourced from a
host, and no config-sync step runs. A build-time-baked fallback (see
[Built-in tooling](#built-in-tooling) below) still provides `opsx`
commands/skills and the `frontend-design` skill in that case.

### 3. YOLO mode's confirmation dialog is pre-accepted

Claude Code normally asks you to confirm a "Bypass Permissions mode" warning
the first time you run with `--dangerously-skip-permissions`, and remembers
your answer in `settings.json`. Since step 2 above replaces `settings.json`
from your host's copy on every start (and your host's own Claude Code
config has no reason to have accepted *this sandbox's* dialog), that
acceptance would otherwise be silently wiped every single run. `entrypoint.sh`
forces it back on after the sync, so `claude-yolo yolo` never makes you
click through that dialog again — this happens unconditionally, so it's true
even for a fresh container with no host `~/.claude` at all.

## Built-in tooling

Baked into the image, on top of a pinned version of Claude Code itself:

- **OpenSpec CLI** (`openspec`) — globally installed, so `openspec init`
  works in any mounted project, independent of anything baked into
  `~/.claude`.
- **`opsx:*` commands and `openspec-*` skills** — baked as a fallback under
  `/opt/openspec-baked`, backfilled into `~/.claude` on every start *only
  for names your host's own `~/.claude` doesn't already provide*. If your
  host has an unrelated `~/.claude` folder that lacks these, you still get
  them; if your host's `~/.claude` has its own version, that wins.
- **`frontend-design` skill** — from `/opt/skills`; replaces older copies on each
  start unless your host has a skill of the same name.
- **`modern-web-guidance` skill and command** — the latest npm release, run
  with usage telemetry off.
- **Status line** — `statusline-command.sh`, baked under `/opt/statusline`.
  On every start it is installed into `~/.claude` and `statusLine` is set in
  the container's `settings.json` to run it. Your host's `statusLine` setting
  and `statusline-command.sh` are deliberately ignored (they usually point at
  host-only paths); everything else in your host `settings.json` still
  syncs. Needs a Nerd Font in your terminal for its icons.
- **Python 3 + `uv`/`uvx`** — a general-purpose Python tool runner, available
  at runtime for any plugin or script that wants it.
- **`serena`, pre-installed at build time** — the `serena` plugin (if your
  host's `~/.claude` has it configured) normally launches its MCP server via
  `uvx --from git+https://github.com/oraios/serena serena start-mcp-server`,
  which would otherwise re-fetch and resolve the package from GitHub on every
  single container start. A throwaway build stage with a real `git` (a public
  repo, so no SSH/credentials needed) installs serena once at image build time
  into `/opt/serena-tool` instead; `entrypoint.sh` rewrites serena's plugin
  config on every start to call that pre-installed binary directly rather than
  its default `git+` invocation. One consequence: serena's version is pinned
  to whatever was fetched at the last `claude-yolo rebuild`, rather than
  always tracking the latest commit.
- **.NET SDKs 8, 9, 10 and 11**, plus `dotnet-stryker`
  (mutation testing) as a global `dotnet` tool — usable by the unprivileged
  `node` user the container runs as.
- **Go** (latest stable at build time), with `gopls`, `dlv`, `golangci-lint` and `gremlins`
  (mutation testing).
- **Python tools** — `pip`, `venv`, `ruff` and `mutmut` (mutation testing), alongside
  `python3` and `uv`.
- **`build-essential`** — C compiler and `make`, for `go test -race` and
  Python packages built from source.
- **Svelte tools** — `pnpm`, `typescript` and `svelte-language-server` on
  Node 22. Svelte itself is a dependency of each project.
- **Hadolint** (Dockerfile linter) on the `PATH`, pinned via
  `HADOLINT_VERSION` in the Dockerfile.
- **The Aspire CLI** (`aspire`, pinned via `ASPIRE_CLI_VERSION` in the
  Dockerfile) on the `PATH` of every process, so Claude Code can start the
  Aspire MCP server (`aspire agent mcp`). `entrypoint.sh` registers it as a
  user-scope MCP server named `aspire` in `~/.claude.json` on every start, so
  agents can talk to Aspire dashboards running in the container without a
  project `.mcp.json`. `DOTNET_CLI_HOME` points at a writable `/home/node/dn`.
  `aspire agent init` is not run; it writes project files.
- **`procps`** — `ps`, `pgrep` and `pkill`, for stopping background processes
  such as test servers.
- **`host-services` skill** (from `skills/host-services`, baked into
  `/opt/skills` and copied to `~/.claude/skills` on every start unless your host
  already has one of that name) — tells the agent to reach services on your
  machine, such as the Cosmos DB and Azurite emulators, as
  `host.docker.internal` rather than `localhost`, and how to probe a host port.
  Your containers must publish their ports.
- **`stryker-mutation-test` and `test-integrity-sweep` skills** — baked from
  `skills/`. Like every skill in `/opt/skills`, they replace older copies on each
  start unless your host has a skill of the same name.
- **Microsoft SQL skills** — the image bakes the `microsoft/microsoft-sql` skill
  set (about 115 skills, installed with `npx skills add microsoft/microsoft-sql`)
  into `/opt/sql-skills`. They are deliberately not in `~/.claude/skills`, so
  they cost no tokens in a normal session. Only one router skill,
  `microsoft-sql`, is copied into `~/.claude/skills`. It tells Claude to run
  `grep -i <keyword> /opt/sql-skills/INDEX.tsv` and then read only the
  matching `SKILL.md`. A build re-installs the skills when the Microsoft repo
  has a new commit. The install runs with `DO_NOT_TRACK=1`, so the skills tool
  sends no usage data.
- **A writable npm global prefix** — `npm install -g` works at runtime as
  the `node` user, not just during the image build.
- **Token-saving sub-agents.** Delegating to sub-agents should save tokens,
  not burn them. Five things do that:
  - Three agents in `agents/`:
    - `chunk-builder` builds one behaviour, with the files it needs, using TDD.
    - `chunk-reviewer` reviews one file or diff and cannot edit anything.
    - `command-runner` runs a build or test command and returns a few lines
      instead of the log.

    All three run on Haiku, cannot spawn agents, and reply in at most 5
    lines or 10 one-line findings.
  - The rule file `rules/agent-delegation.md` (under 4,000 bytes, loaded in
    every session). It tells the main thread when to delegate and when to
    do the work itself, how small a chunk should be, and to brief agents
    with facts it has extracted, never "read the docs". Models are Haiku by
    default and Sonnet only to step up, never Opus. It also says when
    `/clear` is safe.
  - The hook script `hooks/delegation-guard.sh`, registered on every start
    in the container's own settings. It denies `general-purpose` agents
    for building, testing or mutation work, reminds the main thread to use
    `command-runner` for direct test runs, and warns when the main context
    passes 120k tokens (again every 40k). Sub-agent calls are not nudged.

  These files are baked into `/opt/agents` and `/opt/rules` and copied to
  `~/.claude/agents` and `~/.claude/rules` on every start, replacing older
  copies, so edits take effect after a rebuild. A file of the same name in
  your host's `~/.claude/agents` or `~/.claude/rules` wins.
  - context-mode, if you have that plugin, normally adds its own
    instructions to every sub-agent's brief. The container's copy has that one
    hook removed on every start; its other hooks, and your host's copy, are
    left alone.
  - `CLAUDE_CODE_SUBAGENT_MODEL=haiku`: any sub-agent spawned without a
    model runs on Haiku. A per-call `model` still overrides it.
  - `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE=25`: the main thread compacts at about
    a quarter of its context window, so its context doesn't grow to
    hundreds of thousands of tokens that every turn has to re-read.

  Both are image `ENV` defaults, so `docker run -e` or an `env` entry in
  your `settings.json` can override them.

## What this sandbox does *not* protect against

- **Arbitrary damage inside `/workspace`.** Claude can edit, delete, or commit
  over any file in the mounted project — commits made inside the container are
  real and local. The mitigation is still git, ultimately on the host: since
  push is disabled inside the sandbox, recovering from an unwanted change means
  resetting to a commit from before the session (or from the host's own
  clone/copy) rather than reverting a push.
- **Someone locating and calling the real git binary directly.** The push
  block is a wrapper around `git` on `PATH`, not a kernel- or network-level
  restriction — it stops normal use from pushing, not a deliberate attempt to
  bypass it from inside the container.
- **A host with no `~/.claude`.** You get zero plugins configured (no
  `serena`, `context7`, etc.) beyond the `opsx`/`frontend-design` fallback —
  there's nothing to source them from.
- **npm permission issues in mounted projects.** The npm fix here only
  covers npm's own global install location; it doesn't address
  host-UID-vs-container-UID mismatches for files under `/workspace` itself.

## opencode-yolo (local model server)

`opencode-yolo` is a sibling script built from this same `Dockerfile` that
launches [`opencode`](https://opencode.ai) instead of Claude Code, wired up
to a local OpenAI-compatible model server (for example, an MLX server)
instead of a hosted provider. It shares the sandbox's isolation model
(`/workspace`-only writes, blocked `git push`, no host credentials) but
builds its own `opencode-yolo` image tag and uses its own
`opencode-yolo-home` volume — rebuilding or nuking one script never touches
the other's image or volume.

### Requirements

- Docker
- An OpenAI-compatible model server already running and reachable from the
  host at `http://localhost:8000` (e.g. `mlx_lm.server`). No login or API
  key is needed — the sandbox assumes an unauthenticated local server.

### Installation

```sh
ln -s /path/to/this/repo/opencode-yolo ~/.local/bin/opencode-yolo
```

### Usage

```
opencode-yolo [--workspace <path>] [subcommand] [args...]
```

| Subcommand | Behaviour |
|---|---|
| *(none)* | Same as `yolo`. |
| `yolo [args...]` | Build the image if it doesn't exist yet, then run `opencode --auto [args...]` inside it — opencode's auto-approve mode. |
| `run [args...]` | Same, but launches plain `opencode [args...]` — normal interactive approval prompts apply. |
| `rebuild` | Force a fresh `docker build` of the `opencode-yolo` tag. Doesn't start a container, and doesn't affect `claude-yolo`'s image. |
| `nuke` | Removes the `opencode-yolo` image **and** the `opencode-yolo-home` volume, after confirmation. Doesn't touch `claude-yolo`'s image or volume. |

`--workspace` works the same way as in `claude-yolo` (see above).

### Picking a model: automatic, from whatever the server has loaded

On every container start, `opencode-entrypoint.sh` queries the model
server's `GET /v1/models` endpoint and configures `opencode` to use whatever
model it reports as the default — there's nothing to type or configure by
hand. If the server isn't running yet, the sandbox still starts; a warning
is printed, and opencode starts with no default model configured until you
start the server and launch a fresh container.

By default the server is expected at `http://localhost:8000` on the host
(reached from inside the container via `host.docker.internal`, which
`opencode-yolo` maps explicitly so this also works on plain Linux Docker
Engine, not just Docker Desktop). Point it at a different address with
`MLX_BASE_URL`:

```sh
MLX_BASE_URL=http://localhost:9000 opencode-yolo
```

## Related

See `openspec/` in this repo for the change history behind this sandbox's
design decisions (why the host-config mount works the way it does, why the
`builder` stage was removed, etc.) — most recently
`openspec/changes/fix-sandbox-npm-serena-host-claude/`.
