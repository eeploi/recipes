#!/usr/bin/env bash
# Runs each probe in OS/probes twice, as root, as the helper runs it, and fails one that
# exits non-zero, writes to stderr, prints a line that is not "<key> <value>" (key a-z, 0-9, _ and
# -; value printable, no space at its end), prints a secret, or changes /etc, fail2ban or nginx.
# OS is the OS folder: RECIPES_OS, or the only one there is (bin/os-folders.sh).
# Its --safe gives names only, one per line, nothing on stderr. For CI only.
# Usage: bin/test-probes.sh [--secret TEXT]... [--expect NAME:REGEX]... [--empty-except NAME,...]
#   --secret TEXT            TEXT is in no probe's output, stdout or stderr
#   --expect NAME:REGEX      a line of probe NAME (its file name without NN- and .probe.sh) matches
#   --empty-except NAME,...  every other probe prints nothing: its software is not there
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
# shellcheck source=bin/os-folders.sh
. bin/os-folders.sh
os=$(os_folder) || exit 2

secrets=()
expects=()
empty_except=
while [ "$#" -gt 0 ]; do
  case "$1" in
    --secret) secrets+=("$2"); shift 2 ;;
    --expect) expects+=("$2"); shift 2 ;;
    --empty-except) empty_except=",$2,"; shift 2 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# shellcheck source=bin/helper-env.sh
. bin/helper-env.sh

fail=0
bad() { echo "$1: $2"; fail=1; }
state > "$tmp/before"
while IFS= read -r file; do
  name=${file##*/}
  name=${name#[0-9][0-9]-}
  name=${name%.probe.sh}
  # Both runs' output is checked; the second is shown.
  : > "$tmp/$name.all"
  for run in 1 2; do
    rc=0
    as_helper "$PWD/$file" > "$tmp/$name.out" 2> "$tmp/$name.err" || rc=$?
    [ "$rc" -eq 0 ] || bad "$file" "exits $rc (run $run)"
    [ ! -s "$tmp/$name.err" ] || { bad "$file" "writes to stderr (run $run):"; cat "$tmp/$name.err"; }
    cat "$tmp/$name.out" "$tmp/$name.err" >> "$tmp/$name.all"
  done
  echo "== $name"
  cat "$tmp/$name.out"
  if grep -vnE '^[a-z][a-z0-9_-]* [[:print:]]*[^[:space:]]$' "$tmp/$name.all"; then bad "$file" "prints the lines above, not <key> <value>"; fi
  for secret in ${secrets[@]+"${secrets[@]}"}; do
    if grep -qF -- "$secret" "$tmp/$name.all"; then bad "$file" "prints the secret $secret"; fi
  done
  if [ -n "$empty_except" ] && [[ $empty_except != *",$name,"* ]] && [ -s "$tmp/$name.out" ]; then
    bad "$file" "prints lines without its software"
  fi
  for expect in ${expects[@]+"${expects[@]}"}; do
    [ "${expect%%:*}" = "$name" ] || continue
    grep -qE -- "${expect#*:}" "$tmp/$name.out" || bad "$file" "no line matches ${expect#*:}"
  done
  rc=0
  as_helper "$PWD/$file" --safe > "$tmp/$name.safe" 2> "$tmp/$name.err" || rc=$?
  [ "$rc" -eq 0 ] || bad "$file" "--safe exits $rc"
  [ ! -s "$tmp/$name.err" ] || bad "$file" "--safe writes to stderr"
  if grep -vnE '^[^[:space:]]+$' "$tmp/$name.safe"; then bad "$file" "--safe prints the lines above, not one name each"; fi
done < <(grep -vE '^(#|$)' "$os/probes")
state > "$tmp/after"
diff "$tmp/before" "$tmp/after" || bad probes "changed the server"

# Every --expect names a probe in the list.
for expect in ${expects[@]+"${expects[@]}"}; do
  [ -f "$tmp/${expect%%:*}.out" ] || bad "--expect $expect" "names no probe"
done

[ "$fail" -eq 0 ] && echo "probes ok"
exit "$fail"
