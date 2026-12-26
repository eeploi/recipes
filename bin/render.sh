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
# documentation addresses for eeploi's own and Cloudflare's, and no helper download (an empty line).
# RENDER_REPORT_URL sets the report URL, RENDER_TRUSTED_IPS eeploi's addresses (step 6's own tests
# try others) and RENDER_ADMIN=none leaves out the admin user, all for CI.
# For a real server's test, each of these sets one more: RENDER_RECIPES_VERSION the release the
# helper runs, RENDER_PROVIDER the provider (one of providers), RENDER_HELPER_VERSION with
# RENDER_HELPER_SHA256 the helper's download as eeploi renders it, RENDER_ADMIN_KEY the admin
# user's key and RENDER_ADMIN_HASH its password hash; and RENDER_REPORT_URL=none, no report at
# all. Without them, the output is as before.
# {version} is the OS folder's VERSION_ID, as the helper fills it from os-release.
# The user data gets the first boot's values as eeploi gives them: the whole first-boot.conf as one
# base64 string ({values}).
# Usage: bin/render.sh [--bootstrap | --release-step FILE | --step FILE | --checks | --check FILE]
# D-33: the user data, then the release.
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=bin/os-folders.sh
. bin/os-folders.sh
# shellcheck source=bin/release-values.sh
. bin/release-values.sh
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

# The values for a real server's test, each checked by the rule the server checks it with, read
# from the file that holds it.
# server_rule FILE SCRIPT: the one line sed -n SCRIPT prints from FILE; none, or more, is an error.
server_rule() {
  local rule
  rule=$(sed -n "$2" "$1")
  if [ -z "$rule" ] || [ "$(wc -l <<< "$rule")" -ne 1 ]; then echo "$1: not one rule where bin/render.sh reads it" >&2; return 1; fi
  printf '%s\n' "$rule"
}
# matches VALUE RULE: the whole value matches, byte by byte, as on the server.
matches() { local LC_ALL=C; [[ $1 =~ $2 ]]; }
if [ -n "${RENDER_REPORT_URL:-}" ]; then
  rule=$(server_rule first-boot/start.sh 's/^REPORT_URL //p') || exit 2
  matches "$report_url" "$rule" || { echo "RENDER_REPORT_URL is no web address and not none: $report_url" >&2; exit 2; }
fi
recipes_version=${RENDER_RECIPES_VERSION:-99.0.0}
if [ -n "${RENDER_RECIPES_VERSION:-}" ]; then
  rule=$(server_rule first-boot/start.sh 's/^RECIPES_VERSION //p') || exit 2
  matches "$recipes_version" "$rule" || { echo "RENDER_RECIPES_VERSION is no version first-boot.conf takes: $recipes_version" >&2; exit 2; }
fi
provider=${RENDER_PROVIDER:-example}
if [ -n "${RENDER_PROVIDER:-}" ]; then
  rule=$(server_rule first-boot/start.sh 's/^PROVIDER //p') || exit 2
  providers=$(providers_list providers) || { echo "providers: $providers" >&2; exit 2; }
  if ! matches "$provider" "$rule" || ! grep -qxF -- "$provider" <<< "$providers"; then
    echo "RENDER_PROVIDER is not in providers: $provider" >&2
    exit 2
  fi
fi
# The admin user's key and hash: set, even empty, they must pass, so a failed command never leaves
# the example ones.
if [ -n "${RENDER_ADMIN_KEY+set}" ]; then
  [ "${RENDER_ADMIN:-}" != none ] || { echo 'RENDER_ADMIN_KEY with RENDER_ADMIN=none' >&2; exit 2; }
  # Step 4's own: one key line, its type first, no options.
  # shellcheck disable=SC2016 # the $ is in a sed script
  rule=$(server_rule first-boot/04-admin-user.sh 's/^ *\[\[ \$admin_key =~ \(.*\) \]\] || admin_fail .*/\1/p') || exit 2
  matches "$RENDER_ADMIN_KEY" "$rule" || { echo 'RENDER_ADMIN_KEY is no public key line without options' >&2; exit 2; }
  admin_key=$RENDER_ADMIN_KEY
fi
# shellcheck disable=SC2016 # the $ is in a sed script
if [ -n "${RENDER_ADMIN_HASH+set}" ]; then
  [ "${RENDER_ADMIN:-}" != none ] || { echo 'RENDER_ADMIN_HASH with RENDER_ADMIN=none' >&2; exit 2; }
  # Step 4's own: a SHA-512 or a yescrypt crypt hash.
  sha512=$(server_rule first-boot/04-admin-user.sh 's/^ *\[\[ \$admin_hash =~ \(.*\) \]\] \\$/\1/p') || exit 2
  yescrypt=$(server_rule first-boot/04-admin-user.sh 's/^ *|| \[\[ \$admin_hash =~ \(.*\) \]\] \\$/\1/p') || exit 2
  matches "$RENDER_ADMIN_HASH" "$sha512" || matches "$RENDER_ADMIN_HASH" "$yescrypt" \
    || { echo 'RENDER_ADMIN_HASH is no SHA-512 or yescrypt hash' >&2; exit 2; }
  admin_hash=$RENDER_ADMIN_HASH
fi
helper_version=${RENDER_HELPER_VERSION:-}
helper_sha256=${RENDER_HELPER_SHA256:-}
if [ -n "$helper_version$helper_sha256" ]; then
  if [ -z "$helper_version" ] || [ -z "$helper_sha256" ]; then echo 'RENDER_HELPER_VERSION and RENDER_HELPER_SHA256: both or neither' >&2; exit 2; fi
  [[ $helper_version =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]] || { echo "RENDER_HELPER_VERSION is no version: $helper_version" >&2; exit 2; }
  [[ $helper_sha256 =~ ^[0-9a-f]{64}$ ]] || { echo "RENDER_HELPER_SHA256 is no SHA-256 (64 lowercase hex): $helper_sha256" >&2; exit 2; }
  # The helper's release key, the one CI checks its release with.
  helper_key=$(helper_pubkey .github/workflows/ci.yml) || { echo ".github/workflows/ci.yml: $helper_key" >&2; exit 2; }
fi

# {helper_download}, as eeploi renders it: the helper's release from GitHub, its prehashed signature
# checked against the helper's key, then its SHA-256, so a swapped file fails even when signed.
helper_download() {
  local dir=/root/eeploi-helper-download url="https://github.com/eeploi/helper/releases/download/v$helper_version"
  cat <<DOWNLOAD
# The helper $helper_version from its signed release on GitHub, checked before anything else changes
apt-get update -q
apt-get install -yq curl ca-certificates minisign
rm -rf $dir
mkdir -m 700 $dir
for file in eeploi-helper eeploi-helper.minisig; do
  curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \\
    --connect-timeout 10 --max-time 120 --retry 5 --retry-all-errors --max-filesize 1048576 \\
    -o "$dir/\$file" "$url/\$file" \\
    || { echo "Could not download \$file ($helper_version) from GitHub, nothing changed" >&2; exit 1; }
done
minisign -V -H -q -P '$helper_key' -m $dir/eeploi-helper -x $dir/eeploi-helper.minisig \\
  || { echo "eeploi-helper $helper_version failed its signature check, nothing changed" >&2; exit 1; }
echo '$helper_sha256  $dir/eeploi-helper' | sha256sum -c --quiet - \\
  || { echo "eeploi-helper $helper_version is not the release eeploi expects (SHA-256), nothing changed" >&2; exit 1; }
DOWNLOAD
}
download=''
[ -z "$helper_version" ] || download=$(helper_download)

# The first boot's values file, as eeploi writes it: one KEY=value a line.
first_boot_conf() {
  printf 'REPORT_URL=%s\nRECIPES_VERSION=%s\nPROVIDER=%s\nDEPLOY_USER=deploy\nSSH_PORT=10022\nPHP=%s\n' "$report_url" "$recipes_version" "$provider" "$php"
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
    out=$(DOWNLOAD=$download awk '$0 == "{helper_download}" { $0 = ENVIRON["DOWNLOAD"] } 1' "$1" \
      | sed -E -e 's/^\{[a-z_]+\}$//' -e "$helper_values" -e "s|\\{values\\}|$values_b64|g")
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
