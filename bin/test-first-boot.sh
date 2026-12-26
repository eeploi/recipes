#!/usr/bin/env bash
# Tests the first boot's values (first-boot/values.sh) and their reader (first-boot/start.sh), as
# root in a throwaway container. For CI only.
# - The user data writes /etc/eeploi/first-boot.conf, root's, 0600, from one base64 string, and
#   start.sh reads every value as it was given, a key with shell in it as text.
# - A value with a quote, a newline and the old here-document's end line in it runs nothing: the
#   user data writes it as data, and start.sh refuses the file.
# - start.sh stops on a file another may read, a link, a CR, a NUL, a key twice, a key it doesn't
#   know, a line that is no value, a value missing, and on each value that breaks its rule. Each of
#   these deletes the file, and sends no report: the URL isn't read yet.
# - A failure is reported once a server: the first process that fails reports, the next doesn't. A
#   failure deletes the values file.
# - REPORT_URL none, and nothing else but a web address: a failure then sends no report and still
#   deletes the values file (D-33).
# The report goes to a port nothing listens on, with the file's time an hour back, so each report
# tries once.
set -euo pipefail
cd "$(dirname "$0")/.."

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail() { echo "first boot: $1" >&2; exit 1; }
conf=/etc/eeploi/first-boot.conf
reported=/run/eeploi-first-boot-reported

RENDER_REPORT_URL=http://127.0.0.1:9/report bin/render.sh --bootstrap > "$tmp/bootstrap"
# first-boot/values.sh as the user data runs it, from the line that clears the file to the one that
# writes it.
values=$(echo 'mkdir -p /etc/eeploi'; sed -n '/^rm -f \/etc\/eeploi\/first-boot.conf$/,/base64 -d > \/etc\/eeploi\/first-boot.conf)$/p' "$tmp/bootstrap")
grep -q 'base64 -d' <<< "$values" || fail "first-boot/values.sh is not in the user data"
start=$(cat first-boot/start.sh)

# reads [SCRIPT]: start.sh, then SCRIPT, then the values it read, one a line.
reads() {
  bash -c "set -euo pipefail
$start
${1:-}
printf '%s\n' \"\$REPORT_URL\" \"\$DEPLOY_KEY\" \"\$TRUSTED_IPS\" \"\$RANGES\" \"\$DATABASE\" \"\$ADMIN_USER\" \"\$ADMIN_KEY\" \"\$ADMIN_HASH\" \"\$PROVIDER\" \"\$RECIPES_VERSION\"" 2>&1
}
# stops NAME: start.sh stops, says why, sends no report and deletes the file.
stops() {
  rm -f "$reported"
  if out=$(reads); then echo "$out"; fail "start.sh took $1"; fi
  echo "$1: stopped: $(tail -n 1 <<< "$out")"
  if grep -q '^Report: ' <<< "$out"; then echo "$out"; fail "$1: a report without the URL read"; fi
  if [ -e "$conf" ] || [ -L "$conf" ]; then fail "$1: the values file is still there"; fi
}
fresh() { bash -c "set -euo pipefail
$values"; }
# with LINE...: the user data's values with each KEY=value line given in place of its own, written
# as eeploi does, through one base64 string.
with() {
  local old conf_text b64
  old=$(sed -n "s/.*printf '%s' '\([A-Za-z0-9+\/=]*\)'.*/\1/p" <<< "$values")
  conf_text=$(base64 -d <<< "$old")
  for line; do
    conf_text=$(LINE=$line awk 'BEGIN { l = ENVIRON["LINE"]; k = l; sub(/=.*/, "", k) }
      index($0, k "=") == 1 { print l; done = 1; next } { print } END { if (!done) print l }' <<< "$conf_text")
  done
  b64=$(printf '%s\n' "$conf_text" | base64 | tr -d '\n')
  bash -c "set -euo pipefail
${values//"$old"/"$b64"}"
}

fresh
[ "$(stat -c '%U:%G %a' "$conf")" = 'root:root 600' ] || fail "first-boot.conf is not root's, 0600"
out=$(reads) || { echo "$out"; fail "start.sh refused the user data's own values"; }
[ "$(sed -n 1p <<< "$out")" = http://127.0.0.1:9/report ] || fail "REPORT_URL is not the one given"
grep -qx 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIEmC/f+J4ZMdKp4Jy37bThWozo62Xuw9SsDXSxvbt3E eeploi@eeploi.example' <<< "$out" || fail "DEPLOY_KEY is not the one given"
grep -qx '203.0.113.10 2001:db8::10/128' <<< "$out" || fail "TRUSTED_IPS is not the one given"
# shellcheck disable=SC2016 # a crypt hash, not an expansion
grep -qx '\$6\$exampleexample\$.*' <<< "$out" || fail "ADMIN_HASH is not the one given"
grep -qx example <<< "$out" || fail "PROVIDER is not the one given"
grep -qx 99.0.0 <<< "$out" || fail "RECIPES_VERSION is not the one given"

# A key comment with shell in it stays text.
# shellcheck disable=SC2016 # the $ is the test
with 'ADMIN_KEY=ssh-ed25519 AAAA $(touch /tmp/ran) `touch /tmp/ran`'
out=$(reads) || { echo "$out"; fail "start.sh refused a key comment with shell in it"; }
[ ! -e /tmp/ran ] || fail "a value ran as bash"

# A value with a quote, a newline and the old here-document's end line, then shell: written as data,
# never run, and the file refused.
with "ADMIN_KEY=ssh-ed25519 AAAA it's"$'\nEEPLOI_VALUES\ntouch /tmp/ran\n'"'; touch /tmp/ran; '"
[ ! -e /tmp/ran ] || fail "a value ran as bash in the user data"
stops "a value with a newline"
[ ! -e /tmp/ran ] || fail "a value ran as bash"

fresh; chmod 644 "$conf"; stops "a file others may read"
fresh; mv "$conf" "$conf.real"; ln -s "$conf.real" "$conf"; stops "a link"; rm -f "$conf.real"
fresh; printf 'PHP=8.4\r\n' >> "$conf"; stops "a CR"
fresh; printf 'X=\0\n' >> "$conf"; stops "a NUL"
fresh; echo 'DATABASE=postgresql' >> "$conf"; stops "a key twice"
fresh; echo 'HELPER=1' >> "$conf"; stops "a key it doesn't know"
fresh; echo '# a comment' >> "$conf"; stops "a line that is no value"
fresh; sed -i '/^DATABASE=/d' "$conf"; stops "a value missing"
for bad in 'REPORT_URL=file:///etc/shadow' 'REPORT_URL=https://eeploi.example/a b' 'REPORT_URL=' 'REPORT_URL=None' \
  'REPORT_URL=none ' 'REPORT_URL=nonesuch' 'RECIPES_VERSION=0.13' \
  'PROVIDER=Hetzner' 'PROVIDER=-x' 'DEPLOY_USER=root' 'DEPLOY_USER=Deploy' 'SSH_PORT=2222' 'SSH_PORT=32768' 'PHP=8' \
  'DEPLOY_KEY=command="sh" ssh-ed25519 AAAA' 'TRUSTED_IPS=203.0.113.10 *' 'TRUSTED_IPS=' 'RANGES=' \
  'RANGES=192.0.2.0/24;reboot' 'RANGES=192.0.2.0' 'RANGES=2400:CB00::/32' 'DATABASE=sqlite3' 'ADMIN_USER=Owner'; do
  with "$bad"
  stops "$bad"
done

# Reported once: once the URL is read, the first failing process reports, deletes the file and
# leaves the marker; the next reports nothing.
rm -f "$reported"
fresh; touch -d '-1 hour' "$conf"
out=$(reads 'STEP=Test; false') && fail "a failing step passed"
grep -q '^Report: try 1, ' <<< "$out" || { echo "$out"; fail "the first failure did not report"; }
[ -e "$reported" ] || fail "no marker after the report"
[ ! -e "$conf" ] || fail "the values file is still there after a failure"
fresh; touch -d '-1 hour' "$conf"
out=$(reads 'STEP=Test; false') && fail "a failing step passed"
if grep -q '^Report: ' <<< "$out"; then echo "$out"; fail "a second failure reported again"; fi
rm -f "$reported" "$conf"

# REPORT_URL none: read as given; a failure sends no report and deletes the file.
with 'REPORT_URL=none'
out=$(reads) || { echo "$out"; fail "start.sh refused REPORT_URL none"; }
[ "$(sed -n 1p <<< "$out")" = none ] || fail "REPORT_URL is not none"
out=$(reads 'STEP=Test; false') && fail "a failing step passed"
if grep -q '^Report: try ' <<< "$out"; then echo "$out"; fail "REPORT_URL none sent a failure report"; fi
grep -qx 'No report: REPORT_URL is none' <<< "$out" || { echo "$out"; fail "REPORT_URL none did not say it sends no report"; }
[ ! -e "$conf" ] || fail "the values file is still there after a failure with REPORT_URL none"
rm -f "$reported"
echo "first boot: values ok"
