## Why

Projects in Go, Svelte and Python are worked on in the sandbox, which has no Go toolchain, no Python package or lint tools, and no Svelte editor support.

## What Changes

- Go: latest stable toolchain, `gopls` (language server), `dlv` (debugger), `golangci-lint` (linter), `gremlins` (mutation testing).
- Python: `pip`, `venv` and `ruff` (linter and formatter), `mutmut` (mutation testing), alongside the existing `python3` and `uv`.
- Svelte: `pnpm`, `typescript` and `svelte-language-server`, alongside the existing Node 22.
- C compiler: `build-essential`, for `go test -race` and Python packages built from source.

## Capabilities

### New Capabilities
- `sandbox/language-tools`: new. Go, Svelte and Python tools are available.

## Impact

`Dockerfile`, `test/dockerfile.test.sh`, `README.md`. A larger image; needs a rebuild.
