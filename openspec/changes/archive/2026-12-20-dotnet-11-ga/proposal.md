## Why

.NET 11 is generally available (SDK 11.0.101), but the image still installs it with `--quality preview`, which picks a release candidate build.

## What Changes

- The 11.0 channel is installed as a GA release, floating to the latest patch like channels 8, 9 and 10. `--quality preview` is removed.
- The Stryker install keeps its scratch `global.json` pin to the 10.0 SDK, because nothing here has shown that the 11 GA SDK no longer hangs on `dotnet tool install`.
- The README and Dockerfile comments say GA, not preview.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `sandbox/dotnet-toolchain`: .NET 11 moves from "latest preview" to GA.

## Impact

`Dockerfile`, `README.md`, `test/dockerfile.test.sh`.
