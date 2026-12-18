# WorkOS

A personal workspace for coordinating interactive development across repositories.
Bring a high-level goal to an agent, review the proposed tasks, then open the ones
you want to work on. You own this checkout and can adapt it for each assignment.

See [how a task becomes a workspace](docs/architecture.md) for the design and customization boundaries.

## First session

Use a machine with Git, Nix with flakes enabled, and access to this private repo.
Clone into a persistent directory. Git records absolute paths for linked worktrees.

```bash
git clone git@github.com:PetarKirov/workos.git
cd workos
nix develop
zellij --session workos
codex
```

For Claude Code, enter with `nix develop .#claude` instead and run `claude` in
Zellij. This shell additionally opts into the unfree Claude Code package.
Use the same shell for the coordinator and tabs. A running Zellij server can
retain its original environment. Start a fresh named session from the chosen
shell if the tools are missing. Sign in to your approved tools on this machine.
The shell supplies binaries only. It neither configures accounts nor supplies
credentials. For an existing session use `zellij attach workos`.

A useful first instruction for the coordinator is

> Read AGENTS.md. Help me turn this goal into a small batch of tasks. Inspect
> only the sources I identify, check for work already underway, and preserve
> unresolved questions. Keep inputs and notes under .work/. Show me the plan
> before touching target repositories or starting agents. Ask which agent
> command and permissions I want to use.

Add your goal and local paths. For example, coordinate a documentation refresh
across several repositories with different owners. Decide how to group work,
what evidence matters and how to prioritize it with the coordinator.

## One task by hand

Run the CLI from this checkout's root. Use the physical path to a separate
repository. Replace the example path before running these commands.

```bash
workos init guide "$HOME/code/team/project"
printf '%s\n' 'Read the setup guide. Identify unclear steps and discuss them with me before editing.' > .work/tasks/guide/prompt.md
workos plan guide
workos prepare guide
workos open guide
```

- `init` creates a local task directory and an empty prompt. To allow cloning
  during preparation, supply a third argument such as
  `git@github.com:team/project.git`. When set, the URL must exactly match
  `git remote get-url origin` in an existing checkout.
- `plan` displays the configured paths, base, branch, agent and prompt path.
  It performs no fetch or mutation. Inspect the prompt and configuration too.
  Verify the base is current yourself. The default `HEAD` is the local checkout's
  current commit, which could be a feature branch.
- `prepare` creates a fresh branch in `.work/worktrees/guide`. It never resets an
  existing branch. Repeating it verifies the recorded workspace and branch.
  For a known idle, clean checkout at the chosen base, explicitly use
  `workos prepare --in-place guide` instead. This switches the existing checkout
  to a new branch. A clean checkout can still be in use.
- `open` checks the prepared workspace and asks the current Zellij session
  to create `workos-guide`. The agent gets a pointer to the brief as one final
  argument. It needs permission to read that file. Keep the tab open to
  collaborate. No permissions are automatically approved.
- `workos list` shows local records. `workos list --json` exposes the same
  tasks with their configuration and receipts for your own tools.

For batches use explicit IDs, for example `workos plan guide examples`,
`workos prepare guide examples` and `workos open guide examples`. Commands run
in order and stop at the first failure. Earlier actions remain in place.
A batch bounds what you start now. There is no background queue.

## Customize the workflow

Each task lives at `.work/tasks/ID/`. IDs start with an ASCII letter or digit
and can also contain dots, underscores and hyphens, up to 64 characters.
Edit `task.json` before preparation. This example uses a different base and agent.

```json
{
  "repo": "/absolute/path/to/project",
  "origin": "",
  "base": "origin/main",
  "branch": "docs/guide",
  "agent": ["claude"],
  "meta": { "group": "documentation", "order": 2 }
}
```

The first five fields are required. `agent` is a trusted executable and argument
array, passed directly without shell interpolation. Use a wrapper executable
for runtimes that need a different prompt interface. Never copy a command from
untrusted input. Additional fields are preserved in list output and ignored by
the launcher. For example, a personal view can sort on your own metadata.

```bash
workos list --json | jq 'sort_by(.task.meta.order // 999)[] | [.id, .state, .task.meta.group]'
```

Keep source material in `.work/inbox/`, private procedures in `.work/AGENTS.md`
and local notes, handoffs or outputs beside each prompt. Create these as needed.
Track only deliberately reusable, sanitized workflows in your fork. Git ignores
`.work/` here. This does not isolate files from tools or agents. Nested checkouts
have their own Git rules. Keep credentials in approved credential stores.

## Evolve your schema

[src/model.d](src/model.d) owns the persisted records and output DTOs.
The launcher and graph reader both decode `task.json` as `TaskConfig`.
[src/records.d](src/records.d) delegates JSON reads, writes and encoding to
Sparkles wired. No field-by-field parser is required.

For example, add `@WireOptional() string owner;` inside `TaskConfig` and
rebuild with `nix build`. Existing tasks can omit it. New workflows can set
`"owner": "docs-team"` and read `config.owner` directly. Update the initializer
if you want a default for new tasks. Adding a field does not automatically
change scheduling or expose it in the graph.

By default, `ListedTask` uses wired's JSON passthrough so `list --json`
includes unmodeled fields. Change that one alias to `TaskConfig` for a typed
projection that emits only declared fields. Typed decoding ignores unknown
keys. Avoid rewriting existing task files through a partial model if you
need to preserve undeclared fields.

Plan a migration before removing old names or making fields required.
For incompatible graph output changes, update `Snapshot.schemaVersion` and
its consumers together.

## Inspect dependencies

Add an optional top-level `"dependsOn": ["guide"]` to another task's
`task.json` to record that it depends on `guide`. Leave the field out for
independent tasks. Refer to active task IDs only. Resolve references before
archiving a prerequisite.

```bash
workos graph
workos graph --json
```

Both views read local files without probing Git or opening tabs. Text rows show
the task ID, workspace state, progress and prerequisite IDs. JSON schema version 2 has
`schemaVersion` and a `nodes` array. Each node contains `id`, `workspaceState`, `status`
and `dependsOn`. Tasks appear after their prerequisites, with ties broken by
ID. Missing prerequisites, duplicate edges and cycles produce an error.

Dependencies are planning information. You can still prepare or open any
explicitly selected task. A created tab gives no evidence that a prerequisite
is complete. See [Dashboard design](docs/dashboard.md) for the UI boundary.

## Browse a batch

Run `workos tui` inside the dev shell. Type to filter by ID, progress or
workspace state. The preview shows prerequisites and dependents.

| Key | Action |
| --- | --- |
| Tab | Toggle an ID in the batch |
| Enter | Review the batch or the highlighted task if none are marked |
| F2 | Focus a single existing Zellij tab and leave the picker |
| F5 | Read the graph again and clear marks and filters |
| Esc | Exit without acting |

After review, type `prepare` for linked worktrees or `open` for prepared
tasks. Press Enter without typing to go back. The picker orders selected
IDs by the graph and never adds prerequisites. Review the current briefs
and configuration before launching. Use the CLI for in-place preparation.

## Browse in a browser

Run `workos web` and open `.work/dashboard.html` in your browser. The file
works offline. Filter by task ID or status, then select a row to follow
its prerequisites and dependents. Following a link clears filters so the
destination is visible. The URL fragment keeps the selected ID on reload.

Run the command again and reload to see changes. If generation fails, the
previous export remains on disk. Check its timestamp. The file contains
the graph, including potentially sensitive IDs, and no prompts, paths,
agent commands, custom metadata or handoffs. Keep it local.

## Record progress

```bash
workos mark guide active
workos mark guide blocked "Waiting on the owner. Resume with the setup section."
workos list --json | jq '.[] | {id, progress}'
workos mark guide active
workos mark guide done "Owner accepted the revision."
```

A missing `progress.json` means `pending`. You can correct any status, including
reopening a completed task. The optional text replaces the current handoff.
Omit it to preserve the note. For longer context use a local sidecar and
record its name. The agent receives only the pointer to the brief, so link
any relevant handoff there. Graph exports include the status and omit the note.
Marking a task has no effect on tabs, branches or dependency enforcement.

## Returning to work

Use `workos focus guide` from the recorded Zellij session to return to the
unique tab named `workos-guide`. This never starts an agent. If the tab was
renamed or its name reused, verify the workspace yourself.

`prepared.json` records the base commit, branch and directory. `launch.json`
records a launch request before contacting Zellij and the tab ID on success.
These are receipts, not proof of a running agent or completed work. Use the
runtime's own conversation history to resume. WorkOS does not automatically
restart anything.

- If a tab already has the requested name, inspect it. WorkOS will not start
  another. If only a launch receipt remains, inspect the session first. Move
  the receipt to a dated filename before deliberately relaunching. A new
  launch starts a fresh conversation unless your chosen command resumes one.
- After interruption inspect the task directory and `git worktree list` in the
  target repo. An incomplete preparation can leave a branch or worktree
  without a receipt. Preserve changes and reconcile manually. Only remove a
  stale empty `busy` directory after confirming no command owns it.
- Serialize mutations of the same repo. The busy marker is per task. Avoid
  reusing IDs. When finished, review changes and retire linked worktrees
  through Git. Archive completed task directories outside `.work/tasks/` to
  release their local claims. Keep the WorkOS checkout until linked
  worktrees have been retired.

## Building and inspecting D code

Start Hue from the WorkOS development shell so it inherits the pinned
Sparkles source path and Twoslash extractor. Restart an existing viewer
after switching shells. With Hue installed, open `hue src/cli.d`.

```bash
nix develop
ci build
ci run -- --help
twoslash-extract --dub --unittest src --out build/twoslash
```

`ci build` places the binary in `build/workos`. Use `ci run -- list` to
run the current source without refreshing the Nix-built launcher. Hue asks
Twoslash to run `dub describe`. The [manifest](dub.sdl) supplies the local
and Sparkles import paths. Use `--dub` for direct extraction too.

The flake offers the same optional binary caches and public keys as Sparkles.
Review the cache trust prompt according to your machine’s policy.

The two files in `nix/` declare an empty DUB registry dependency set for
Sparkles' build graph. The flake lock pins the source instead. The shell
sets `SPARKLES_DUB_SOURCES` to that same tree so the planner can read it.
Keep the import roots in the manifest and the Nix compiler invocation in
sync when adding libraries.

## Shell and source

The [flake](flake.nix) follows Sparkles' pinned nixpkgs and flake-parts.
The D program uses Sparkles' core-cli for parsing, wired for JSON records and
build-primitives for Git isolation and dependency ordering. Run
`workos COMMAND --help` for generated command help. `nix build` builds the
launcher. Re-enter the shell after editing it.
`SPARKLES_SRC` points to the pinned source. After reviewing
`.envrc`, run `direnv allow` to activate nix-direnv. It watches `src/`, `nix/` and `dub.sdl` and
uses the default shell unless you set `DEV_SHELL=claude` in the ignored
`.env` file. Keep credentials outside the repository.

| Need | Included tools |
| --- | --- |
| Local work and agents | Git, OpenSSH, Zellij, fzf, Codex, optional Claude Code |
| External integrations | gh, glab, jira, curl |
| Documents | Poppler utilities including pdftotext, Tesseract, Python with pdfplumber and openpyxl |
| Local data and development | jq, sqlite3, rg, fd, Python, ldc2 |

Use approved environments for each target's own build tools. WorkOS runs
locally under your account. It provides no sandbox, deadline enforcement,
central approval service, distributed execution or automatic external writes.
