# SECTION 1: SPEC

## One-line purpose

Let developers work on several branches at the same time, each with its own
generated files, ports and data, without ever touching the data of the released
application.

## Status

Approved by the user on 2026-12-24, including the reviewed assumptions below and
the revision that limits each checkout to one run at a time. The wait for a locked
database was approved on 2026-12-25.
The behavior was implemented before this approval; see the [plan](plan.md) and
[tasks](tasks.md).

## Users and use cases

- As a developer, I want to open a branch in its own directory so that I can
  work on it without disturbing my other branches.
- As a developer, I want to run several checkouts at the same time so that their
  local ports do not collide.
- As a developer, I want each checkout to keep its own data so that an
  experimental database change cannot affect another branch.
- As a user of the released application, I want development runs to stay away
  from my records so that testing never changes or deletes them.

## Definitions

- **Release run:** the application built for distribution. Every other run,
  including one whose kind cannot be determined, is a **development run**.
- **Main checkout:** the original copy of the repository. A **worktree** is an
  additional copy linked to it.
- **Profile:** the name that decides which data a development run uses.

## Requirements

### Worktrees and ports

1. REQ-DEV-001: A developer MUST be able to create a worktree for a new or
   existing branch, by default next to the main checkout, with its dependencies
   prepared independently.
2. REQ-DEV-002: Creating a worktree MUST NOT modify or remove an existing one,
   and MUST reject an unsafe branch name or a destination that already exists.
3. REQ-DEV-003: The launch helper MUST give the run of each checkout local ports
   that no other running process uses, and MUST print them. Only one run at a time
   per checkout is supported.
4. REQ-DEV-004: The launch helper MUST print the address that development tools
   need to connect to the running application.

### Data

5. REQ-DEV-005: A release run MUST use the release data and MUST ignore any
   selected profile.
6. REQ-DEV-006: A development run MUST NOT use the release data.
7. REQ-DEV-007: A development run from the main checkout MUST use one shared
   development database. A run from a worktree MUST use a database of its own,
   identified by the worktree.
8. REQ-DEV-008: A developer MUST be able to choose a profile by name. A chosen
   name MUST take precedence over the worktree, and a blank name MUST be
   ignored.
9. REQ-DEV-009: Different profile names MUST never share data, and no name may
   lead to a location outside the development data.
10. REQ-DEV-010: Selecting a profile MUST NOT move, copy or delete existing
    data. A new profile starts with an empty database.
11. REQ-DEV-011: If the data of the selected profile cannot be opened, the run
    MUST report the failure and MUST NOT fall back to other data.

### Identification

12. REQ-DEV-012: The application title MUST be `Activity Monitor` in a release
    run, `Activity Monitor - dev` in the main checkout, and
    `Activity Monitor - <profile>` otherwise.
13. REQ-DEV-013: The documentation MUST explain where each profile keeps its
    data and how to reset one profile without affecting the others.

## Business rules

- When there is any doubt about the kind of run, it is a development run.
- Data belongs to exactly one profile. Profiles never read each other's data.

## Edge cases

| Situation | Expected behavior |
|---|---|
| The branch is already open in another worktree | Creation is rejected |
| The branch exists only on a remote | It is created from the remote branch, as last fetched, and tracks it. If several remotes have it, creation is rejected unless a start point is given |
| The dependencies of a new worktree cannot be prepared | Creation reports the failure, keeps the worktree, and explains how to finish or remove it |
| A candidate port is in use | Another set of ports is chosen |
| A second run is needed while a checkout is already running | It needs a worktree of its own, because runs of one checkout share generated files and may get the same ports |
| The worktree cannot be identified | The shared development database is used |
| The profile name has unsafe characters, or is too similar to a reserved name | It is encoded into a safe and distinct name |
| The development data location is a symbolic link | The run reports a failure and opens nothing |
| Another connection holds the database during startup | Startup waits up to 5 seconds for each lock, then reports the failure |
| The application is started from outside the repository in development | The shared development database is used |

## Acceptance criteria

```
AC-DEV-001 (REQ-DEV-001, REQ-DEV-002)
Given a branch that is not open anywhere
When the developer creates a worktree for it
Then a separate checkout exists with its dependencies prepared
And the existing worktrees are unchanged

AC-DEV-002 (REQ-DEV-003, REQ-DEV-004)
Given one checkout already running
When a second checkout is started with the launch helper
Then both keep running on different ports, and the second prints its addresses

AC-DEV-003 (REQ-DEV-005)
Given a release run and a selected profile
When the application starts
Then it opens the release data

AC-DEV-004 (REQ-DEV-006, REQ-DEV-007, REQ-DEV-010)
Given existing release data
When the application runs from the main checkout and from two worktrees
Then three separate development databases exist
And the release data is unchanged

AC-DEV-005 (REQ-DEV-008)
Given a worktree and a chosen profile name
When the application starts in development
Then it uses the chosen profile and not the one of the worktree

AC-DEV-006 (REQ-DEV-009)
Given names with path separators, an absolute path or punctuation
When each one is used as a profile
Then each gets a distinct location inside the development data

AC-DEV-007 (REQ-DEV-011)
Given development data that cannot be opened
When the application starts
Then it reports the failure and opens no other data

AC-DEV-008 (REQ-DEV-012)
Given a release run, a main checkout run and a worktree run
When each window opens
Then its title identifies the run as specified

AC-DEV-009 (REQ-DEV-013)
Given data in two profiles
When the developer follows the documented reset for one of them
Then that profile starts empty and the other is unchanged
```

## Out of scope

- Resisting a developer who deliberately bypasses the separation, by forcing a
  development run to identify itself as a release or by linking the two database
  files together by hand. Accepted on 2026-12-24.
- Copying release data into a development profile.
- Moving data from builds that used an earlier application identifier. That data
  is left in place. Accepted on 2026-12-24.

## Reviewed assumptions

Accepted by the user on 2026-12-24:

- The main checkout keeps one development database for all its branches, so an
  experimental database change there affects the next branch opened in it.
- Removing a worktree leaves its development data in place. The developer
  deletes it by hand.
- Running in a browser is not supported.
