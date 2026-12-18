module progress;

import model : Progress;
import records : loadFile, save;
import std.algorithm : canFind;
import std.exception : enforce;
import std.file : exists;
import std.path : buildPath;
import std.stdio : writeln;
import workos : Task, withTasks;

private void validate(string status) @safe
{
    enforce(["pending", "active", "blocked", "done"].canFind(status),
        "Choose pending, active, blocked or done");
}

Progress readProgress(string dir) @safe
{
    const path = buildPath(dir, "progress.json");
    if (!path.exists)
        return Progress.init;
    auto record = loadFile!Progress(path);
    validate(record.status);
    return record;
}

void mark(string id, string status, string handoff) @safe
{
    validate(status);
    withTasks!((ref Task task) {
        auto record = readProgress(task.dir);
        record.status = status;
        if (handoff.length)
            record.handoff = handoff;
        save(buildPath(task.dir, "progress.json"), record);
        writeln(id, "\t", status);
    })([id]);
}
