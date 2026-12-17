module workos;

import sparkles.build_primitives.git_env : runGitStdout;
import std.algorithm : canFind, sort;
import std.ascii : isAlphaNum;
import std.exception : enforce;
import std.file : SpanMode, dirEntries, exists, getcwd, isDir, mkdir, mkdirRecurse,
    readText, rename, rmdir, write;
import std.json : JSONValue, parseJSON;
import std.path : absolutePath, buildNormalizedPath, baseName, buildPath;
import std.stdio : stderr, writeln;
import std.string : chomp, splitLines, strip;

enum usage = `workos init ID REPO [CLONE_URL]
workos list [--json]
workos plan ID...
workos prepare ID...
workos prepare --in-place ID
workos open ID...

Run from the WorkOS checkout. Edit .work/tasks/ID/{task.json,prompt.md}
before preparing. Each ID selects one workspace. No implicit batch.`;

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

void save(string path, JSONValue value) @safe
{
    write(path ~ ".tmp", value.toPrettyString ~ "\n");
    rename(path ~ ".tmp", path);
}

void initialize(string[] args) @safe
{
    enforce(args.length == 2 || args.length == 3, usage);
    enforce(args[1].length, "Specify a repository directory");
    const dir = taskDir(args[0]);
    mkdirRecurse(buildPath(getcwd(), ".work", "tasks"));
    enforce(!dir.exists, "Task already exists");
    mkdir(dir);
    JSONValue config;
    config["repo"] = args[1].absolutePath.buildNormalizedPath;
    config["origin"] = args.length == 3 ? args[2] : "";
    config["base"] = "HEAD";
    config["branch"] = "workos/" ~ args[0];
    config["agent"] = ["codex"];
    save(buildPath(dir, "task.json"), config);
    write(buildPath(dir, "prompt.md"), "");
    writeln(dir);
}

struct Task
{
    string id, dir, repo, origin, base, branch, workspace;
    string[] agent;

    string receipt() const @safe => buildPath(dir, "prepared.json");
    string prompt() const @safe => buildPath(dir, "prompt.md");

    static Task load(string id) @safe
    {
        Task t;
        t.id = id;
        t.dir = taskDir(id);
        auto config = parseJSON(readText(buildPath(t.dir, "task.json")));
        enforce(config["repo"].str.length, "Empty repository path");
        t.repo = config["repo"].str.absolutePath.buildNormalizedPath;
        t.origin = config["origin"].str;
        t.base = config["base"].str;
        t.branch = config["branch"].str;
        foreach (arg; config["agent"].arrayNoRef)
        {
            enforce(!arg.str.canFind('\0'), "Invalid agent argument");
            t.agent ~= arg.str;
        }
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
        auto record = parseJSON(readText(receipt));
        enforce(record["repo"].str == repo && record["branch"].str == branch &&
            record["base"].str == base, "Workspace settings changed after preparation");
        if (record["inPlace"].boolean)
            workspace = repo;
        enforce(record["workspace"].str == workspace, "Workspace moved");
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
                auto prior = parseJSON(readText(path));
                enforce(prior["workspace"].str != repo,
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

        JSONValue record;
        record["repo"] = repo;
        record["branch"] = branch;
        record["base"] = base;
        record["commit"] = commit;
        record["workspace"] = workspace;
        record["inPlace"] = inPlace;
        save(receipt, record);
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

void listTasks(bool json) @safe
{
    JSONValue[] records;
    foreach (id; taskIds())
    {
        const dir = taskDir(id);
        JSONValue record;
        record["id"] = id;
        record["dir"] = dir;
        string state = "draft";
        foreach (kind; ["task", "prepared", "launch"])
        {
            const path = buildPath(dir, kind ~ ".json");
            if (!path.exists)
                continue;
            auto data = parseJSON(readText(path));
            record[kind] = data;
            if (kind == "prepared")
                state = "prepared";
            if (kind == "launch")
                state = data["state"].str;
        }
        record["state"] = state;
        if (json)
            records ~= record;
        else
            writeln(id, "\t", state, "\t", dir);
    }
    if (json)
        writeln(JSONValue(records).toPrettyString);
}

int main(string[] args) @safe
{
    try
    {
        if (args.length == 1 || args[1] == "--help")
        {
            writeln(usage);
            return 0;
        }
        enforce(exists("flake.nix") && exists("src/workos.d"), "Run in the WorkOS checkout root");
        const command = args[1];
        auto ids = args[2 .. $];
        if (command == "init")
            initialize(ids);
        else if (command == "list" && (!ids.length || ids == ["--json"]))
            listTasks(ids.length != 0);
        else
        {
            const inPlace = command == "prepare" && ids.length && ids[0] == "--in-place";
            if (inPlace)
                ids = ids[1 .. $];
            enforce(ids.length && (!inPlace || ids.length == 1), usage);
            foreach (id; ids)
            {
                auto task = Task.load(id);
                if (command == "plan")
                {
                    if (task.receipt.exists)
                        task.restore();
                    writeln(id, "  ", task.repo.exists ? "local" : "missing", "  ", task.repo,
                        "  ", task.base, " -> ", task.branch, "  ", task.workspace,
                        "  ", task.agent, "  ", task.prompt);
                    continue;
                }
                enforce(command == "prepare" || command == "open", usage);
                const lock = buildPath(task.dir, "busy");
                mkdir(lock);
                scope (exit) rmdir(lock);
                if (command == "prepare")
                    task.prepare(inPlace);
                else
                    openTab(task);
            }
        }
        return 0;
    }
    catch (Exception e)
    {
        (() @trusted => stderr.writeln("workos: ", e.msg))();
        return 1;
    }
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
    JSONValue launch;
    launch["session"] = session;
    launch["tab"] = name;
    launch["agent"] = task.agent;
    launch["state"] = "requested";
    save(marker, launch);

    const message = "Read the task brief at " ~ task.prompt ~
        " and follow it in the current workspace. Ask me if you cannot read it.";
    auto result = execute(prefix ~ ["new-tab", "--name", name, "--cwd", task.workspace, "--"]
        ~ task.agent ~ message);
    enforce(result.status == 0, result.output);
    launch["state"] = "tab-created";
    launch["tabId"] = result.output.chomp;
    save(marker, launch);
    writeln(task.id, " opened ", session, "/", name);
}
