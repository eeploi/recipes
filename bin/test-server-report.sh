#!/usr/bin/env bash
# The helper's server-report and server-usage on a whole server, as eeploi calls them: through sudo
# as the deploy user, after a good recipe-run kept the release's checks and probes. Each twice: each
# exits 0; the report's JSON parses, eeploi set the server up, every kept check ran and passed,
# every kept probe ran, ok or not-installed, with no line refused; the usage's JSON parses, with its
# disks, memory and swap; a secret is in no output; /etc, fail2ban and nginx are as they were.
# server-report --json is refused: the usage error, exit 64, nothing on stdout. The report is left in
# /root/server-report.json.
# For CI only, as root, in the server container. Reads the JSON with python3, which the image has.
# Usage: bin/test-server-report.sh [--secret TEXT]...
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C

secrets=()
while [ "$#" -gt 0 ]; do
  case "$1" in
    --secret) secrets+=("$2"); shift 2 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# shellcheck source=bin/helper-env.sh
. bin/helper-env.sh

fail=0
bad() { echo "server-report: $*"; fail=1; }
helper() { runuser -u deploy -- sudo -n /usr/local/sbin/eeploi-helper "$@"; }

state > "$tmp/before"
for run in 1 2; do
  for command in server-report server-usage; do
    out=$tmp/$command.$run
    rc=0
    helper "$command" > "$out" 2> "$out.err" || rc=$?
    [ "$rc" -eq 0 ] || { bad "$command, run $run: exit $rc"; cat "$out.err"; }
  done
done
# --json is no longer an option.
rc=0
helper server-report --json > "$tmp/flag" 2> "$tmp/flag.err" || rc=$?
[ "$rc" -eq 64 ] || bad "--json: exit $rc, not 64"
[ ! -s "$tmp/flag" ] || bad "--json: output on stdout"
grep -qx 'eeploi-helper: usage: server-report' "$tmp/flag.err" || bad "--json: no usage error"
state > "$tmp/after"
diff "$tmp/before" "$tmp/after" || bad "the reports changed /etc, fail2ban or nginx (above)"

# What is wrong in a JSON report, a line each; nothing when all is right. JSON that doesn't parse,
# or isn't an object, fails.
wrong='
import json, sys
try:
    r = json.load(open(sys.argv[1]))
except ValueError as e:
    sys.exit("does not parse: %s" % e)
if not isinstance(r, dict):
    sys.exit("not a JSON object")
def part(name):
    p = r.get(name)
    return p if isinstance(p, dict) else {}
checks, probes = part("checks"), part("probes")
results = lambda p: p.get("results") if isinstance(p.get("results"), list) else []
if r.get("setup") != "eeploi": print("setup %s" % r.get("setup"))
if checks.get("state") != "ran": print("checks %s: %s" % (checks.get("state"), checks.get("reason")))
if not results(checks): print("no checks")
for c in results(checks):
    if c.get("state") != "ok": print("check %s %s: %s" % (c.get("state"), c.get("path"), "; ".join(c.get("notes") or [])))
if probes.get("state") != "ran": print("probes %s: %s" % (probes.get("state"), probes.get("reason")))
if not results(probes): print("no probes")
for p in results(probes):
    if p.get("state") not in ("ok", "not-installed"): print("probe %s %s" % (p.get("name"), p.get("state")))
    if p.get("rejected") != 0: print("probe %s: %s lines refused" % (p.get("name"), p.get("rejected")))
'
# What is wrong in a usage report: memory and swap ok, in bytes; the disks ok or unknown (a
# container may have no filesystem of the types the helper lists), each disk with its mount and
# bytes, its inodes a number or null.
usage='
import json, sys
try:
    r = json.load(open(sys.argv[1]))
except ValueError as e:
    sys.exit("does not parse: %s" % e)
if not isinstance(r, dict):
    sys.exit("not a JSON object")
count = lambda v: isinstance(v, int) and not isinstance(v, bool) and v >= 0
part = lambda name: r.get(name) if isinstance(r.get(name), dict) else {}
for name in ("memory", "swap"):
    p = part(name)
    if p.get("state") != "ok": print("%s %s" % (name, p.get("state")))
    for key in ("total", "used", "available"):
        if not count(p.get(key)): print("%s %s: %r" % (name, key, p.get(key)))
disks = part("disks")
if disks.get("state") not in ("ok", "unknown"): print("disks %s" % disks.get("state"))
if not isinstance(disks.get("disks"), list): print("disks: no list")
for d in disks.get("disks") or []:
    if not isinstance(d, dict) or not isinstance(d.get("mount"), str):
        print("disk without a mount: %r" % d)
        continue
    for key in ("total", "used", "free"):
        if not count(d.get(key)): print("disk %s %s: %r" % (d["mount"], key, d.get(key)))
    for key in ("inodes_used", "inodes_free"):
        if d.get(key) is not None and not count(d.get(key)): print("disk %s %s: %r" % (d["mount"], key, d.get(key)))
'
for run in 1 2; do
  for command in server-report server-usage; do
    code=$wrong
    [ "$command" = server-report ] || code=$usage
    if ! out=$(python3 -I -c "$code" "$tmp/$command.$run" 2>&1); then bad "$command, run $run: $out"
    elif [ -n "$out" ]; then while IFS= read -r line; do bad "$command, run $run: $line"; done <<< "$out"
    fi
  done
done

for file in "$tmp"/server-report.[12] "$tmp"/server-usage.[12] "$tmp/flag"; do
  for secret in ${secrets[@]+"${secrets[@]}"}; do
    if grep -qF -- "$secret" "$file" "$file.err"; then bad "${file##*/}: shows the secret $secret"; fi
  done
done

# CI puts it in the job summary.
cp "$tmp/server-report.2" /root/server-report.json
[ "$fail" -eq 0 ] || exit 1
echo 'server-report ok'
