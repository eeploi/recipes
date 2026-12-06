#!/usr/bin/env bash
# Stands in for eeploi-helper's first-boot in CI, until the helper release CI pins has it: runs the
# steps of the release from this tree as the helper does at a first boot, each as a script of its
# own (bin/render.sh --release-step) from /, with a clean environment and no stdin, its output on
# stderr; after a failed step the rest don't run. Then every check. Exit 0 when all went well, 1
# when a step or a check failed. Downloads and verifies nothing, and writes no state: that is the
# helper's own part, tested on its own. For CI only.
# Usage: bin/first-boot.sh VERSION PROVIDER
set -euo pipefail
cd "$(dirname "$0")/.."
[ "$#" -eq 2 ] || { echo "Usage: bin/first-boot.sh VERSION PROVIDER" >&2; exit 64; }

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
skip=" $(awk -v p="$2" '$1 == p && $2 == "without" { for (i = 3; i <= NF; i++) printf "%s ", $i }' providers) "

echo "first-boot $1 $2 (bin/first-boot.sh)"
failed=0
while read -r step; do
  case "$skip" in *" $step "*) continue ;; esac
  if [ "$failed" -eq 1 ]; then echo "step skipped $step"; continue; fi
  bin/render.sh --release-step "$step" > "$tmp/step.sh"
  if (cd / && exec env -i PATH="$PATH" HOME=/root LC_ALL=C TMPDIR=/tmp /bin/bash "$tmp/step.sh") < /dev/null >&2; then
    echo "step ran $step"
  else
    echo "step failed $step"
    failed=1
  fi
done < <(grep -E '/[0-9]{2}-[^/]*\.sh$' ubuntu-26.04/steps)

checks=0
bin/render.sh --checks > "$tmp/checks.sh"
(cd / && exec env -i PATH="$PATH" HOME=/root LC_ALL=C TMPDIR=/tmp /bin/bash "$tmp/checks.sh") < /dev/null || checks=1
if [ "$failed" -eq 0 ] && [ "$checks" -eq 0 ]; then echo 'result ok'; exit 0; fi
echo 'result failed'
exit 1
