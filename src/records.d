module records;

import sparkles.wired.json.codec : readJSONFile, toJSON, writeJSONFile;
import sparkles.wired.policy : WireOptional;

struct TaskConfig
{
    string repo;
    string origin;
    string base;
    string branch;
    string[] agent;
}

struct Prepared
{
    string repo;
    string branch;
    string base;
    string commit;
    string workspace;
    bool inPlace;
}

struct Launch
{
    string session;
    string tab;
    string[] agent;
    string state;
    @WireOptional() string tabId;
}

T loadFile(T)(string path)
{
    auto result = readJSONFile!T(path);
    if (result.hasError)
        throw new Exception(result.error.toString());
    return result.value;
}

void save(T)(string path, const T value)
{
    auto result = writeJSONFile(value, path);
    if (result.hasError)
        throw new Exception(result.error.toString());
}

string encode(T)(const T value)
{
    auto result = toJSON(value);
    if (result.hasError)
        throw new Exception(result.error.toString());
    return result.value[].idup;
}
