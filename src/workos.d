module workos;

import model : Launch, Prepared, TaskConfig;
import records : loadFile, save;
import sparkles.build_primitives.git_env : runGitStdout;
import std.algorithm : canFind, sort;
import std.ascii : isAlphaNum;
import std.exception : enforce;
import std.file : SpanMode, dirEntries, exists, getcwd, isDir, mkdir, mkdirRecurse,
    readText, rmdir, write;
import std.array : array;
import std.path : absolutePath, asNormalizedPath, baseName, buildPath;
import std.stdio : writeln;
import std.string : chomp, splitLines, strip;

string git(string dir, string[] args) @safe
{
    const result = runGitStdout(args, dir);
    enforce(result.status == 0, "git " ~ args[0] ~ " failed in " ~ dir);
    return result.output.chomp;
}

string taskDir(string id) @safe
{
    enforce(id.length && id.length <= 64 && id[0].isAlphaNum, "Invalid task ID");
    foreach (c; id)
        enforce(c.isAlphaNum || "-_.".canFind(c), "Invalid task ID");
    return buildPath(getcwd(), ".work", "tasks", id);
}

void initialize(string id, string repo, string origin) @safe
{
    enforce(repo.length, "Specify a repository directory");
    const dir = taskDir(id);
    mkdirRecurse(buildPath(getcwd(), ".work", "tasks"));
    enforce(!dir.exists, "Task already exists");
    mkdir(dir);
    auto config = TaskConfig(repo: repo.absolutePath.asNormalizedPath.array, origin: origin,
        base: "HEAD", branch: "workos/" ~ id, agent: ["codex"]);
    save(buildPath(dir, "task.json"), config);
    write(buildPath(dir, "prompt.md"), "");
    writeln(dir);
}

struct Task
{
    string id, dir, workspace;
    TaskConfig config;
    alias config this;

    string receipt() const @safe => buildPath(dir, "prepared.json");
    string prompt() const @safe => buildPath(dir, "prompt.md");

    static Task load(string id) @safe
    {
        Task t;
        t.id = id;
        t.dir = taskDir(id);
        t.config = loadFile!TaskConfig(buildPath(t.dir, "task.json"));
        enforce(t.repo.length, "Empty repository path");
        t.repo = t.repo.absolutePath.asNormalizedPath.array;
        foreach (arg; t.agent)
            enforce(!arg.canFind('\0'), "Invalid agent argument");
        enforce(t.agent.length && t.agent[0].length, "Missing agent command");
        enforce(t.base.length && t.branch.length, "Missing base or branch");
        foreach (s; [t.repo, t.base, t.origin, t.branch])
            enforce(!s.canFind('\0') && !s.canFind('\n'), "Invalid field");
        t.workspace = buildPath(getcwd(), ".work", "worktrees", id);
        return t;
    }

    void verifyRepo() @safe
    {
        enforce(git(repo, ["rev-parse", "--show-toplevel"]) == repo,
            "Expected the exact repository root (use its physical path)");
        if (origin.length)
            enforce(git(repo, ["remote", "get-url", "origin"]) == origin,
                "Unexpected origin for " ~ repo);
    }

    void restore() @safe
    {
        auto record = loadFile!Prepared(receipt);
        enforce(record.repo == repo && record.branch == branch &&
            record.base == base, "Workspace settings changed after preparation");
        if (record.inPlace)
            workspace = repo;
        enforce(record.workspace == workspace, "Workspace moved");
        verifyRepo();
        enforce(git(workspace, ["rev-parse", "--show-toplevel"]) == workspace &&
            git(workspace, ["rev-parse", "--path-format=absolute", "--git-common-dir"]) ==
            git(repo, ["rev-parse", "--path-format=absolute", "--git-common-dir"]) &&
            git(workspace, ["symbolic-ref", "--short", "HEAD"]) == branch,
            "Workspace or branch changed. Inspect before continuing.");
    }

    void prepare(bool inPlace) @safe
    {
        if (receipt.exists)
        {
            restore();
            enforce(!inPlace || workspace == repo, "Already prepared in a linked worktree");
            writeln(id, " already prepared in ", workspace);
            return;
        }

        enforce(git(getcwd(), ["check-ref-format", "--branch", branch]) == branch,
            "Use a literal branch name");
        if (!repo.exists)
        {
            enforce(origin.length, "Missing repository and no clone URL");
            git(getcwd(), ["clone", "--", origin, repo]);
        }
        verifyRepo();
        const commit = git(repo, ["rev-parse", "--verify", "--end-of-options", base ~ "^{commit}"]);
        if (inPlace)
        {
            foreach (other; taskIds())
            {
                const path = buildPath(taskDir(other), "prepared.json");
                if (!path.exists)
                    continue;
                auto prior = loadFile!Prepared(path);
                enforce(prior.workspace != repo,
                    "Checkout already claimed by " ~ other ~ ". Use a linked worktree.");
            }
            enforce(!git(repo, ["status", "--porcelain", "--untracked-files=normal"]).length,
                "Checkout has changes. Prepare a linked worktree instead.");
            enforce(git(repo, ["rev-parse", "HEAD"]) == commit,
                "In-place preparation requires HEAD at the selected base");
            workspace = repo;
            git(repo, ["switch", "-c", branch, commit]);
        }
        else
        {
            enforce(!workspace.exists, "Workspace already exists without a receipt. Inspect it manually.");
            mkdirRecurse(buildPath(getcwd(), ".work", "worktrees"));
            git(repo, ["worktree", "add", "-b", branch, workspace, commit]);
        }

        save(receipt, Prepared(repo: repo, branch: branch, base: base, commit: commit,
            workspace: workspace, inPlace: inPlace));
        writeln(id, " prepared ", workspace, " at ", commit);
    }
}

string[] taskIds() @safe
{
    if (!exists(".work/tasks"))
        return null;
    string[] ids;
    foreach (entry; dirEntries(".work/tasks", SpanMode.shallow))
        if (entry.isDir)
            ids ~= entry.name.baseName;
    return ids.sort.release;
}

void openTab(ref Task task) @safe
{
    import std.process : environment, execute;

    task.restore();
    const session = environment.get("ZELLIJ_SESSION_NAME");
    enforce(session.length, "Start or attach to Zellij before opening tasks");
    const name = "workos-" ~ task.id;
    const prefix = ["zellij", "--session", session, "action"];
    auto tabs = execute(prefix ~ "query-tab-names");
    enforce(tabs.status == 0, tabs.output);
    if (tabs.output.splitLines.canFind(name))
    {
        writeln(name, " already exists. Inspect it before starting another agent.");
        return;
    }

    const marker = buildPath(task.dir, "launch.json");
    enforce(!marker.exists, "Previous launch recorded for " ~ task.id ~
        ". Inspect the session and archive launch.json before explicitly relaunching.");
    enforce(readText(task.prompt).strip.length, "Empty prompt for " ~ task.id);
    auto launch = Launch(session: session, tab: name, agent: task.agent, state: "requested");
    save(marker, launch);

    const message = "Read the task brief at " ~ task.prompt ~
        " and follow it in the current workspace. Ask me if you cannot read it.";
    auto result = execute(prefix ~ ["new-tab", "--name", name, "--cwd", task.workspace, "--"]
        ~ task.agent ~ message);
    enforce(result.status == 0, result.output);
    launch.state = "tab-created";
    launch.tabId = result.output.chomp;
    save(marker, launch);
    writeln(task.id, " opened ", session, "/", name);
}

void plan(string[] ids) @safe
{
    enforce(ids.length, "Select at least one task");
    foreach (id; ids)
    {
        auto task = Task.load(id);
        if (task.receipt.exists)
            task.restore();
        writeln(id, "  ", task.repo.exists ? "local" : "missing", "  ", task.repo,
            "  ", task.base, " -> ", task.branch, "  ", task.workspace,
            "  ", task.agent, "  ", task.prompt);
    }
}

void withTasks(alias action)(string[] ids)
{
    enforce(ids.length, "Select at least one task");
    foreach (id; ids)
    {
        auto task = Task.load(id);
        const lock = buildPath(task.dir, "busy");
        mkdir(lock);
        scope (exit) rmdir(lock);
        action(task);
    }
}

void prepare(string[] ids, bool inPlace) @safe
{
    enforce(!inPlace || ids.length == 1, "--in-place requires exactly one task");
    withTasks!((ref Task task) => task.prepare(inPlace))(ids);
}

void openBatch(string[] ids) @safe => withTasks!openTab(ids);

/// Return to an existing tab without ever issuing a launch request.
void focus(string id) @safe
{
    import std.algorithm : count;
    import std.process : environment, execute;

    const launch = loadFile!Launch(buildPath(taskDir(id), "launch.json"));
    const session = environment.get("ZELLIJ_SESSION_NAME");
    enforce(session.length && session == launch.session,
        "Attach to the recorded Zellij session first: " ~ launch.session);
    const name = "workos-" ~ id;
    enforce(launch.tab == name, "Unexpected tab name in launch receipt");
    const prefix = ["zellij", "--session", session, "action"];
    auto tabs = execute(prefix ~ "query-tab-names");
    enforce(tabs.status == 0, tabs.output);
    enforce(tabs.output.splitLines.count(name) == 1,
        "Expected exactly one tab named " ~ name ~ ". Inspect the session.");
    auto result = execute(prefix ~ ["go-to-tab-name", name]);
    enforce(result.status == 0, result.output);
}
