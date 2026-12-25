#!/usr/bin/env bash
# Runs each always step from markers that the OS folder's lists hold twice, then its check, as root
# in a throwaway container: a step that is safe on a live server leaves /etc the same on a second
# run, and fails no unit. OS is the OS folder: RECIPES_OS, or the only one there is
# (bin/os-folders.sh). For CI only.
# Usage: bin/run-twice.sh [FILE...]   those steps instead of the always ones
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=bin/os-folders.sh
. bin/os-folders.sh
os=$(os_folder) || exit 2

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# shellcheck source=bin/helper-env.sh
. bin/helper-env.sh

failed() { systemctl list-units --state=failed --plain --no-legend | awk '{ print $1 }' | LC_ALL=C sort; }

fail=0
while read -r file; do
  if ! bin/render.sh --step "$file" > "$tmp/step" || ! bin/render.sh --check "$file" > "$tmp/check"; then
    echo "$file: does not render"
    fail=1
    continue
  fi
  failed > "$tmp/failed.before"
  for run in 1 2; do
    if ! as_helper "$tmp/step"; then
      echo "$file: run $run failed"
      fail=1
      continue 2
    fi
    bin/etc-state.sh > "$tmp/etc.$run"
  done
  new=$(failed | LC_ALL=C comm -13 "$tmp/failed.before" - | paste -sd ' ' -)
  if [ -n "$new" ]; then
    echo "$file: left failed: $new"
    # Why each one failed, for the CI log.
    for unit in $new; do
      systemctl status --no-pager -l "$unit" || true
      journalctl -b --no-pager -n 40 -u "$unit" || true
    done
    fail=1
  elif ! diff "$tmp/etc.1" "$tmp/etc.2"; then
    echo "$file: the second run changed /etc"
    fail=1
  elif as_helper "$tmp/check"; then
    echo "$file: twice, check ok"
  else
    echo "$file: check failed after two runs"
    fail=1
  fi
done < <(if [ "$#" -gt 0 ]; then printf '%s\n' "$@"; else
  awk 'NR == FNR { if ($0 !~ /^(#|$)/) listed[$0] = 1; next } $1 == "always" && ($2 in listed) { print $2 }' \
    <(cat "$os/steps" "$os/bootstrap") markers
fi)

exit "$fail"
