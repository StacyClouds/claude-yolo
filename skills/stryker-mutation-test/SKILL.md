---
name: stryker-mutation-test
description: Run mutation testing with the Stryker variant matching the project's language (Stryker.NET for C#/.NET, StrykerJS for JS/TS, stryker4s for Scala), then summarize and triage survived mutants. Use when asked to run mutation testing or validate test suite quality beyond line coverage.
---

# Stryker Mutation Test

Mutation testing checks whether tests actually fail when the code is broken, not just whether lines are executed. This skill runs the right Stryker variant for the project and turns the raw report into an actionable list.

## Steps

1. **Detect the ecosystem** from the project root:
   - `.csproj`/`.sln` present → Stryker.NET (`dotnet-stryker`)
   - `package.json` present → StrykerJS (`@stryker-mutator/core`)
   - `build.sbt` present → stryker4s
   - If more than one is plausible (e.g. a repo with both a .NET backend and a JS frontend), ask which target, or run both scoped separately — don't guess silently.

2. **Check what's already installed before adding anything:**
   - .NET: `dotnet tool list` (local manifest) for `dotnet-stryker`
   - JS/TS: `package.json` devDependencies for `@stryker-mutator/core`
   - If missing, install it the idiomatic way for that ecosystem (`dotnet tool install dotnet-stryker`, or `npm install --save-dev @stryker-mutator/core`) rather than a one-off global install, so it's reproducible for the team.

3. **Respect an existing config** (`stryker-config.json`, `stryker.conf.json`, `.stryker-config.json`, or a `<Stryker>` section in a `.csproj`). Don't overwrite it. Only run `stryker init` if no config exists and the user wants one created.

4. **Run it:**
   - .NET: `dotnet stryker --reporter json` (add `--project <name>` or `--solution-path` to scope a multi-project solution). Never rely on a text report: it lacks the detail needed below.
   - JS/TS: `npx stryker run`
   - Scope to the changed area when the user is iterating on one feature, rather than mutating the whole codebase every time — it's slow.

5. **Parse the JSON report** (`StrykerOutput/<timestamp>/reports/mutation-report.json` for Stryker.NET, `reports/mutation/mutation.json` for StrykerJS; the run prints the path). Use `jq` to extract it — never a Python script, per standing tooling rules.

6. **Summarize, don't dump the raw report:**
   - Overall mutation score
   - Survived mutants: file:line, the mutation applied, and whether it survived because of **no coverage** (a test needs to be written) or **weak assertions** (a test runs but doesn't check the right thing) — these need different fixes
   - Group by file if the list is long; lead with the worst-covered files

7. **This is a quality check, not a substitute for TDD.** It verifies tests already written actually test something — it doesn't replace writing the failing test first. Don't let a mutation-testing pass become an excuse to add tests after the fact for code that should have gone through Red-Green-Green.

8. **Report back concisely**: mutation score, count of survived mutants by category, and the top few worth fixing first. Don't write a new test or touch code unless asked — this skill diagnoses, it doesn't repair.
