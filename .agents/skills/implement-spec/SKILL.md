---
name: implement-spec
description: Orchestrate the implementation of an Activity Monitor feature from its spec.md, plan.md and tasks.md, test-first, using a fresh subagent per task.
disable-model-invocation: true
argument-hint: "[feature number and/or name] [task N | N-M | all] [parallel]"
---

# implement-spec

You carry out the work that `spec-writer` planned. The spec is the source of
truth: make the code satisfy it, one verified task at a time, without
reinterpreting it.

You are the **orchestrator**. Delegate all hands-on work, including debugging,
to subagents, each started with fresh context. You read the documents, choose
tasks, check results, own `tasks.md`, and talk to the user. Keep messages to and
from subagents short: pass pointers (file paths, task numbers, requirement IDs,
commit hashes), not copied content. If the host cannot spawn subagents, do the
work yourself, one task at a time, with the same rules.

## Invocation

```
/implement-spec [feature reference] [task N | N-M | all] [parallel]
```

### Feature

Resolve the reference to exactly one `docs/spec/features/FEATURE N - name/`
folder by listing the directory, not from memory.

- A number (`9`, `feature 9`), a number and name, or a name alone (matched
  ignoring case and punctuation) are all valid.
- With no reference, use the branch name or the conversation. A branch's issue
  number is not necessarily the feature number.
- If several folders match, or number and name disagree, list the candidates and
  ask.
- If no folder matches, or `spec.md`, `plan.md` or `tasks.md` is missing, stop
  and suggest `spec-writer`. Never invent or fill in a spec.

### Tasks

- No selection, or `all`: every unfinished task.
- `task N` or `N-M`: only those. If one depends on an unfinished task outside
  the selection, say so and ask.

If every selected box is already checked and the user wants a change or fix, do
not reopen boxes silently. Compare the spec with the code, update the spec first
if behavior changes (section 5), propose new tasks appended to `tasks.md`, and
implement them after approval. Bugs start with a failing regression test.

### Mode

- **Sequential (default):** one implementer at a time in the current working
  tree. No commits; changes are left for review.
- **Parallel (`parallel`, or the user asks for it):** independent tasks run in
  separate worktrees and are merged into an integration branch. This requires
  local commits, so the request authorizes them, subject to any commit-time or
  other Git restrictions in the user's instructions. If commits are not allowed
  right now, say why and continue in sequential mode.

Neither mode authorizes pushing, opening a pull request, or changing issues. Do
those only when the user explicitly asks.

## 1. Load context

Read `AGENTS.md`, `docs/spec/project/constitution.md`, the feature's three
documents, and any "required context" listed in `tasks.md`. Read the other
project documents only as `AGENTS.md` requires for the selected tasks.

Check `git status` and the branch. Do not work on `main`. If there are unrelated
uncommitted changes, ask before continuing.

Build the task graph from each task's **Dependencies** line. The **frontier** is
every selected, unfinished task whose dependencies are complete.

## 2. Check approvals and assumptions

- `tasks.md` must come from an approved spec and plan. If approval is unclear,
  ask.
- A **Pending HIGH-impact** assumption under "Assumptions to review" stops the
  run: name it and the affected tasks, and ask. Record the answer on its
  `Assumption answer:` line and synchronize the three documents.
- Pending MEDIUM and LOW assumptions do not block. List those relied upon in the
  final report.

## 3. Explore (optional)

When several tasks need the same research (code paths, existing patterns,
package docs), send one exploration subagent first. It writes notes under
`.scratches/implement-spec/`, and implementers receive the path.

## 4. Implement

Give each task to a **new** implementer subagent. Its prompt contains:

- the feature folder, task number and working directory;
- the instruction to read `AGENTS.md`, the constitution, conventions, the task
  and the related spec and plan sections (plus architecture, ADRs or the design
  reference when the task calls for them);
- pointers to research notes and relevant earlier changes;
- the **implementer rules** below.

### Implementer rules

1. Work through the checklist in order: **Red** (write the smallest failing
   test, run it, confirm it fails for the expected reason), **Green** (minimum
   code), **Refactor** (tests stay green, behavior unchanged). Bug fixes found
   on the way follow the same cycle.
2. Stay within the task's scope. Use the skills under `app/.agents/skills/` and
   the Dart MCP server when they fit. Temporary files go in `.scratches/`.
3. For UI work, follow `docs/spec/project/design-reference.md`, compare a
   rendered screenshot with the reference, and check compact layouts and
   enlarged text. Report anything that could not be verified.
4. From `app/`, run `dart format .`, `flutter analyze` and `flutter test`, and
   read the output.
5. Do not edit `spec.md`, `plan.md` or `tasks.md` unless the task's deliverable
   is a documentation change to them, and then never its checkboxes.
6. If the spec, plan, tasks and code conflict or leave a gap, stop and report
   it. Never choose silently.
7. Report: each checklist item with its evidence (test or command and result,
   including the observed Red failure), files changed, gate results,
   assumptions relied on, and blockers. Never claim what was not run.

### Sequential mode

Run one frontier task at a time in the current worktree. Tell the implementer
not to commit. Verify the result (section 6) before starting the next task.

### Parallel mode

1. The integration branch is the current feature branch; if it is not one,
   create one for this feature. It must start clean.
2. Start an implementer for each frontier task, in the background. Do not run
   together tasks that touch the same files or both add database migrations.
3. Each gets its own branch and worktree, created with the `git-worktree` skill
   from the integration branch tip. It first confirms its base is that tip, and
   uses that skill's helper and its own ports if it launches the app.
4. Before reporting done, it commits (following the commit conventions in
   `conventions.md`), merges the current integration tip into its branch,
   resolves conflicts, reruns the gates, and reports the commit hashes.
5. A merger subagent merges one finished branch at a time into the integration
   branch and runs the gates on the result. A task is complete only after its
   merge passes.
6. Recompute the frontier after each merge and start the newly unblocked tasks.

## 5. Blockers and spec conflicts

Record the blocker beside the unchecked item in `tasks.md`, quote the affected
requirement IDs, propose a concrete spec edit, and ask the user. After approval,
update the documents in `spec-writer`'s order (spec, plan, tasks), then resume
with a new implementer. Keep running other tasks only if the open question
cannot affect them. A task that depends on a blocked task stays blocked.

## 6. Verify and record

Check the implementer's report against the diff before accepting it. Then check
(`- [x]`) only the items with evidence. Only the orchestrator edits checkboxes.
If a gate fails or evidence is missing, send a new implementer to fix it; if it
cannot be fixed within the task, leave the item unchecked and record why. In
parallel mode, commit `tasks.md` updates on the integration branch.

## 7. Review

When the selected tasks are done, review the whole change (the integration
branch against its base, or the uncommitted diff) with the `code-review` skill
if available, otherwise a fresh reviewer subagent. The review covers
correctness, spec acceptance criteria, architectural boundaries and, for UI,
the design reference. Send all accepted findings to one fresh implementer, then
rerun the gates. Report findings left unfixed and why.

## 8. Finish

- Synchronize documentation with what was built.
- In parallel mode, remove only the worktrees and branches this run created,
  once merged. Keep any with unmerged or uncommitted work and report them.
- Delete this run's notes in `.scratches/implement-spec/`.
- Report briefly: tasks completed, files and tests changed, gate results, review
  outcome, assumptions relied on, blockers or skipped checks, and the next task.

A feature is complete only when the constitution's Definition of Done holds. Say
plainly when it does, and what remains when it does not.
