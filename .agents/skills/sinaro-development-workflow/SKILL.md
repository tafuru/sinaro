---
name: sinaro-development-workflow
description: Drive a sinaro feature or bug fix from conversation to a GitHub Issue, from an existing Issue to implementation and tests, or from a working branch to a reviewed pull request.
---

# Sinaro development workflow

Enter at the stage the user requested. Read the relevant Issue, repository guidance and existing decisions first. Reuse completed work and follow the requested endpoint. Use `gh` for GitHub Issues and PRs.

## Shape the Issue

- For an exploratory conversation, inspect the code and existing docs. Use `grilling` when unresolved choices would change behavior, scope or a durable design decision. Bring evidence and suggested answers to the discussion.
- When asked to file the work, reuse an existing Issue if it covers the same outcome. Record the problem, intended behavior and observable acceptance criteria. Put a short implementation note in the Issue if it helps the next session.
- When feasibility depends on evidence, open a research Issue if requested. State what to measure, where to measure it and what decision the result should inform. For example, benchmark first-token latency and memory on the target iPhone before committing to a local model.

## Design and implement

- For changes involving state transitions, saved data, or external contracts, write a design doc when the behavior needs more detail than the Issue can carry. Cover the relevant success, failure, cancellation and recovery paths, and link to the Issue.
- Record a hard-to-reverse architectural decision in an ADR with its context, choice, alternatives and consequences. Follow existing doc locations. If the repository has none, use `docs/design/` and `docs/adr/` as needed.
- Implement on a work branch in small, testable slices. Use `tdd` when behavior can be exercised test-first through a stable interface, such as generation cancellation, retries or conversation persistence. Reuse the agreed test boundaries from the Issue or design. If a test boundary still needs a design decision, settle it during design.
- Check each acceptance criterion using relevant tests, a build, or direct observation. Record the command or procedure, the result, and any simulator, device or live API checks still pending. If findings change the intended behavior, resolve the change and update the Issue or design before claiming completion.

## Review and open the PR

- Self-review the full diff against its intended base. Check acceptance criteria and test evidence, then look for regressions, error-path defects and unrelated edits.
- For changes with significant impact, such as data migration, API key handling, or concurrent cancellation and retry, use a separate Codex review or ask a fresh subagent to review when available and permitted. Give it the Issue, relevant design, exact diff and test results. Ask for actionable findings with impact and reproduction conditions. Assess findings and rerun affected checks after fixes.
- Use `git-commit` for Conventional Commits and respect the repository's Git signing configuration. When asked to submit the work, push the branch and open or update its PR. Include the Issue, applicable docs, and actual verification results. Use `Closes #N` when the PR completes the Issue, or `Refs #N` for partial delivery.
- If significant verification is pending, disclose it and use a draft PR. Report the PR URL and remaining review or verification work. The workflow ends at PR submission.
