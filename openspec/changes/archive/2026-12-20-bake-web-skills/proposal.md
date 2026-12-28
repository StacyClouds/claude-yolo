## Why

`modern-web-guidance` exists only on one machine's `claude-yolo-home` volume, so a fresh build does not have it. `frontend-design` is baked, but its cached layer is not refreshed by a rebuild.

## What Changes

- The image installs the latest `modern-web-guidance` package and its skill.
- The `modern-web-guidance` command runs with usage telemetry off, because the tool otherwise sends search queries to Google.
- A build fetches `frontend-design` again when Anthropic has changed it.

## Capabilities

### New Capabilities

- `sandbox/web-skills`: the web design and web platform skills in the image.

### Modified Capabilities

None.

## Impact

`Dockerfile`, `test/web-skills.test.sh`, `README.md`. Needs network access to the npm registry and GitHub at build time.
