#!/bin/sh
# Syncs specific config items from the read-only host ~/.claude mount (see
# claude-yolo script) into the writable /home/node/.claude on every
# container start, WITHOUT touching anything else there. Directory items
# are merged (host overlaid on top of local, host wins conflicts); file
# items are fully replaced from the host's copy when it has one — see the
# DIR_ITEMS/FILE_ITEMS split below for why.
#
# /home/node is the claude-yolo-home named volume: it persists across
# container runs so Claude's login/session state survives a container
# being closed and only goes away on `claude-yolo nuke`. Directly mounting
# the whole host ~/.claude read-only over /home/node/.claude (the old
# approach) shadowed that entire path, so Claude could never write its own
# .credentials.json there and login was lost on every run. Copying in only
# the known host-config items, and leaving everything else (credentials,
# sessions, project trust decisions, todos, shell snapshots, etc.) alone,
# keeps the "sandbox uses the host's settings/agents/skills/plugins"
# behavior while letting Claude's own runtime state persist normally.
#
# Also, unconditionally on every start (host mount or not): pre-accepts
# workspace trust for /workspace in ~/.claude.json, and backfills the
# Anthropic "frontend-design" skill from the image if nothing else already
# provided one under that name.
set -eu

HOST_CLAUDE="${CLAUDE_YOLO_HOST_CLAUDE:-/home/node/.claude-host}"
LOCAL_CLAUDE="${CLAUDE_YOLO_LOCAL_CLAUDE:-/home/node/.claude}"
CLAUDE_JSON="${CLAUDE_YOLO_CLAUDE_JSON:-/home/node/.claude.json}"
BAKED_SKILLS="${CLAUDE_YOLO_BAKED_SKILLS:-/opt/skills}"
BAKED_AGENTS="${CLAUDE_YOLO_BAKED_AGENTS:-/opt/agents}"
BAKED_RULES="${CLAUDE_YOLO_BAKED_RULES:-/opt/rules}"
BAKED_HOOKS="${CLAUDE_YOLO_BAKED_HOOKS:-/opt/hooks}"
BAKED_STATUSLINE="${CLAUDE_YOLO_BAKED_STATUSLINE:-/opt/statusline}"
OPENSPEC_BAKED="${CLAUDE_YOLO_OPENSPEC_BAKED:-/opt/openspec-baked}"

# /home/node/dn is DOTNET_CLI_HOME (see Dockerfile); recreate it in case the
# claude-yolo-home volume predates it.
mkdir -p "${DOTNET_CLI_HOME:-/home/node/dn}"

# Pre-accept the "do you trust the files in this folder?" dialog for the
# project mount. /workspace is always the in-container mount point (see the
# claude-yolo script's `docker run -v ... :/workspace`), so this one fixed
# key is all that's ever needed, regardless of which host path is mounted
# there. Runs on every start (not just first-ever) since a fresh/nuked
# claude-yolo-home volume has no ~/.claude.json yet to remember it in.
[ -f "$CLAUDE_JSON" ] || echo '{}' > "$CLAUDE_JSON"
jq '.projects["/workspace"].hasTrustDialogAccepted = true' "$CLAUDE_JSON" > "$CLAUDE_JSON.tmp"
mv "$CLAUDE_JSON.tmp" "$CLAUDE_JSON"

# Directory-shaped items are merged (host copy overlaid on top of what's
# already local), not mirrored. Deleting each one before copying the host's
# version in — the old behavior — exactly mirrored the host, but it also
# destroyed anything installed *inside* the running container (e.g. `claude
# plugin install`, or a skill dropped straight into ~/.claude/skills) that
# wasn't also present on the host. Since claude-yolo runs `docker run --rm`,
# every invocation is a fresh container, so that wipe ran on every single
# restart — a runtime-installed skill/plugin never survived long enough to
# be picked up by the next session. Overlaying instead of replacing means
# the host still wins on same-named conflicts, but container-only installs
# persist on the claude-yolo-home volume across restarts, same as Claude's
# own login/session state does.
#
# File-shaped items are still a full replace-from-host, unchanged: merging
# a single file (as opposed to a directory of independently named entries)
# isn't structurally meaningful here. One known gap this leaves: `claude
# plugin install` also flips an `enabledPlugins` key in settings.json, and
# that flag itself still resets to match the host's settings.json on
# restart even though the plugin's own files (now handled by the merge
# below) persist — add the plugin to the host's own settings.json if you
# want it to stay enabled by default too.
DIR_ITEMS="agents commands skills plugins rules workflows hooks"
FILE_ITEMS="CLAUDE.md settings.json settings.local.json keybindings.json"

if [ -d "$HOST_CLAUDE" ]; then
    mkdir -p "$LOCAL_CLAUDE"

    # -f: some host items (e.g. a git-cloned plugin marketplace's pack
    # files) are read-only. Without it, re-copying the same file on a later
    # start fails outright — cp can't open an existing read-only
    # destination for writing, even as the owning user — instead of just
    # unlinking and recreating it.
    for item in $DIR_ITEMS; do
        if [ -d "$HOST_CLAUDE/$item" ]; then
            mkdir -p "$LOCAL_CLAUDE/$item"

            # A host item can be a git clone (e.g. a plugin marketplace under
            # plugins/marketplaces/*), and git sometimes leaves .git/objects
            # directories themselves read-only, not just the pack files in
            # them. cp -a preserves that onto the local copy, and -f below
            # only rescues a read-only *file* (it unlinks and retries) — it
            # can't rescue a read-only *directory*, since removing a file
            # needs write permission on its parent dir, not the file itself.
            # Force it writable first; node owns these paths (it created
            # them), so chmod on its own files works regardless of their
            # current mode.
            chmod -R u+w "$LOCAL_CLAUDE/$item" 2>/dev/null || true

            cp -af "$HOST_CLAUDE/$item/." "$LOCAL_CLAUDE/$item/"
        fi
    done

    for item in $FILE_ITEMS; do
        if [ -e "$HOST_CLAUDE/$item" ]; then
            cp -af "$HOST_CLAUDE/$item" "$LOCAL_CLAUDE/$item"
        fi
    done

    # The host's settings may set permissions.blockReadsOutsideWorkingDirectories,
    # which forces a read-permission prompt outside the working directory even
    # under `claude --dangerously-skip-permissions` (Claude Code 2.1.257+) —
    # defeating the whole point of this sandbox, whose isolation already comes
    # from the container boundary, not from that setting. Force it off in both
    # settings files inside the container only; the host's own settings.json
    # (and its own Claude sessions) are untouched.
    for f in settings.json settings.local.json; do
        path="$LOCAL_CLAUDE/$f"
        if [ -f "$path" ]; then
            jq 'if .permissions and (.permissions | has("blockReadsOutsideWorkingDirectories")) then .permissions.blockReadsOutsideWorkingDirectories = false else . end' \
                "$path" > "$path.tmp"
            mv "$path.tmp" "$path"
        fi
    done

    # Hook commands in the host's settings carry host paths such as
    # /Users/<name>/.claude/hooks/..., which don't exist here. Point them at
    # the container's copy.
    for f in settings.json settings.local.json; do
        path="$LOCAL_CLAUDE/$f"
        if [ -f "$path" ]; then
            jq --arg dir "$LOCAL_CLAUDE/" \
                'if .hooks then .hooks |= walk(if type == "string" then gsub("(/Users|/home)/[^/\"]+/\\.claude/"; $dir) else . end) else . end' \
                "$path" > "$path.tmp"
            mv "$path.tmp" "$path"
        fi
    done
fi

# Status line script: always the one baked into the image. The host's own
# statusline-command.sh is deliberately not synced (see FILE_ITEMS): host
# scripts typically assume host paths and tools, and the host's statusLine
# setting usually points at a host-only path like /Users/<name>/.claude/...,
# which would fail silently here. Replaces any copy left on the
# claude-yolo-home volume so a rebuilt image's newer default reaches an
# existing volume.
if [ -f "$BAKED_STATUSLINE/statusline-command.sh" ]; then
    mkdir -p "$LOCAL_CLAUDE"
    cp -f "$BAKED_STATUSLINE/statusline-command.sh" "$LOCAL_CLAUDE/statusline-command.sh"
fi

# Force-accept the "Bypass Permissions mode" confirmation dialog. Claude Code
# persists your acceptance of it as skipDangerousModePermissionPrompt in the
# global user settings.json — normally a one-time flag set the first time you
# click "Accept" in the TUI. But the host-config sync above fully replaces
# settings.json with the host's own copy (which doesn't have this sandbox-only
# flag) on every start, silently wiping any acceptance recorded during a
# previous container's life, so the dialog came back every single run. Forcing
# it back on here — unconditionally, even with no host mount, so a first-ever
# container also skips it — makes `claude-yolo yolo` actually mean YOLO by
# default, consistent with the sandbox's isolation already coming from the
# container boundary rather than from Claude's own confirmation prompts.
mkdir -p "$LOCAL_CLAUDE"
[ -f "$LOCAL_CLAUDE/settings.json" ] || echo '{}' > "$LOCAL_CLAUDE/settings.json"
jq '.skipDangerousModePermissionPrompt = true' "$LOCAL_CLAUDE/settings.json" > "$LOCAL_CLAUDE/settings.json.tmp"
mv "$LOCAL_CLAUDE/settings.json.tmp" "$LOCAL_CLAUDE/settings.json"

# Status line setting: always the container's, overriding any statusLine
# synced from the host's settings.json. Runs after the host sync for that
# reason, and so a container with no host mount still gets one.
jq '.statusLine = {type: "command", command: "bash ~/.claude/statusline-command.sh", padding: 0}' \
    "$LOCAL_CLAUDE/settings.json" > "$LOCAL_CLAUDE/settings.json.tmp"
mv "$LOCAL_CLAUDE/settings.json.tmp" "$LOCAL_CLAUDE/settings.json"

# context-mode hooks the Agent tool only to append its own instructions to
# every sub-agent's brief, and has no setting to turn that off. Drop that one
# entry from the container's copies; its other hooks stay. Its repair and
# upgrade steps can put it back, so this runs on every start.
find "$LOCAL_CLAUDE/plugins" -path '*context-mode*/hooks/hooks.json' 2>/dev/null | while IFS= read -r f; do
    if jq -e 'any(.hooks.PreToolUse[]?; .matcher == "Agent")' "$f" >/dev/null 2>&1; then
        jq '.hooks.PreToolUse |= map(select(.matcher != "Agent"))' "$f" > "$f.tmp"
        mv "$f.tmp" "$f"
    fi
done

# Back the delegation rules with hooks (openspec/changes/enforce-delegation-hooks):
# deny general-purpose agents for building work, nudge direct test runs, warn
# when the main context grows large. Registered in the container's own
# settings.json on every start, after the host sync that would drop them; any
# earlier registration of ours is replaced, other hooks are kept.
if [ -f "$BAKED_HOOKS/delegation-guard.sh" ]; then
    jq --arg g "sh $BAKED_HOOKS/delegation-guard.sh" '
        def ours: .command | tostring | contains("delegation-guard.sh");
        def drop($e): .hooks[$e] = [
            (.hooks[$e] // [])[]
            | .hooks = [(.hooks // [])[] | select(ours | not)]
            | select(.hooks | length > 0)
        ];
        drop("PreToolUse") | drop("PostToolUse")
        | .hooks.PreToolUse += [
            {matcher: "Agent", hooks: [{type: "command", command: ($g + " agent")}]},
            {matcher: "Bash", hooks: [{type: "command", command: ($g + " bash")}]}]
        | .hooks.PostToolUse += [
            {matcher: "*", hooks: [{type: "command", command: ($g + " context")}]}]' \
        "$LOCAL_CLAUDE/settings.json" > "$LOCAL_CLAUDE/settings.json.tmp" &&
        mv "$LOCAL_CLAUDE/settings.json.tmp" "$LOCAL_CLAUDE/settings.json"
fi

# The serena plugin's own .mcp.json (synced from the host's ~/.claude above,
# or from a fresh marketplace install inside the container) launches it via
# `uvx --from git+https://github.com/oraios/serena serena start-mcp-server`.
# uv resolves that "git+" spec by shelling out to a real `git` binary, which
# this sandbox deliberately never has (see the Dockerfile) - so left as-is,
# serena's MCP server can never even download, let alone start. The
# Dockerfile's serena-builder stage pre-installs it at build time instead;
# rewrite every copy of serena's .mcp.json still pointing at the git+
# invocation to call that pre-baked binary directly, so no git operation is
# ever attempted at runtime. Only rewrites the exact shape the marketplace
# ships today, so an unrelated or already-patched .mcp.json is left alone.
SERENA_BIN="${CLAUDE_YOLO_SERENA_BIN:-/opt/serena-tool/bin/serena}"
ASPIRE_BIN="${CLAUDE_YOLO_ASPIRE_BIN:-/usr/local/bin/aspire}"
if [ -x "$SERENA_BIN" ]; then
    find "$LOCAL_CLAUDE/plugins" -name ".mcp.json" 2>/dev/null | while IFS= read -r f; do
        if jq -e --arg url "git+https://github.com/oraios/serena" \
            '.serena.command == "uvx" and ((.serena.args // []) | index($url)) != null' \
            "$f" >/dev/null 2>&1
        then
            jq --arg bin "$SERENA_BIN" '.serena.command = $bin | .serena.args = ["start-mcp-server"]' \
                "$f" > "$f.tmp"
            mv "$f.tmp" "$f"
        fi
    done

    # Independently of whether a serena plugin was ever installed (host- or
    # container-side), register serena directly as a user-scope MCP server
    # in ~/.claude.json every start, so it's always available regardless of
    # plugin state or which claude-yolo-home volume is currently mounted.
    # --context ide-assistant: serena's recommended context for CLI coding
    # agents (as opposed to its "desktop-app" default). --project-from-cwd:
    # auto-detects /workspace as the active project via its .git dir, with
    # no per-project serena config required.
    jq --arg bin "$SERENA_BIN" \
        '.mcpServers.serena = {command: $bin, args: ["start-mcp-server", "--context", "ide-assistant", "--project-from-cwd"], env: {}, type: "stdio"}' \
        "$CLAUDE_JSON" > "$CLAUDE_JSON.tmp"
    mv "$CLAUDE_JSON.tmp" "$CLAUDE_JSON"
fi

# Register the Aspire MCP server (`aspire agent mcp`) at user scope every
# start, so agents can query Aspire dashboards running in this container.
# `aspire agent init` is deliberately not used: it writes .mcp.json, skills
# and hooks into the mounted workspace. Independent of the serena block
# above: a missing serena binary must not stop this.
if [ -x "$ASPIRE_BIN" ]; then
    jq --arg bin "$ASPIRE_BIN" \
        '.mcpServers.aspire = {command: $bin, args: ["agent", "mcp"], env: {}, type: "stdio"}' \
        "$CLAUDE_JSON" > "$CLAUDE_JSON.tmp"
    mv "$CLAUDE_JSON.tmp" "$CLAUDE_JSON"
fi

# Backfill baked-in fallback content — the Anthropic "frontend-design"
# skill, and OpenSpec's `opsx:*` commands/openspec-* skills — that the
# host's own ~/.claude (merged above) doesn't already provide by the same
# name. Host content always wins; this only fills gaps left after the
# merge. All of it is baked outside /home/node (see the Dockerfile) so it
# survives being copied in here on every start, rather than being baked
# straight into /home/node/.claude where the persisted claude-yolo-home
# volume would shadow it after the very first run.
backfill() {
    src="$1"
    dst="$2"
    [ -d "$src" ] || return 0
    mkdir -p "$dst"
    for entry in "$src"/*; do
        name="$(basename "$entry")"
        [ -e "$dst/$name" ] || cp -a "$entry" "$dst/$name"
    done
}


# Baked skills, sub-agents and the delegation rule file: unlike backfill, these are
# copied over any earlier copy on every start, so a rebuilt image's edits
# take effect (~/.claude lives on the persistent claude-yolo-home volume).
# A same-named file from the host still wins - checked against the host
# folder, since the local one also holds copies left by older images.
refresh_unless_host() {
    src="$1"
    item="$2"
    [ -d "$src" ] || return 0
    mkdir -p "$LOCAL_CLAUDE/$item"
    for entry in "$src"/*; do
        [ -e "$entry" ] || continue
        name="$(basename "$entry")"
        [ -e "$HOST_CLAUDE/$item/$name" ] && continue
        rm -rf "${LOCAL_CLAUDE:?}/$item/$name"
        cp -a "$entry" "$LOCAL_CLAUDE/$item/$name"
    done
}
refresh_unless_host "$BAKED_SKILLS" skills
refresh_unless_host "$BAKED_AGENTS" agents
refresh_unless_host "$BAKED_RULES" rules
backfill "$OPENSPEC_BAKED/.claude/skills" "$LOCAL_CLAUDE/skills"
backfill "$OPENSPEC_BAKED/.claude/commands" "$LOCAL_CLAUDE/commands"

# Port plan for `claude-yolo --ports <base>`. The claude-yolo script publishes
# <base>..<base>+COUNT-1 on the host's loopback, mapped to the same numbers
# here, and passes the range in via CLAUDE_YOLO_BASE_PORT/_PORT_COUNT. Tell
# Claude (through a marked block appended to the user-level CLAUDE.md) which
# port each kind of endpoint belongs on, so apps it starts are reachable from
# outside. Env vars alone can't do this: launchSettings.json overrides
# ASPNETCORE_URLS, and Aspire proxies services on random ports unless the
# AppHost pins them - hence instructions as well as the Aspire env vars below.
#
# The block is stripped on every start first (CLAUDE.md may live on the
# persisted volume with a stale block, e.g. from an earlier --ports run when
# the host provides no CLAUDE.md to overwrite it), then re-added only if
# ports were requested.
PORT_MARK_BEGIN='<!-- claude-yolo-ports:begin -->'
PORT_MARK_END='<!-- claude-yolo-ports:end -->'
mkdir -p "$LOCAL_CLAUDE"
if [ -f "$LOCAL_CLAUDE/CLAUDE.md" ]; then
    awk -v b="$PORT_MARK_BEGIN" -v e="$PORT_MARK_END" '
        $0 == b { skip = 1; next }
        $0 == e { skip = 0; next }
        !skip
    ' "$LOCAL_CLAUDE/CLAUDE.md" > "$LOCAL_CLAUDE/CLAUDE.md.tmp"
    mv "$LOCAL_CLAUDE/CLAUDE.md.tmp" "$LOCAL_CLAUDE/CLAUDE.md"
fi

if [ -n "${CLAUDE_YOLO_BASE_PORT:-}" ]; then
    PB="$CLAUDE_YOLO_BASE_PORT"
    PE=$((PB + ${CLAUDE_YOLO_PORT_COUNT:-20} - 1))

    # Aspire: plain HTTP on the dashboard is refused unless opted into, and
    # its OTLP/resource-service endpoints default to random ports.
    export ASPIRE_ALLOW_UNSECURED_TRANSPORT=true
    export ASPIRE_DASHBOARD_OTLP_ENDPOINT_URL="http://localhost:$((PB + 3))"
    export ASPIRE_RESOURCE_SERVICE_ENDPOINT_URL="http://localhost:$((PB + 4))"

    {
        echo "$PORT_MARK_BEGIN"
        cat <<PORTPLAN
## Network ports (set by claude-yolo --ports)

This container publishes TCP ports $PB-$PE to the user's machine at
http://localhost:<port> (same port number on both sides). Anything the user
should be able to open in a browser or call from outside MUST listen on one of
these ports, bound to 0.0.0.0 (not localhost/127.0.0.1, which the port mapping
cannot reach). Do not use ports outside this range for anything user-facing.
Use plain HTTP, not HTTPS.

Allocation:
- $PB: main web app / public API
- $((PB + 1)): second web app or API
- $((PB + 2)): Aspire dashboard
- $((PB + 3)): Aspire dashboard OTLP endpoint (env already set)
- $((PB + 4)): Aspire resource service (env already set)
- $((PB + 5))-$PE: any further services, in order

How to apply:
- Plain ASP.NET Core app: dotnet run --no-launch-profile --urls http://0.0.0.0:$PB
  (launchSettings.json otherwise overrides the URL).
- Aspire AppHost: ASPNETCORE_URLS=http://0.0.0.0:$((PB + 2)) dotnet run --no-launch-profile
  (ASPIRE_ALLOW_UNSECURED_TRANSPORT is already set). Aspire assigns services
  random proxy ports by default, so pin every externally-visible service in the
  AppHost, e.g. .WithHttpEndpoint(port: $PB, targetPort: <port the service
  listens on>) or equivalent, using the ports above.
- Blazor, Minimal API, Playwright targets etc.: the same rule, one port each.
- After starting something, tell the user the exact URL, e.g. http://localhost:$PB.
- If you need more ports than $((PE - PB + 1)), say so rather than using others.
PORTPLAN
        echo "$PORT_MARK_END"
    } >> "$LOCAL_CLAUDE/CLAUDE.md"
fi

# Guardrails for `claude-yolo --secrets`, which mounts the workspace's .NET
# user secrets read-only under /home/node/.microsoft/usersecrets. The agent and
# the .NET runtime run as the same user, so nothing here can truly stop the
# agent reading them; these two measures only make it unlikely and visible:
#  - a standing rule in CLAUDE.md, in a marked block like the port plan; and
#  - a Read deny rule in settings.json. Claude Code applies Read rules to Grep,
#    Glob and the file commands it recognises in the shell (cat, head, ...) on
#    a best-effort basis; a Grep(...)/Glob(...) rule would never match, so none
#    is added. A leading // means an absolute path.
# Both are stripped on every start and re-added only when requested, because
# CLAUDE.md and settings.json can live on the persisted volume with a stale
# copy from an earlier --secrets run.
SECRETS_DIR=/home/node/.microsoft/usersecrets
SECRETS_RULE="Read(/$SECRETS_DIR/**)"
SECRETS_MARK_BEGIN='<!-- claude-yolo-secrets:begin -->'
SECRETS_MARK_END='<!-- claude-yolo-secrets:end -->'
if [ -f "$LOCAL_CLAUDE/CLAUDE.md" ]; then
    awk -v b="$SECRETS_MARK_BEGIN" -v e="$SECRETS_MARK_END" '
        $0 == b { skip = 1; next }
        $0 == e { skip = 0; next }
        !skip
    ' "$LOCAL_CLAUDE/CLAUDE.md" > "$LOCAL_CLAUDE/CLAUDE.md.tmp"
    mv "$LOCAL_CLAUDE/CLAUDE.md.tmp" "$LOCAL_CLAUDE/CLAUDE.md"
fi
[ -f "$LOCAL_CLAUDE/settings.json" ] || echo '{}' > "$LOCAL_CLAUDE/settings.json"
jq --arg r "$SECRETS_RULE" \
    'if .permissions.deny then .permissions.deny -= [$r] else . end' \
    "$LOCAL_CLAUDE/settings.json" > "$LOCAL_CLAUDE/settings.json.tmp"
mv "$LOCAL_CLAUDE/settings.json.tmp" "$LOCAL_CLAUDE/settings.json"

if [ -n "${CLAUDE_YOLO_SECRETS:-}" ]; then
    {
        echo "$SECRETS_MARK_BEGIN"
        cat <<SECRETSRULE
## Shared .NET user secrets (set by claude-yolo --secrets)

The user's .NET user secrets for this workspace are mounted read-only at
$SECRETS_DIR so that apps you run can read their configuration. They are for
the .NET runtime only. NEVER read, print, list, copy, summarise, log or send
anything under that folder, and never put a secret value in a file, a commit,
a command line, a message or a tool call. If an app fails because a secret is
missing or wrong, tell the user which key is the problem and stop; do not look
at the value.
SECRETSRULE
        echo "$SECRETS_MARK_END"
    } >> "$LOCAL_CLAUDE/CLAUDE.md"
    jq --arg r "$SECRETS_RULE" \
        '.permissions.deny = ((.permissions.deny // []) | if index($r) then . else . + [$r] end)' \
        "$LOCAL_CLAUDE/settings.json" > "$LOCAL_CLAUDE/settings.json.tmp"
    mv "$LOCAL_CLAUDE/settings.json.tmp" "$LOCAL_CLAUDE/settings.json"
fi

exec tini -- "$@"
