#!/usr/bin/env bash
# Tests the first boot's values (first-boot/values.sh) and their reader (first-boot/start.sh), as
# root in a throwaway container. For CI only.
# - The user data writes /etc/eeploi/first-boot.conf, root's, 0600, and start.sh reads every value
#   as it was given, a key with shell in it as text.
# - start.sh stops on a file another may read, a link, a key twice, a key it doesn't know, a line
#   that is no value, a report URL that is none, and on a deploy key, addresses, ranges or database
#   it doesn't take.
# - A failure is reported once a server: the first process that fails reports, the next doesn't.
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
# The user data's first files, up to and with first-boot/start.sh.
sed -n '1,/^report_failure() {$/p' "$tmp/bootstrap" > /dev/null
bin/render.sh --release-step stack/09-logs.sh > /dev/null
values=$(sed -n '/^\[ ! -L \/etc\/eeploi \]/,/^EEPLOI_VALUES$/{p;/^EEPLOI_VALUES$/q;}' "$tmp/bootstrap")
start=$(RENDER_REPORT_URL=http://127.0.0.1:9/report bin/render.sh --release-step stack/09-logs.sh | sed -n '/^# The start of the first boot/,/^set -euo pipefail$/p')
[ -n "$values" ] && [ -n "$start" ] || fail "the values or start.sh are not in the render"

# reads: start.sh, then the values it read, one a line.
reads() {
  bash -c "set -euo pipefail
$start
printf '%s\n' \"\$REPORT_URL\" \"\$DEPLOY_KEY\" \"\$TRUSTED_IPS\" \"\$RANGES\" \"\$DATABASE\" \"\$ADMIN_USER\" \"\$ADMIN_KEY\" \"\$ADMIN_HASH\"" 2>&1
}
# stops NAME: start.sh stops, and says why, with the file as it is now.
stops() {
  rm -f "$reported"
  [ ! -f "$conf" ] || touch -d '-1 hour' "$conf"
  if out=$(reads); then echo "$out"; fail "start.sh took $1"; fi
  echo "$1: stopped: $(grep -v '^Report: ' <<< "$out" | tail -n 1)"
}
fresh() { bash -c "set -euo pipefail
$values"; }

fresh
[ "$(stat -c '%U:%G %a' "$conf")" = 'root:root 600' ] || fail "first-boot.conf is not root's, 0600"
out=$(reads) || { echo "$out"; fail "start.sh refused the user data's own values"; }
[ "$(sed -n 1p <<< "$out")" = http://127.0.0.1:9/report ] || fail "REPORT_URL is not the one given"
grep -qx 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIEmC/f+J4ZMdKp4Jy37bThWozo62Xuw9SsDXSxvbt3E eeploi@eeploi.example' <<< "$out" || fail "DEPLOY_KEY is not the one given"
grep -qx '203.0.113.10 2001:db8::10/128' <<< "$out" || fail "TRUSTED_IPS is not the one given"
# shellcheck disable=SC2016 # a crypt hash, not an expansion
grep -qx '\$6\$exampleexample\$.*' <<< "$out" || fail "ADMIN_HASH is not the one given"
# A key comment with shell in it stays text.
fresh
# shellcheck disable=SC2016 # the $ is the test
sed -i 's|^ADMIN_KEY=.*|ADMIN_KEY=ssh-ed25519 AAAA $(touch /tmp/ran) `touch /tmp/ran`|' "$conf"
out=$(reads) || { echo "$out"; fail "start.sh refused a key comment with shell in it"; }
[ ! -e /tmp/ran ] || fail "a value ran as bash"

fresh; chmod 644 "$conf"; stops "a file others may read"
fresh; mv "$conf" "$conf.real"; ln -s "$conf.real" "$conf"; stops "a link"; rm -f "$conf" "$conf.real"
fresh; echo 'DATABASE=postgresql' >> "$conf"; stops "a key twice"
fresh; echo 'HELPER=1' >> "$conf"; stops "a key it doesn't know"
fresh; echo '# a comment' >> "$conf"; stops "a line that is no value"
fresh; sed -i 's|^REPORT_URL=.*|REPORT_URL=file:///etc/shadow|' "$conf"; stops "a report URL that is none"
fresh; sed -i 's|^DEPLOY_KEY=.*|DEPLOY_KEY=command="sh" ssh-ed25519 AAAA|' "$conf"; stops "a deploy key with options"
fresh; sed -i 's|^TRUSTED_IPS=.*|TRUSTED_IPS=203.0.113.10 *|' "$conf"; stops "an address with a glob"
fresh; sed -i 's|^RANGES=.*|RANGES=|' "$conf"; stops "no ranges"
fresh; sed -i 's|^RANGES=.*|RANGES=192.0.2.0/24;reboot|' "$conf"; stops "a range with more"
fresh; sed -i 's|^DATABASE=.*|DATABASE=sqlite3|' "$conf"; stops "another database"

# Reported once: the first failing process reports and leaves the marker, the next reports nothing.
fresh; sed -i 's|^DATABASE=.*|DATABASE=sqlite3|' "$conf"; touch -d '-1 hour' "$conf"
rm -f "$reported"
out=$(reads) && fail "start.sh took another database"
grep -q '^Report: try 1, ' <<< "$out" || { echo "$out"; fail "the first failure did not report"; }
[ -e "$reported" ] || fail "no marker after the report"
out=$(reads) && fail "start.sh took another database"
if grep -q '^Report: ' <<< "$out"; then echo "$out"; fail "a second failure reported again"; fi
rm -f "$reported" "$conf"
echo "first boot: values ok"
