# A shared task view for terminal and browser

`workos graph` exposes the snapshot as text or JSON. `workos tui` passes
its rows to fzf, preserving graph order. The preview shows both directions
of each dependency. Only IDs from the snapshot can return to the launcher.
The picker starts with fresh selections on each refresh and returns to the
first selected ID in graph order when possible.

`workos web` embeds the same wired snapshot in a local HTML file. The browser
uses the task ID in the URL fragment for selection. It reconstructs outgoing
edges in memory, renders labels as text and makes no network requests.
The export timestamp indicates when the files were read. Regenerating the
file replaces the last successful export only after writing the new one.

## Data flow

1. Read the active task directories and receipts. `src/overview.d` derives the
   workspace state. Each read observes individual files. A refresh across
   several files can span concurrent changes.
2. `src/dag.d` assigns indices by sorted ID and adds one Sparkles `IndexEdge`
   from each prerequisite to its dependent. `stableTopologicalOrder` orders the
   nodes or returns a cycle for diagnostics. Keep IDs as the persistent keys.
   Inserting a new task can change every index.
3. Render the owned `Snapshot` in-process or consume its versioned wired JSON.
   Reconstruct outgoing edges from `dependsOn`. For a diamond, display the
   shared prerequisite once and link both dependents to it. A tree widget
   alone would hide the second relationship or duplicate the task.
4. Refresh explicitly first. Later, coalesce filesystem notifications and
   reload the snapshot. If a refresh fails, the terminal exits with an error.
   The browser retains the dated snapshot. Never run `prepare` or `open` as part of a refresh.

Workspace receipts distinguish draft, prepared, launch requested and tab
created. They say nothing about whether an agent is running or a person has
accepted its work. The user records completion with `mark`. Before adding a ready queue, define
which dependency conditions each workflow requires.
Do not infer success from a terminal closing.

## Sparkles reuse and future options

Paths below are relative to the checkout at `$SPARKLES_SRC` in the dev shell.

| Need | Starting point | Boundary |
| --- | --- | --- |
| Stable plan | `libs/build-primitives/src/sparkles/build_primitives/task/graph.d` | Reuse index ordering now. Introduce `TaskGraphBuilder` when actions have concrete execution semantics. |
| Live execution | `task/model.d`, `task/live_view.d` alongside that graph | Reduce typed events for managed runs. Keep the durable task ID distinct from each run's task index. |
| Terminal progress | `apps/ci/src/task/reporter_live.d` and `libs/ui/src/sparkles/ui/components/tasklist.d` | CI demonstrates a consumer. Keep its build policy and reporter out of WorkOS dependencies. |
| Interactive terminal | `libs/ui-app/src/sparkles/ui_app/run_app.d`, `ui-tui`, UI table and tree components | For a native replacement of fzf, use a shared component with explicit actions. Exercise selection and refresh through `runAppRecorded`. |
| Browser | `libs/ui-app/src/sparkles/ui_app/backend.d` and `libs/http/src/sparkles/http/server.d` | HTML is a passive backend. The local viewer embeds the JSON export. The Linux HTTP example supplies no dashboard access policy. |

The browser reads IDs, edges, progress and workspace states.
Even IDs can be sensitive. Keep exports local, render labels as text and avoid
serving `.work/` or forwarding `list --json`, which includes local paths,
commands and custom metadata. A future remote client needs authenticated reads
and separate authorization for mutations.

## Specification decisions

- `docs/specs/build-primitives/task-dag/SPEC.md` §§3.2, 3.4–3.5 and 6–8
  separate edge conditions, outcomes, events, deterministic reporting and
  planning. The current dependency list describes order only. A successful
  build, a completed review and a manual sign-off can have different meanings.
- `docs/specs/ci/task-dag/SPEC.md` §§5 and 7 keep command planning and
  presentation separate. WorkOS follows that boundary. The CLI owns options,
  the graph reader owns the snapshot, and a renderer can change independently.
- `docs/specs/ui-app/index.md` describes the host and available render targets.
  A browser and a terminal can share state without sharing a rendering loop.
