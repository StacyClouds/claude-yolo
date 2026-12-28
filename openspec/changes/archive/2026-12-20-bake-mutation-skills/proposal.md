## Why

The `stryker-mutation-test` and `test-integrity-sweep` skills exist only on one machine's `claude-yolo-home` volume, so a fresh build does not have them. The Stryker skill also does not say to ask Stryker.NET for its JSON report, and a text report cost two extra runs.

## What Changes

- Both skills move into the repo and are baked into the image.
- The Stryker skill runs Stryker.NET with the JSON reporter and reads the report with `jq`.
- Baked skills replace older copies on every start, so a rebuilt image takes effect. A host skill of the same name still wins.

## Capabilities

### New Capabilities

- `sandbox/mutation-skills`: the two skills are part of the image and stay current.

### Modified Capabilities

None.

## Impact

`skills/`, `Dockerfile`, `entrypoint.sh`, `test/`, `README.md`. A skill of the same name changed by hand on the volume is replaced at the next start.
