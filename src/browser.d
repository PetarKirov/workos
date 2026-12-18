module browser;

import dag : snapshot;
import records : encode;
import std.conv : text;
import std.datetime.systime : Clock;
import std.file : exists, mkdirRecurse, remove, rename, write;
import std.process : thisProcessID;
import std.stdio : writeln;
import std.string : replace;

/// Publish only after a complete snapshot has been encoded and written.
void exportDashboard() @safe
{
    enum path = ".work/dashboard.html";
    const json = encode(snapshot()).replace("<", "\\u003c");
    const page = header ~ Clock.currTime().toISOExtString() ~ body ~ json ~ footer;
    mkdirRecurse(".work");
    const staging = text(path, ".", thisProcessID, ".tmp");
    scope (failure) if (staging.exists) remove(staging);
    write(staging, page);
    rename(staging, path);
    writeln(path);
}

private enum header = q"HTML
<!doctype html>
<html lang="en">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
<title>WorkOS · Task graph</title>
<style>
* { box-sizing:border-box }
body { margin:0 auto; max-width:76rem; padding:clamp(1rem,4vw,4rem); background:#f6f7f3; color:#192e30; font:16px/1.5 system-ui,sans-serif }
header,nav,.row,.links { display:flex; align-items:center; flex-wrap:wrap; gap:.6rem }
header { justify-content:space-between; border-bottom:1px solid #c7d2ce; padding-bottom:1rem }
small,h2,.tag { font:600 .76rem/1.5 ui-monospace,monospace; letter-spacing:.06em; text-transform:uppercase }
small,h2,time,.muted { color:#526867 }
h1 { margin:.25rem 0 0; font-size:2rem; letter-spacing:-.04em }
nav { margin:1.6rem 0 }
button,input { font:inherit; border:1px solid #c7d2ce; color:inherit; border-radius:.5rem; background:white; padding:.45rem .8rem; overflow-wrap:anywhere }
button { cursor:pointer; text-align:left }
button:hover { border-color:#17615c }
button[aria-pressed=true] { background:#164843; color:white }
:focus-visible { outline:3px solid #17897b; outline-offset:2px }
input { flex:1; min-width:10rem }
main { display:grid; grid-template-columns:1.5fr 1fr; gap:1.5rem; align-items:start }
#rows { display:grid; gap:.45rem; max-height:65vh; overflow:auto; padding:.3rem }
.row { width:100%; padding:1rem; border-left:4px solid transparent }
.row[aria-current=true] { background:#e2f2eb; border-color:#43867c; border-left-color:#17615c }
strong { flex:1; min-width:7rem; overflow-wrap:anywhere }
.tag { background:#eef1f0; border-radius:.25rem; padding:.2rem .45rem }
.active { background:#d9ebff; color:#194c81 }
.blocked { background:#ffead0; color:#853a0d }
.done { background:#ceeedc; color:#15563e }
aside { padding:1.5rem; background:white; border:1px solid #d5ded9; border-radius:.75rem; overflow-wrap:anywhere }
h2 { margin:1.6rem 0 .6rem }
h3 { margin:0; font-size:1.4rem }
footer { margin-top:1.5rem; font-size:.9rem }
@media(max-width:720px) { main { grid-template-columns:1fr } #rows { max-height:40vh } }
</style>
<header><div><small>WorkOS / Local snapshot</small><h1>Task graph</h1></div><time>
HTML";

private enum body = q"HTML
</time></header>
<nav aria-label="Filter tasks"><input type="search" aria-label="Find a task" placeholder="Find a task"></nav>
<main><section aria-label="Tasks in dependency order" id="rows"></section>
<aside aria-label="Selected task" aria-live="polite"></aside></main>
<footer class="muted">Snapshot only. Run <code>workos web</code> again and reload to refresh.</footer>
<script id="snapshot" type="application/json">
HTML";

private enum footer = q"HTML
</script>
<script>
const data = JSON.parse(document.querySelector('#snapshot').textContent);
const nodes = data.nodes ?? [];
const byId = new Map(nodes.map(n => [n.id, n]));
const outgoing = new Map(nodes.map(n => [n.id, []]));
for (const n of nodes)
  for (const id of n.dependsOn ?? []) outgoing.get(id).push(n.id);

const nav = document.querySelector('nav');
const search = document.querySelector('input');
const rows = document.querySelector('#rows');
const detail = document.querySelector('aside');
const filters = new Map();
let filter = 'all';
let current = location.hash.slice(1);
function element(tag, label, style = '') {
  const el = document.createElement(tag);
  el.textContent = label;
  el.className = style;
  return el;
}
function choose(id) {
  current = id;
  location.hash = id;
  render();
  const active = rows.querySelector('[aria-current=true]');
  active?.focus({preventScroll:true});
  active?.scrollIntoView({block:'nearest'});
}
function relations(title, ids) {
  detail.append(element('h2', title + ' · ' + ids.length));
  const links = element('div', '', 'links');
  if (!ids.length) links.append(element('span', 'None', 'muted'));
  for (const id of ids) {
    const link = element('button', id + ' · ' + byId.get(id).status);
    link.onclick = () => {
      filter = 'all';
      search.value = '';
      choose(id);
    };
    links.append(link);
  }
  detail.append(links);
}
function render() {
  const q = search.value.trim().toLowerCase();
  const matches = nodes.filter(n => n.id.toLowerCase().includes(q));
  for (const [key, button] of filters) {
    button.textContent = key + '  ' + matches.filter(n => key === 'all' || n.status === key).length;
    button.setAttribute('aria-pressed', key === filter);
  }
  const visible = matches.filter(n => filter === 'all' || n.status === filter);
  const selected = visible.find(n => n.id === current) ?? visible[0];
  rows.replaceChildren();
  detail.replaceChildren();
  if (!selected) {
    rows.append(element('p', nodes.length ? 'No matching tasks.' : 'No tasks yet. Use workos init to get started.'));
    detail.hidden = true;
    return;
  }
  detail.hidden = false;
  for (const n of visible) {
    const row = element('button', '', 'row');
    row.append(element('strong', n.id), element('span', n.workspaceState, 'muted'),
               element('span', n.status, 'tag ' + n.status));
    row.setAttribute('aria-current', n === selected);
    row.onclick = () => choose(n.id);
    rows.append(row);
  }
  detail.append(element('h3', selected.id), element('span', selected.status + ' / ' + selected.workspaceState, 'muted'));
  relations('Needs', selected.dependsOn ?? []);
  relations('Needed by', outgoing.get(selected.id));
}
for (const key of ['all','pending','active','blocked','done']) {
  const button = element('button', key);
  button.onclick = () => { filter = key; render(); };
  filters.set(key, button);
  nav.append(button);
}
search.oninput = render;
window.onhashchange = () => {
  const id = location.hash.slice(1);
  if (id === current) return;
  current = id;
  filter = 'all';
  search.value = '';
  render();
};
render();
rows.querySelector('[aria-current=true]')?.scrollIntoView({block:'nearest'});
</script>
</html>
HTML";
