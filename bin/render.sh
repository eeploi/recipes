#!/usr/bin/env bash
# Prints the script a server runs: the files in ubuntu-26.04/steps in order, an empty line between
# each, with example values. For CI, so shellcheck sees the code as it runs. A {name} alone on a
# line stands for lines eeploi renders itself and is left out here (an empty line), except
# {php_source}, which gets php-source.sh, as for any other PHP than Ubuntu's, and {real_ip}, which
# gets one Cloudflare range line, with a documentation range. {trusted_ips} gets two documentation
# addresses, IPv4 and IPv6.
# {admin_user}, {admin_key} and {admin_hash} get an example admin user (owner), its throwaway public
# key and the SHA-512 hash of "password". {provider} gets example, the provider CI builds its
# release for.
# RENDER_PHP sets the PHP version, 8.4 by default; Ubuntu 26.04's own, 8.5, leaves out
# php-source.sh, as eeploi does.
# Usage: bin/render.sh [--no-first-boot | --checks | --step FILE | --check FILE]
#   --checks        the values, then the check of each step, each on its own, as one script
#   --step FILE     start.sh, the values and that one step, to run on its own (bin/run-twice.sh);
#                   an always step with only the values the helper fills on a live server (any
#                   other is left over), any other step with every value, as at a first boot
#   --check FILE    as --checks, with only that step's check
set -euo pipefail
cd "$(dirname "$0")/.."

mode=${1:-}
step=${2:-}
case "$mode" in --step | --check) [ -f "$step" ] || { echo "$mode needs a step file" >&2; exit 2; } ;; esac

left=0
php=${RENDER_PHP:-8.4}
[[ $php =~ ^[0-9]\.[0-9]$ ]] || { echo "RENDER_PHP is no PHP version: $php" >&2; exit 2; }
php_source=ubuntu-26.04/php-source.sh
[ "$php" != 8.5 ] || php_source=/dev/null

admin_user=owner
admin_key='ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIEmC/f+J4ZMdKp4Jy37bThWozo62Xuw9SsDXSxvbt3E owner@laptop.example'
# shellcheck disable=SC2016 # a crypt hash, not an expansion
admin_hash='$6$exampleexample$Ox2TRf0.q3KVDMIFVBE4dniCf5I4OV7qOoQtxlUuWEQJD/CxHjmmU0LqZ8BY.ytqoNvVpOQc.zPxLujzP4ut6/'

# The values the helper fills on a live server, the only ones in --step. bin/check-layout.sh
# renders each always step with --step, so this is the one list of them.
helper_values="s/\{user\}/deploy/g; s/\{port\}/10022/g; s/\{php\}/$php/g; s/\{version\}/26.04/g; s/\{name\}/shop.example/g"

# --step on a step that isn't always: every value, as only a first boot runs it, but the admin
# user's three: bin/test-admin-user.sh puts in its own.
helper_only=0
if [ "$mode" = --step ] && awk -v f="$step" '$1 == "always" && $2 == f { found = 1 } END { exit !found }' markers; then helper_only=1; fi

render() {
  local out
  if [ "$helper_only" -eq 1 ]; then
    out=$(sed -E -e "$helper_values" "$1")
  else
    out=$(sed -E -e '/^\{php_source\}$/{' -e "r $php_source" -e 'd' -e '}' "$1" | sed -E \
      -e 's/^\{real_ip\}$/set_real_ip_from 192.0.2.0\/24;/' -e 's/^\{[a-z_]+\}$//' -e "$helper_values" \
      -e 's/\{report_url\}/https:\/\/eeploi.example\/report/g' \
      -e 's/\{ranges\}/192.0.2.0\/24 198.51.100.0\/24/g; s/\{database\}/mariadb-server/g; s/\{npm\}/11.21.3/g' \
      -e 's/\{helper_path\}/\/usr\/local\/sbin\/eeploi-helper/g; s/\{codename\}/resolute/g' \
      -e 's/\{trusted_ips\}/203.0.113.10 2001:db8::10\/128/g; s/\{provider\}/example/g')
    # Data, put in as it is: no sed, so no character in a key or hash means anything.
    if [ "$mode" != --step ]; then
      out=${out//'{admin_user}'/"$admin_user"}
      out=${out//'{admin_key}'/"$admin_key"}
      out=${out//'{admin_hash}'/"$admin_hash"}
    fi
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

if [ "$mode" = --step ]; then
  for file in stack/start.sh stack/values.sh "$step"; do emit "$file"; done
  exit "$left"
fi

# Each check runs in its own subshell under set -e, so any line that fails fails it, and says so
# on its own, with the command that failed.
checks=0
found=0
case "$mode" in --checks | --check) checks=1 ;; esac
if [ "$checks" -eq 1 ]; then
  echo '#!/usr/bin/env bash'
  render stack/values.sh
  cat <<'HEAD'
fail=0
result() { if [ "$1" -eq 0 ]; then echo "ok $2"; else echo "failed $2"; fail=1; fi; }
HEAD
fi

while IFS= read -r file || [ -n "$file" ]; do
  case "$file" in '' | '#'*) continue ;; esac
  if [ "$mode" = --no-first-boot ] && [[ "$file" == first-boot/* ]]; then continue; fi
  if [ "$checks" -eq 1 ]; then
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
  else
    emit "$file"
  fi
done < ubuntu-26.04/steps

[ "$mode" != --check ] || [ "$found" -eq 1 ] || { echo "$step has no check in ubuntu-26.04/steps" >&2; exit 2; }
# shellcheck disable=SC2016 # the $ is for the checks script
[ "$checks" -eq 0 ] || echo 'exit "$fail"'
exit "$left"
