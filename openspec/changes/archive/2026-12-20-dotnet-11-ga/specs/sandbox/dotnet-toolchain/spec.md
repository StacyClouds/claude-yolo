## REMOVED Requirements

### Requirement: Latest .NET 11 preview available
**Reason**: .NET 11 is generally available.
**Migration**: Replaced by "Multiple .NET SDK versions available", which now includes 11.

## MODIFIED Requirements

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
