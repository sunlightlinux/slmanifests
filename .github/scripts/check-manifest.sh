#!/bin/sh
# Checks default.xml. Run it from the repository root.
#
#   .github/scripts/check-manifest.sh          offline: form, README
#   .github/scripts/check-manifest.sh --sync   a real, shallow `repo sync`
#
# --sync needs `repo`, `git` and the network; it works in a temporary
# directory and leaves the checkout alone.
set -eu

manifest=default.xml
[ -f "$manifest" ] || { echo "run this from the repository root" >&2; exit 2; }

if [ "${1:-}" != --sync ]; then
  exec python3 - "$manifest" README.md <<'PY'
import re, sys
import xml.etree.ElementTree as ET

manifest, readme = sys.argv[1], sys.argv[2]
errors = []
def bad(msg):
    errors.append(msg)

try:
    root = ET.parse(manifest).getroot()
except ET.ParseError as e:
    sys.exit(f"{manifest}: not well-formed XML: {e}")

remotes = root.findall("remote")
if len(remotes) != 1:
    bad(f"expected one <remote>, found {len(remotes)}")
for r in remotes:
    if not r.get("fetch", "").startswith("https://"):
        bad(f"remote {r.get('name')}: fetch must be an https:// URL, is {r.get('fetch')!r}")

default = root.find("default")
if default is None or default.get("revision") != "main":
    bad("<default> must set revision=\"main\"")

projects = root.findall("project")
names, paths = {}, {}
for p in projects:
    name, path = p.get("name"), p.get("path")
    if not name or not path:
        bad(f"a <project> without name or path: {p.attrib}")
        continue
    if name in names:
        bad(f"project {name} is listed twice")
    if path in paths:
        bad(f"path {path} is used by {paths[path]} and {name}")
    names[name], paths[path] = path, name
    if path.startswith("/") or ".." in path.split("/"):
        bad(f"project {name}: path {path!r} leaves the tree")
    rev = p.get("revision", "")
    if re.fullmatch(r"[0-9a-f]{40}|[0-9a-f]{64}", rev):
        bad(f"project {name} is pinned to a SHA; default.xml tracks branches "
            "(a pinned snapshot belongs in release-<tag>.xml)")
for a in paths:
    for b in paths:
        if a != b and b.startswith(a + "/"):
            bad(f"path {b} ({paths[b]}) is inside path {a} ({paths[a]})")

# The README's Projects table: | [name](url) | `path` | ...
table = {}
for line in open(readme, encoding="utf-8"):
    m = re.match(r"\|\s*\[([^\]]+)\]\(https://github\.com/[^)]+\)\s*\|\s*`([^`]+)`\s*\|", line)
    if m:
        table[m.group(1)] = m.group(2)
for name, path in names.items():
    if name not in table:
        bad(f"{readme}: the Projects table has no row for {name}")
    elif table[name] != path:
        bad(f"{readme}: {name} is at `{table[name]}` in the table, {path} in {manifest}")
for name in table:
    if name not in names:
        bad(f"{readme}: the Projects table lists {name}, which {manifest} does not")

if errors:
    for e in errors:
        print(f"FAIL: {e}")
    sys.exit(1)
print(f"ok: {len(projects)} projects, {manifest} and {readme} agree")
PY
fi

command -v repo >/dev/null || { echo "repo is not installed" >&2; exit 2; }
here=$(pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# `repo init` wants a branch of a git repository; a pull request's
# checkout is a detached HEAD. So the file as it is here, uncommitted
# edits included, goes into a one-commit repository of its own.
mkdir "$work/manifest" "$work/tree"
cp "$manifest" "$work/manifest/"
git -C "$work/manifest" init -q -b main
git -C "$work/manifest" -c user.name=check -c user.email=check@invalid \
  add "$manifest"
git -C "$work/manifest" -c user.name=check -c user.email=check@invalid \
  commit -q -m "manifest under test"

cd "$work/tree"
repo init -q -u "$work/manifest" -b main --depth=1 </dev/null
status=0
repo sync -c --no-tags -j4 </dev/null || status=$?

# Say which projects are missing, whatever repo printed above.
missing=0
for path in $(python3 -c '
import sys, xml.etree.ElementTree as ET
for p in ET.parse(sys.argv[1]).getroot().findall("project"):
    print(p.get("path"))' "$here/$manifest"); do
  if [ -d "$path" ] && [ -n "$(ls -A "$path")" ]; then
    echo "ok: $path"
  else
    echo "FAIL: $path was not fetched"
    missing=$((missing + 1))
  fi
done
if [ "$status" -ne 0 ] || [ "$missing" -ne 0 ]; then
  echo "FAIL: repo sync exited $status, $missing project(s) missing"
  exit 1
fi
echo "ok: repo sync fetched every project"
