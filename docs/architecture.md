# How a local task becomes a workspace

WorkOS coordinates interactive work on one machine. A task ID joins a brief,
a workspace and a view of progress. Choose the ID for a unit of work you want
to revisit independently. Several inputs can share one task, and several
tasks can target one repository.

## What crosses the boundary

The coordinator turns your sources and decisions into two files in
`.work/tasks/ID/`. The launcher reads a trusted `task.json` and passes a
path to `prompt.md` to the chosen agent. This lets you swap an importer,
change how you rank a batch or replace an agent without changing Git logic.
Review paths, arguments and the brief before acting on imported data.
The agent runs under your account with the access you grant it.

| Question | Authority | Reader |
| --- | --- | --- |
| What should happen? | User-owned configuration and brief | Coordinator, launcher and agent |
| What was prepared? | `prepared.json` | Launcher verifies the recorded workspace against Git before reuse |
| Was a tab requested? | `launch.json` | Launcher checks for duplicate launches, views display the receipt |
| What did the user decide? | `progress.json` | List includes the handoff, the graph projects status only |
| What is running now? | Zellij and the agent runtime | User inspecting the session |
| Which tasks depend on this one? | Other tasks' `dependsOn` lists | Graph projection |

A task directory is local to this checkout. Git worktrees also depend on
paths outside it. Copying the directory to another machine cannot transfer a
running session or restore those Git relationships.

## Follow one command

1. [cli.d](../src/cli.d) declares the command and arguments for Sparkles
   core-cli. [model.d](../src/model.d) defines the records. [records.d](../src/records.d)
   delegates JSON conversion to wired.
2. [workos.d](../src/workos.d) loads the selected task, validates launcher
   inputs and derives paths. `plan` previews the selection. It reserves
   nothing. `prepare` resolves the base to a commit and creates a branch,
   normally in a new linked worktree. It writes the receipt afterwards.
3. `open` checks the workspace and current session. It records a request
   **before** invoking Zellij so an interrupted call leaves evidence even if
   the tab was created. It records the result on success. Inspect ambiguous
   outcomes before retrying. See [recovery](../README.md#returning-to-work).

The busy directory serializes mutations for one task. Two IDs can still
refer to the same repository. Keep changes to a shared checkout sequential.
Batch commands process explicit IDs in order and leave earlier successes
intact if a later action fails.

## Read without acting

[overview.d](../src/overview.d) derives workspace state from receipts.
`list --json` includes local configuration and custom fields for trusted
tools. [dag.d](../src/dag.d) builds a smaller, versioned snapshot in memory.
Edges point from prerequisite to dependent. Stable IDs survive refreshes,
while graph indices are temporary. No daemon maintains a second task store.

Use the [dashboard contract](dashboard.md) for a new view. Add a field to
the [shared schema](../README.md#evolve-your-schema) when multiple commands
need its meaning. Keep personal notes and provider data local. Expose a
field in a shared view only after deciding who should see it.

[terminal.d](../src/terminal.d) uses fzf to select IDs. It shows the plan and after review
calls the same preparation and launch functions as the CLI. Focus is a separate action.
[browser.d](../src/browser.d) renders a portable read-only snapshot. There
is no web server. Neither view infers progress from a launch. The user
records a decision through [progress.d](../src/progress.d), independently
of the launcher. Only the local list includes the handoff.
