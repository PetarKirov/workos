module dag;

import model : Node, Snapshot, TaskConfig;
import overview : readReceipts;
import records : encode, loadFile;
import sparkles.build_primitives.task.graph : IndexEdge, stableTopologicalOrder;
import std.algorithm : sort;
import std.exception : enforce;
import std.path : buildPath;
import std.stdio : writeln;
import std.string : join;
import workos : taskIds;

/// All presentation data is owned. No repository probes or terminal calls.
Snapshot snapshot() @safe
{
    const ids = taskIds();
    enforce(ids.length <= uint.max, "Too many tasks");
    uint[string] index;
    foreach (i, id; ids)
        index[id] = cast(uint) i;

    Node[] nodes;
    IndexEdge[] edges;
    foreach (id; ids)
    {
        auto row = readReceipts(id);
        auto deps = loadFile!TaskConfig(buildPath(row.dir, "task.json")).dependsOn;
        deps.sort();
        foreach (i, dep; deps)
        {
            enforce(dep in index, id ~ " requires missing task " ~ dep);
            enforce(i == 0 || dep != deps[i - 1], id ~ " repeats prerequisite " ~ dep);
            edges ~= IndexEdge(index[dep], index[id]);
        }
        nodes ~= Node(id: id, workspaceState: row.state, status: row.progress.status, dependsOn: deps);
    }

    auto order = stableTopologicalOrder(ids.length, edges);
    if (!order.acyclic)
    {
        string[] cycle;
        foreach (i; order.cycle)
            cycle ~= ids[i];
        cycle ~= cycle[0];
        throw new Exception("Dependency cycle (prerequisite -> dependent): " ~ cycle.join(" -> "));
    }

    Snapshot result;
    foreach (i; order.order)
        result.nodes ~= nodes[i];
    return result;
}

void showGraph(bool json) @safe
{
    const graph = snapshot();
    if (json)
        writeln(encode(graph));
    else
        foreach (node; graph.nodes)
            writeln(node.id, "\t", node.workspaceState, "\t", node.status, "\t", node.dependsOn.join(", "));
}
