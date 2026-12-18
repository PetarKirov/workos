module overview;

import model : Launch, Prepared, TaskRow;
import progress : readProgress;
import records : encode, loadFile;
import std.exception : enforce;
import std.file : exists;
import std.path : buildPath;
import std.stdio : writeln;
import workos : taskDir, taskIds;

TaskRow readReceipts(string id) @safe
{
    TaskRow row;
    row.id = id;
    row.dir = taskDir(id);
    row.progress = readProgress(row.dir);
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
        enforce(row.launch.get.state == "requested" || row.launch.get.state == "tab-created",
            "Unknown launch state for " ~ id);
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
        row.task = loadFile!(typeof(row.task))(buildPath(row.dir, "task.json"));
        if (json)
            rows ~= row;
        else
            writeln(row.id, "\t", row.state, "\t", row.progress.status, "\t", row.dir);
    }
    if (json)
        writeln(encode(rows));
}
