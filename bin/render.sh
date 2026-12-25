#!/usr/bin/env bash
# Prints what a server runs, with example values, for CI and for a look.
# - With no option, the whole first boot as one script, so shellcheck sees the code as it runs: the
#   user data (OS/bootstrap), with its call to eeploi-helper (first-boot/run.sh) replaced by the
#   values and the steps of the release (OS/steps) in order, an empty line between each file.
#   OS is the OS folder (bin/os-folders.sh): RECIPES_OS, or the only one there is.
# - --bootstrap: the user data, as eeploi renders it.
# - --release-step FILE: one step of the release as eeploi-helper runs it at a first boot: start.sh,
#   the values, first-boot/start.sh, then the step under set -euo pipefail, with only the values the
#   helper fills.
# - --step FILE: start.sh, the values and that one step, to run on its own (bin/run-twice.sh). An
#   always step gets only the values the helper fills on a live server (any other is left over); any
#   other step also gets the first boot's values as plain variables, in place of first-boot/start.sh,
#   so it runs without first-boot.conf and never reports to eeploi.
# - --checks: the values, then the check of each step, each on its own, as one script.
# - --check FILE: as --checks, with only that step's check.
# A {name} alone on a line stands for lines eeploi renders itself and is left out (an empty line).
# The example values: deploy, port 10022, PHP 8.5 (RENDER_PHP sets another), MariaDB
# (RENDER_DATABASE sets another, as first-boot.conf names it, or none), provider example, release
# 99.0.0, an example admin user (owner) with a throwaway key and the SHA-512 hash of "password",
# documentation addresses for eeploi's own and Cloudflare's. RENDER_REPORT_URL sets the report URL,
# RENDER_TRUSTED_IPS eeploi's addresses (step 6's own tests try others) and RENDER_ADMIN=none leaves
# out the admin user, all for CI. {version}
# is the OS folder's VERSION_ID, as the helper fills it from os-release.
# The user data gets the first boot's values as eeploi gives them: the whole first-boot.conf as one
# base64 string ({values}).
# Usage: bin/render.sh [--bootstrap | --release-step FILE | --step FILE | --checks | --check FILE]
# D-33: the user data, then the release.
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=bin/os-folders.sh
. bin/os-folders.sh
os=$(os_folder) || exit 2

mode=${1:-}
step=${2:-}
case "$mode" in --release-step | --step | --check) [ -f "$step" ] || { echo "$mode needs a step file" >&2; exit 2; } ;; esac

left=0
php=${RENDER_PHP:-8.5}
[[ $php =~ ^[0-9]\.[0-9]$ ]] || { echo "RENDER_PHP is no PHP version: $php" >&2; exit 2; }
database=${RENDER_DATABASE-mariadb-server}
[[ $database =~ ^(mariadb-server|mysql-server|postgresql)?$ ]] || { echo "RENDER_DATABASE is no database first-boot.conf takes: $database" >&2; exit 2; }

report_url=${RENDER_REPORT_URL:-https://eeploi.example/report}
trusted_ips=${RENDER_TRUSTED_IPS-203.0.113.10 2001:db8::10/128}
ranges='192.0.2.0/24 198.51.100.0/24'
deploy_key='ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIEmC/f+J4ZMdKp4Jy37bThWozo62Xuw9SsDXSxvbt3E eeploi@eeploi.example'
admin_user=owner
admin_key='ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIEmC/f+J4ZMdKp4Jy37bThWozo62Xuw9SsDXSxvbt3E owner@laptop.example'
# shellcheck disable=SC2016 # a crypt hash, not an expansion
admin_hash='$6$exampleexample$Ox2TRf0.q3KVDMIFVBE4dniCf5I4OV7qOoQtxlUuWEQJD/CxHjmmU0LqZ8BY.ytqoNvVpOQc.zPxLujzP4ut6/'
[ "${RENDER_ADMIN:-}" != none ] || admin_user='' admin_key='' admin_hash=''

# The first boot's values file, as eeploi writes it: one KEY=value a line.
first_boot_conf() {
  printf 'REPORT_URL=%s\nRECIPES_VERSION=99.0.0\nPROVIDER=example\nDEPLOY_USER=deploy\nSSH_PORT=10022\nPHP=%s\n' "$report_url" "$php"
  printf 'DEPLOY_KEY=%s\nTRUSTED_IPS=%s\nRANGES=%s\nDATABASE=%s\n' "$deploy_key" "$trusted_ips" "$ranges" "$database"
  printf 'ADMIN_USER=%s\nADMIN_KEY=%s\nADMIN_HASH=%s\n' "$admin_user" "$admin_key" "$admin_hash"
}
values_b64=$(first_boot_conf | base64 | tr -d '\n')

# The values the helper fills, on a live server and in the release at a first boot: the only ones in
# --step of an always step and in --release-step. bin/check-layout.sh renders each always step with
# --step, so this is the one list of them.
helper_values="s/\{user\}/deploy/g; s/\{port\}/10022/g; s/\{php\}/$php/g; s/\{version\}/${os#*-}/g; s/\{name\}/shop.example/g"

# --step on a step that isn't always: the first boot's values, as first-boot/start.sh leaves them.
helper_only=0
if [ "$mode" = --release-step ]; then helper_only=1; fi
if [ "$mode" = --step ] && awk -v f="$step" '$1 == "always" && $2 == f { found = 1 } END { exit !found }' markers; then helper_only=1; fi

render() {
  local out
  if [ "$helper_only" -eq 1 ]; then
    out=$(sed -E -e "$helper_values" "$1")
  else
    out=$(sed -E -e 's/^\{[a-z_]+\}$//' -e "$helper_values" -e "s|\\{values\\}|$values_b64|g" "$1")
  fi
  printf '%s\n' "$out"
  # A {name} left over is a value this script doesn't know. ${name} and $x{name} are bash.
  # shellcheck disable=SC2016 # the $ is in a regex
  while IFS= read -r placeholder; do
    echo "$1: $placeholder is not replaced" >&2
    left=1
  done < <(grep -oE '(^|[^$A-Za-z0-9_])\{[a-z_]+\}' <<< "$out" | grep -oE '\{[a-z_]+\}' || true)
}

first=1
emit() {
  [ "$first" -eq 1 ] || echo
  first=0
  render "$1"
}

# entries LIST: its files, without comments and empty lines.
entries() { grep -vE '^(#|$)' "$1" || true; }

# The files the release runs in front of each step: the entries of its list that are no step.
release_start() { entries "$os/steps" | grep -vE '/[0-9]{2}-[^/]*\.sh$'; }

if [ "$mode" = --release-step ]; then
  while IFS= read -r file; do emit "$file"; done < <(release_start)
  echo
  echo 'set -euo pipefail'
  render "$step"
  exit "$left"
fi

if [ "$mode" = --step ]; then
  for file in stack/start.sh stack/values.sh; do emit "$file"; done
  if [ "$helper_only" -eq 0 ]; then
    # shellcheck disable=SC2016 # printed for the step's shell
    printf '\n# The first boot'\''s values, in place of first-boot/start.sh (bin/render.sh --step).\nexport HOME=/root COMPOSER_HOME=/root/.config/composer\n'
    while IFS= read -r line; do
      case "$line" in ADMIN_*) continue ;; esac
      printf '%s=%q\n' "${line%%=*}" "${line#*=}"
    done < <(first_boot_conf)
    echo "ADMIN_USER='' ADMIN_KEY='' ADMIN_HASH=''"
  fi
  emit "$step"
  exit "$left"
fi

if [ "$mode" = --bootstrap ]; then
  while IFS= read -r file; do emit "$file"; done < <(entries "$os/bootstrap")
  exit "$left"
fi

# Each check runs in its own subshell under set -e, so any line that fails fails it, and says so
# on its own, with the command that failed.
if [ "$mode" = --checks ] || [ "$mode" = --check ]; then
  found=0
  echo '#!/usr/bin/env bash'
  render stack/values.sh
  cat <<'HEAD'
fail=0
result() { if [ "$1" -eq 0 ]; then echo "ok $2"; else echo "failed $2"; fail=1; fi; }
HEAD
  while IFS= read -r file; do
    [ "$mode" = --checks ] || [ "$file" = "$step" ] || continue
    check=${file%.sh}.check.sh
    [ -f "$check" ] || continue
    found=1
    cat <<'OPEN'

(
set -euo pipefail
trap 'echo "  $BASH_COMMAND" >&2' ERR
OPEN
    render "$check"
    echo "); result \$? $check"
  done < <({ entries "$os/bootstrap"; entries "$os/steps"; } | awk '!seen[$0]++')
  [ "$mode" != --check ] || [ "$found" -eq 1 ] || { echo "$step has no check in $os/bootstrap or steps" >&2; exit 2; }
  # shellcheck disable=SC2016 # the $ is for the checks script
  echo 'exit "$fail"'
  exit "$left"
fi

[ -z "$mode" ] || { echo "Usage: bin/render.sh [--bootstrap | --release-step FILE | --step FILE | --checks | --check FILE]" >&2; exit 2; }
while IFS= read -r file; do
  if [ "$file" = first-boot/run.sh ]; then
    # The values, as the helper puts them in front of each step.
    emit stack/values.sh
    while IFS= read -r release; do emit "$release"; done < <(entries "$os/steps" | grep -E '/[0-9]{2}-[^/]*\.sh$')
  else
    emit "$file"
  fi
done < <(entries "$os/bootstrap")
exit "$left"
