## Purpose

Provides .NET SDKs inside the sandbox image so mounted .NET projects can be built, tested, and run without leaving the container.

## Requirements

### Requirement: Multiple .NET SDK versions available
The sandbox image SHALL provide the generally available .NET SDK for major versions 8, 9, 10, and 11, each independently usable via `dotnet build`/`run`/`test` against its matching target framework moniker. Each SHALL float to the latest patch of its channel on every rebuild.

#### Scenario: .NET 8 SDK present
- **WHEN** `dotnet --list-sdks` is run inside the container
- **THEN** an 8.x SDK entry SHALL be listed

#### Scenario: .NET 9 SDK present
- **WHEN** `dotnet --list-sdks` is run inside the container
- **THEN** a 9.x SDK entry SHALL be listed

#### Scenario: .NET 10 SDK present
- **WHEN** `dotnet --list-sdks` is run inside the container
- **THEN** a 10.x SDK entry SHALL be listed

#### Scenario: .NET 11 GA SDK present
- **WHEN** `dotnet --list-sdks` is run inside the container
- **THEN** an 11.x SDK entry without a preview or release candidate suffix SHALL be listed

#### Scenario: Image does not install previews
- **WHEN** the Dockerfile is inspected
- **THEN** no `dotnet-install` call uses `--quality preview`

### Requirement: .NET tooling runs as the unprivileged sandbox user
The .NET SDKs SHALL be usable by the non-root `node` user the container runs as, without requiring elevated privileges or additional permission grants.

#### Scenario: Build as the node user
- **WHEN** a mounted .NET project is built with `dotnet build` while running as the `node` user
- **THEN** the build SHALL succeed without permission errors

### Requirement: Mutation testing tool available
The sandbox image SHALL provide `dotnet-stryker` as a global `dotnet` tool, invokable as `dotnet stryker` against any mounted .NET project.

#### Scenario: Stryker command available
- **WHEN** `dotnet stryker --help` is run inside the container
- **THEN** it SHALL print Stryker's usage text rather than failing with an unknown-command error
- **AND** `dotnet tool list -g` SHALL list `dotnet-stryker` among the installed global tools

### Requirement: Stryker runs as the unprivileged sandbox user
`dotnet-stryker` SHALL be usable by the non-root `node` user the container runs as, without requiring elevated privileges or additional permission grants.

#### Scenario: Run Stryker as the node user
- **WHEN** `dotnet stryker` is run against a mounted .NET project while running as the `node` user
- **THEN** it SHALL start a mutation test run without permission errors
