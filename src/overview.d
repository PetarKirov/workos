module overview;

import records : Launch, Prepared, encode, loadFile;
import sparkles.wired.policy : WireOptional;
import std.file : exists;
import std.json : JSONValue; // wired's opaque passthrough type preserves fork-defined task fields
import std.path : buildPath;
import std.stdio : writeln;
import std.typecons : Nullable;
import workos : taskDir, taskIds;

struct TaskRow
{
    string id;
    string dir;
    string state;
    JSONValue task;
    @WireOptional() Nullable!Prepared prepared;
    @WireOptional() Nullable!Launch launch;
}

TaskRow readReceipts(string id) @safe
{
    TaskRow row;
    row.id = id;
    row.dir = taskDir(id);
    row.state = "draft";
    const prepared = buildPath(row.dir, "prepared.json");
    if (prepared.exists)
    {
        row.prepared = loadFile!Prepared(prepared);
        row.state = "prepared";
    }
    const launch = buildPath(row.dir, "launch.json");
    if (launch.exists)
    {
        row.launch = loadFile!Launch(launch);
        row.state = row.launch.get.state;
    }
    return row;
}

void listTasks(bool json) @safe
{
    TaskRow[] rows;
    foreach (id; taskIds())
    {
        auto row = readReceipts(id);
        row.task = loadFile!JSONValue(buildPath(row.dir, "task.json"));
        if (json)
            rows ~= row;
        else
            writeln(row.id, "\t", row.state, "\t", row.dir);
    }
    if (json)
        writeln(encode(rows));
}
