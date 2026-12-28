# sandbox/language-tools Specification

## Purpose
Gives agents and users in the sandbox the Go, Python and Svelte tools, and a C compiler, without installing anything per project.

## Requirements

### Requirement: Go, Svelte and Python tools
The image SHALL provide, on the `node` user's PATH: `go`, `gopls`, `dlv`, `golangci-lint`, `gremlins`; `python3` with `pip` and `venv`, `uv`, `ruff`, `mutmut`; `pnpm`, `tsc`, `svelteserver`. Binaries installed by the user with `go install` SHALL be on the PATH.

#### Scenario: Tools run as the node user
- **WHEN** a container starts from the image
- **THEN** each listed tool runs without further installation

#### Scenario: Go home stays writable
- **WHEN** the `node` user builds or installs a Go module
- **THEN** it succeeds without permission errors

#### Scenario: Mutation testing a Python project
- **WHEN** `mutmut run` is called in a Python project
- **THEN** it runs with that project's dependencies available

### Requirement: C compiler
The image SHALL provide a C compiler and `make`.

#### Scenario: Native code
- **WHEN** `go test -race` runs, or a Python package is built from source
- **THEN** the compiler is available
