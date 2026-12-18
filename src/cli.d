module cli;

import sparkles.core_cli.args : Argument, Command, Option, addSubCommand, runCli;
import std.file : exists;
import std.stdio : stderr;
import workos : initialize, plan, prepare, openBatch, focus;
import overview : listTasks;
import dag : showGraph;
import progress : mark;
import terminal : dashboard;
import browser : exportDashboard;

@(Command("workos", shortDescription: "Prepare local workspaces and open interactive agent sessions."))
struct WorkOS
{
    mixin addSubCommand!Init;
    mixin addSubCommand!List;
    mixin addSubCommand!Graph;
    mixin addSubCommand!Tui;
    mixin addSubCommand!Web;
    mixin addSubCommand!Mark;
    mixin addSubCommand!Plan;
    mixin addSubCommand!Prepare;
    mixin addSubCommand!Open;
    mixin addSubCommand!Focus;
}

@(Command("init", shortDescription: "Create a task with an empty prompt."))
struct Init
{
    @(Argument("ID")) string id;
    @(Argument("REPO", description: "Physical path of the target checkout."))
    string repo;
    @(Argument("CLONE_URL", optional: true, description: "Expected origin, used to clone a missing repository."))
    string origin;

    void run() @safe => initialize(id, repo, origin);
}

@(Command("list", shortDescription: "List task and launch receipts."))
struct List
{
    @(Option("json", description: "Include user-defined fields and receipts as JSON."))
    bool json;

    void run() @safe => listTasks(json);
}

@(Command("plan", shortDescription: "Show the selected workspaces without changing them."))
struct Plan
{
    @(Argument("ID...", description: "One or more task IDs in the requested order."))
    string[] ids;

    void run() @safe => plan(ids);
}

@(Command("prepare", shortDescription: "Create a new branch in an isolated worktree."))
struct Prepare
{
    @(Option("in-place", description: "Use one explicitly selected idle, clean checkout."))
    bool inPlace;
    @(Argument("ID...", description: "One or more task IDs in the requested order."))
    string[] ids;

    void run() @safe => prepare(ids, inPlace);
}

@(Command("open", shortDescription: "Start interactive agents in the current Zellij session."))
struct Open
{
    @(Argument("ID...", description: "One or more task IDs in the requested order."))
    string[] ids;

    void run() @safe => openBatch(ids);
}

int main(string[] args) @system
{
    try
    {
        return runCli!WorkOS(args, (ref parsed) {
            if (exists("flake.nix") && exists("src/workos.d"))
                return 0;
            stderr.writeln("workos: Run in the WorkOS checkout root");
            return 1;
        });
    }
    catch (Exception e)
    {
        stderr.writeln("workos: ", e.msg);
        return 1;
    }
}

@(Command("graph", shortDescription: "Inspect task dependencies in stable prerequisite order."))
struct Graph
{
    @(Option("json", description: "Emit a versioned graph snapshot without prompts or repository paths."))
    bool json;

    void run() @safe => showGraph(json);
}

@(Command("mark", shortDescription: "Record an explicit decision about task progress."))
struct Mark
{
    @(Argument("ID")) string id;
    @(Argument("STATUS", description: "pending, active, blocked or done")) string status;
    @(Argument("HANDOFF", optional: true, description: "Replace the local handoff note."))
    string handoff;

    void run() @safe => mark(id, status, handoff);
}

@(Command("focus", shortDescription: "Switch to an existing tab in the recorded Zellij session."))
struct Focus
{
    @(Argument("ID")) string id;

    void run() @safe => focus(id);
}

@(Command("tui", shortDescription: "Browse dependencies, review batches or focus a tab."))
struct Tui
{
    void run() @safe => dashboard();
}

@(Command("web", shortDescription: "Write a self-contained snapshot to .work/dashboard.html."))
struct Web
{
    void run() @safe => exportDashboard();
}
