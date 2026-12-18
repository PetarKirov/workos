module terminal;

import dag : snapshot;
import model : Snapshot;
import std.conv : text;
import std.exception : enforce;
import std.process : Config, spawnProcess, wait;
import std.stdio : File, writeln;
import std.string : chomp, join, strip;
import workos : focus, openBatch, plan, prepare;

private struct Selection
{
    string key;
    string[] ids;
}

private Selection pick(const ref Snapshot graph, string current) @safe
{
    // Keep the preview independent of task files and executable configuration.
    auto rows = File.tmpfile();
    auto result = File.tmpfile();
    string[][string] dependents;
    foreach (ref node; graph.nodes)
        foreach (dep; node.dependsOn)
            dependents[dep] ~= node.id;

    size_t position = 1;
    foreach (i, ref node; graph.nodes)
    {
        if (node.id == current)
            position = i + 1;
        auto outgoing = node.id in dependents;
        rows.writeln(node.id, "\t", node.status, "\t", node.workspaceState, "\t",
            node.dependsOn.length ? node.dependsOn.join(", ") : "none", "\t",
            outgoing ? (*outgoing).join(", ") : "none");
    }
    rows.rewind();
    auto args = ["fzf", "--multi", "--no-sort", "--sync", "--delimiter=\\t",
        "--with-nth=1..3", "--accept-nth=1", "--layout=reverse", "--border",
        "--prompt=WorkOS > ", "--bind=load:pos(" ~ text(position) ~ ")",
        "--header=Tab select   Enter review   F2 focus   F5 refresh   Esc exit",
        "--expect=enter,f2,f5", "--preview-window=down,8,wrap",
        "--preview=printf '%s   %s   %s\\n\\nNeeds       %s\\nNeeded by   %s\\n' {1} {2} {3} {4} {5}"];
    const status = wait(spawnProcess(args, rows, result,
        env: ["FZF_DEFAULT_OPTS": "", "FZF_DEFAULT_OPTS_FILE": ""],
        config: Config.retainStdout));
    if (status == 130 || status == 1)
        return Selection.init;
    enforce(status == 0, "Task picker failed");
    result.rewind();
    Selection selection;
    selection.key = result.readln().chomp;
    bool[string] selected;
    foreach (line; result.byLineCopy())
        selected[line] = true;
    // Keep the snapshot's prerequisite order even for reverse selections.
    foreach (ref node; graph.nodes)
        if (node.id in selected)
            selection.ids ~= node.id;
    enforce(selection.ids.length == selected.length, "Unrecognized task selection");
    return selection;
}

void dashboard() @safe
{
    auto input = File("/dev/tty", "r");
    auto output = File("/dev/tty", "w");
    string current;
    while (true)
    {
        auto graph = snapshot();
        if (!graph.nodes.length)
        {
            writeln("No tasks yet. Create one with workos init ID REPO.");
            return;
        }
        auto selection = pick(graph, current);
        if (!selection.key.length)
            return;
        auto ids = selection.ids;
        if (ids.length)
            current = ids[0];
        if (selection.key == "f5" || !ids.length)
            continue;
        if (selection.key == "f2")
        {
            enforce(ids.length == 1, "Focus one task at a time");
            focus(current);
            return;
        }

        plan(ids);
        output.write("\nSelected ", ids.join(", "), ". Type prepare or open, Enter to go back: ");
        output.flush();
        auto answer = input.readln();
        if (!answer.length)
            return;
        switch (answer.strip)
        {
            case "prepare": prepare(ids, false); break;
            case "open": openBatch(ids); break;
            default: continue;
        }
        writeln("Press Enter to return to the graph.");
        if (!input.readln().length)
            return;
    }
}
