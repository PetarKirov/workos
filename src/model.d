/// WorkOS data contracts. Change these declarations in your fork.
/// File I/O lives in records.d. Command options live in cli.d.
module model;

import sparkles.wired.policy : WireOptional;
import std.json : JSONValue;
import std.typecons : Nullable;

/// task.json. Use @WireOptional() for additions older files may omit.
struct TaskConfig
{
    string repo;
    string origin;
    string base;
    string branch;
    string[] agent;
    @WireOptional() string[] dependsOn;
}

/// prepared.json
struct Prepared
{
    string repo;
    string branch;
    string base;
    string commit;
    string workspace;
    bool inPlace;
}

/// launch.json. A request may have no tab ID yet.
struct Launch
{
    string session;
    string tab;
    string[] agent;
    string state;
    @WireOptional() string tabId;
}

/// progress.json. Owned by the user, independent of workspace receipts.
struct Progress
{
    string status = "pending";
    @WireOptional() string handoff;
}

/// Switch to TaskConfig for a closed, typed list projection.
alias ListedTask = JSONValue;

/// list --json. Wired passes the source document through without requiring
/// a declaration for every fork-specific field. Never read keys from it.
struct TaskRow
{
    string id;
    string dir;
    string state;
    ListedTask task;
    Progress progress;
    @WireOptional() Nullable!Prepared prepared;
    @WireOptional() Nullable!Launch launch;
}

/// graph --json exposes only the fields needed to draw the graph.
struct Node
{
    string id;
    string workspaceState;
    string status;
    string[] dependsOn;
}

struct Snapshot
{
    uint schemaVersion = 2;
    Node[] nodes;
}
