---
name: git-worktree
description: Create and run an isolated Activity Monitor Flutter worktree with its own ports and Dart MCP connection.
---

# Git Worktree

Use this skill when creating, switching to, or running a parallel Activity
Monitor development worktree.

## Project guarantees

- Git ignores Flutter's generated `.dart_tool/`, `build/`, and plugin state, so
  every worktree has independent generated artifacts.
- `.opencode/opencode.jsonc` starts the Dart MCP server with `cwd: "./app"`
  when OpenCode starts at a worktree root. `app/.opencode/opencode.jsonc` does
  the equivalent for an app-root session. Do not replace either relative path
  with a path from another worktree.
- The Dart MCP server communicates over stdio and therefore has no TCP port to
  allocate. A running Flutter application does use web, browser-debugging, VM
  service, DDS, and DTD endpoints.

## On Windows

Run the scripts in Git Bash, and pass `--device windows` to the launch helper. They
need only Git and Flutter.

Windows limits a path to 260 characters, and the build adds about 190 to the path of
the checkout. Always pass a short destination, so that the checkout path stays under
60 characters. Otherwise the build fails with error MSB3491:

```bash
.agents/skills/git-worktree/scripts/create_worktree.sh \
  feature/my-long-change ../activity-monitor.worktrees/change
```

The skill and command folders of each tool are symbolic links. If `.claude/skills`
is a small text file, Git checked the links out as text: enable Developer Mode in
Windows, and restore them from the repository root. They contain nothing of their
own.

```bash
git config core.symlinks true
links=$(git ls-files -s | sed -n 's/^120000 [^\t]*\t//p')
rm -f $links && git checkout -- $links
```

## Create the worktree

Create a branch worktree and independently resolve Flutter packages. By default,
the script places it under `../activity-monitor.worktrees/` relative to the main
checkout, even when invoked from another worktree. Branch name slashes become
hyphens in the directory name:

```bash
.agents/skills/git-worktree/scripts/create_worktree.sh \
  feature/my-change
```

Pass an optional destination and start point when needed:

```bash
.agents/skills/git-worktree/scripts/create_worktree.sh \
  feature/my-change ../activity-monitor.worktrees/custom-name origin/main
```

An existing local branch is opened as it is. Without a start point, a branch that
exists only on a remote is created from it, as last fetched, and tracks it. The
helper never fetches. If several remotes have the branch, pass a destination and
one of them as the start point, for example `upstream/feature/my-change`. Any
other branch starts at the current `HEAD`.

If the dependencies cannot be prepared, the helper keeps the worktree, exits with
an error, and prints the commands that finish or remove it.

Use the repository script to ensure the default destination is respected. When
using OpenCode, move the active session with `opencode.session_move` only after
the user asks to work there.

## Select and reset development data

Debug and profile runs discover the Git identifier at the end of the checkout's
`.git` file (`gitdir: .../worktrees/<name>`). Under application support they
use `dev/worktrees/<name>/activity_monitor.db`. The main checkout and runs
without usable Git metadata use `dev/activity_monitor.db`. Existing records
stay at the release location, `activity_monitor.db` directly under application
support, and do not appear in development.

Check for an inherited `ACTIVITY_MONITOR_PROFILE` before starting. A nonblank
value overrides Git in development. Reusing a name shares its database.
For an explicit profile, prefix the helper command with
`ACTIVITY_MONITOR_PROFILE=demo`. On Linux the title shows the selected name
or `dev`. Use the encoded folder name shown for unsafe input and for a profile
or worktree that is itself called `dev`.

To reset one development database, stop all runs using that profile. Move
only its `activity_monitor.db` and any matching `-wal`, `-shm` and `-journal`
files from that specific development folder to a backup. Restart the same
profile. See the [database paths and reset instructions](../../../app/README.md#local-database-and-development-reset).

## Run Flutter without port collisions

Run the helper **from the target worktree root**. It derives a worktree-specific
candidate range and skips occupied ranges. Run one application at a time per
checkout: a second one needs its own worktree. Without options, the helper starts
the Linux application:

```bash
.agents/skills/git-worktree/scripts/run_flutter.sh
```

For another device, pass its identifier from `flutter devices`:

```bash
.agents/skills/git-worktree/scripts/run_flutter.sh --device <id>
```

Running the application in a browser is not supported. The helper uses one only
when it is chosen explicitly.

The helper always supplies `--print-dtd`, `--dds-port`, and one VM service
option. Desktop applications listen on `--device-vmservice-port` and ignore
`--host-vmservice-port`, which every other device receives. For Chrome and
web-server targets, it also supplies `--web-port` and
`--web-hostname 127.0.0.1`; Chrome additionally receives
`--web-browser-debug-port`.
It prints every allocated port before Flutter starts. Pass normal `flutter run`
arguments after `--`, for example `-- --dart-define=API_URL=http://localhost`.

## Agent session and runtime integration

Use the tools and permissions available in the current agent session. OpenCode
session-move tools apply only to OpenCode. In Codex, after creating or selecting
a worktree, move the current session only if the host exposes a supported
session-move capability. Otherwise, use the worktree as the working directory
for subsequent work, request filesystem permissions when required, and report
that the session itself has not moved. Setting a command's working directory
does not move the session.

After creating a worktree in Codex, include a ready-to-run
`codex -C <absolute-worktree-path>` command in the final response. Shell-quote
the path when necessary.

Connect Dart MCP for runtime inspection when available; otherwise report the
limitation. Follow repository instructions and run checks appropriate to the
actual work performed. If the current instructions require a device other than
Linux, pass it explicitly to the Flutter helper.
