---
name: test-integrity-sweep
description: Sweep a diff for tests that were newly skipped, disabled, or deleted instead of fixed, rather than genuinely passing. Use after any multi-file change or sub-agent batch, and before reporting test-related work as complete.
---

# Test Integrity Sweep

A diff can make a test suite look green by disabling the test instead of fixing the bug. This skill checks for that pattern specifically. It is not a general code review — it only looks at test disposition.

## Steps

1. **Determine scope.** Default to the working tree diff (`git diff`, plus staged changes). If the user names a branch, PR, or commit range, diff against that instead. If there's no git repo, ask what to compare against.

2. **Search the diff's added lines only** (not pre-existing code) for skip/disable/delete patterns, matched to whatever language is in play:
   - .NET (xUnit/NUnit/MSTest): `Skip = "..."` on `[Fact]`/`[Theory]`, `[Ignore(...)]`, `[Explicit]`
   - JS/TS (Jest/Mocha/Vitest/Playwright): `.skip(`, `xit(`, `xdescribe(`, `test.skip`, `it.skip`, `describe.skip`
   - Python (pytest): `@pytest.mark.skip`, `@pytest.mark.xfail`
   - JVM (JUnit): `@Disabled`, `@Ignore`
   - Any language: a test method/function body replaced with a no-op, a commented-out assertion, or a loosened assertion (e.g. `Assert.True(true)`, an assertion deleted outright)
   - Whole test files or test methods removed in the diff with no equivalent replacement elsewhere

3. **Distinguish new from pre-existing.** Only flag skips/deletions introduced by this diff (`+` lines in `git diff`, or `git diff --diff-filter=D` for deletions). A test already marked `Skip` before this change isn't your concern here.

4. **For each hit found**, report: file:line, what changed, and why it looks like evasion rather than a fix (e.g. "test was asserting X, diff replaces the assertion with a no-op and adds `[Fact(Skip = \"flaky\")]`"). Don't assume malice — some skips are legitimate (flaky test quarantined with a tracking ticket referenced in the skip reason) — but surface it either way so the user can judge.

5. **If nothing found**, say so plainly in one line. Don't pad a clean result.

6. **Never auto-fix.** This skill only surfaces findings — reverting the skip or writing the missing fix is a separate, explicit step the user asks for afterward.
