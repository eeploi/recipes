#!/usr/bin/env bash
# Tests bin/render.sh's values for a real server's test, as root in a fresh container of the OS (the
# helper's download installs packages). For CI only. HELPER_TAG names a helper release and
# HELPER_SHA256 is its eeploi-helper's SHA-256.
# - Without them, the user data has the example values and an empty line for {helper_download}.
# - With them, first-boot.conf holds the release, the provider, the admin key and hash given and
#   REPORT_URL none, and is the same otherwise, and the helper's download stands in place of {helper_download}: the rest of the
#   user data is the same.
# - A value the server would refuse is refused, with why, and nothing is printed.
# - The helper's download, as the user data runs it, checks the release's signature and SHA-256 and
#   leaves its eeploi-helper in /root/eeploi-helper-download, root's, 0700; with another SHA-256 it
#   stops with its message.
set -euo pipefail
cd "$(dirname "$0")/.."

: "${HELPER_TAG:?}" "${HELPER_SHA256:?}"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail() { echo "render: $1" >&2; exit 1; }
version=${HELPER_TAG#v}
key='ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDp1CKIE8luLYn/5R4lQII7qP3c1ttbs6g4kbDoVN5G2 tester@laptop.example'
# shellcheck disable=SC2016 # a crypt hash, not an expansion
hash='$6$abcdefgh$3rj1vTLX64btReFsM4MQ22otcD40l7vbtw7qCyr0dxc4kxNmgx53xVM8gWiLYbCqTHTbXFaVFU7ZT28pnvdyu0'
# conf FILE: the first-boot.conf the user data in FILE writes.
conf() { sed -n "s/.*printf '%s' '\([A-Za-z0-9+\/=]*\)'.*/\1/p" "$1" | base64 -d; }
# values FILE: the user data in FILE with its values string left out.
values() { sed "s/printf '%s' '[A-Za-z0-9+\/=]*'/printf '%s' ''/" "$1"; }

bin/render.sh --bootstrap > "$tmp/example"
conf "$tmp/example" > "$tmp/example.conf"
grep -qx 'RECIPES_VERSION=99.0.0' "$tmp/example.conf" || fail 'not release 99.0.0 without RENDER_RECIPES_VERSION'
grep -qx 'PROVIDER=example' "$tmp/example.conf" || fail 'not provider example without RENDER_PROVIDER'
grep -qx 'ADMIN_KEY=ssh-ed25519 [A-Za-z0-9+/]* owner@laptop.example' "$tmp/example.conf" || fail 'not the example admin key without RENDER_ADMIN_KEY'
first=$(($(grep -nx "STEP='0. Helper'" "$tmp/example" | cut -d: -f1) + 1))
[ -z "$(sed -n "${first}p" "$tmp/example")" ] || fail '{helper_download} is not an empty line without RENDER_HELPER_VERSION'

RENDER_RECIPES_VERSION=0.20.0 RENDER_PROVIDER=hetzner RENDER_HELPER_VERSION=$version RENDER_HELPER_SHA256=$HELPER_SHA256 \
  RENDER_ADMIN_KEY=$key RENDER_ADMIN_HASH=$hash RENDER_REPORT_URL=none bin/render.sh --bootstrap > "$tmp/real"
diff <(sed -e 's/^RECIPES_VERSION=.*/RECIPES_VERSION=0.20.0/' -e 's/^PROVIDER=.*/PROVIDER=hetzner/' -e "s|^ADMIN_KEY=.*|ADMIN_KEY=$key|" \
  -e "s|^ADMIN_HASH=.*|ADMIN_HASH=$hash|" -e 's|^REPORT_URL=.*|REPORT_URL=none|' "$tmp/example.conf") \
  <(conf "$tmp/real") || fail "first-boot.conf is not the example's with the values given"
last=$((first + $(wc -l < "$tmp/real") - $(wc -l < "$tmp/example")))
sed -n "${first},${last}p" "$tmp/real" > "$tmp/download"
grep -qF "/releases/download/v$version/" "$tmp/download" || fail "the download is not helper $version's"
grep -qxF "echo '$HELPER_SHA256  /root/eeploi-helper-download/eeploi-helper' | sha256sum -c --quiet - \\" "$tmp/download" \
  || fail 'the download does not check the SHA-256 given'
diff <(values "$tmp/example") <(values "$tmp/real" | awk -v a="$first" -v b="$last" 'NR == a { print "" } NR >= a && NR <= b { next } { print }') \
  || fail 'the user data is not the same but for the values and the download'

# refused WHY VAR=VALUE...: render.sh refuses those values, says WHY and prints nothing.
refused() {
  local why=$1 out
  shift
  if out=$(env "$@" bin/render.sh --bootstrap 2> "$tmp/err"); then fail "took $*"; fi
  [ -z "$out" ] || fail "printed the user data with $*"
  grep -qxF "$why" "$tmp/err" || { cat "$tmp/err"; fail "did not say: $why"; }
  echo "refused: $why"
}
refused 'RENDER_REPORT_URL is no web address and not none: None' RENDER_REPORT_URL=None
refused 'RENDER_REPORT_URL is no web address and not none: none ' RENDER_REPORT_URL='none '
refused 'RENDER_PROVIDER is not in providers: example' RENDER_PROVIDER=example
refused 'RENDER_PROVIDER is not in providers: hetzner' RENDER_PROVIDER=$'hetzner\nADMIN_USER=root'
refused 'RENDER_RECIPES_VERSION is no version first-boot.conf takes: v0.20.0' RENDER_RECIPES_VERSION=v0.20.0
refused 'RENDER_HELPER_VERSION and RENDER_HELPER_SHA256: both or neither' RENDER_HELPER_VERSION="$version"
refused 'RENDER_HELPER_VERSION and RENDER_HELPER_SHA256: both or neither' RENDER_HELPER_SHA256="$HELPER_SHA256"
refused "RENDER_HELPER_VERSION is no version: v$version" RENDER_HELPER_VERSION="v$version" RENDER_HELPER_SHA256="$HELPER_SHA256"
refused "RENDER_HELPER_SHA256 is no SHA-256 (64 lowercase hex): ${HELPER_SHA256:1}" RENDER_HELPER_VERSION="$version" RENDER_HELPER_SHA256="${HELPER_SHA256:1}"
refused 'RENDER_ADMIN_KEY is no public key line without options' RENDER_ADMIN_KEY="no-pty $key"
refused 'RENDER_ADMIN_KEY is no public key line without options' RENDER_ADMIN_KEY="$key"$'\n'"$key"
refused 'RENDER_ADMIN_KEY with RENDER_ADMIN=none' RENDER_ADMIN=none RENDER_ADMIN_KEY="$key"
refused 'RENDER_ADMIN_HASH is no SHA-512 or yescrypt hash' RENDER_ADMIN_HASH=password
refused 'RENDER_ADMIN_HASH is no SHA-512 or yescrypt hash' RENDER_ADMIN_HASH=
refused 'RENDER_ADMIN_KEY is no public key line without options' RENDER_ADMIN_KEY=
refused 'RENDER_ADMIN_HASH is no SHA-512 or yescrypt hash' RENDER_ADMIN_HASH="${hash}x"
refused 'RENDER_ADMIN_HASH with RENDER_ADMIN=none' RENDER_ADMIN=none RENDER_ADMIN_HASH="$hash"

# The download, as the user data runs it.
bash -euo pipefail "$tmp/download" || fail "helper $version's download failed"
[ "$(stat -c '%U %a' /root/eeploi-helper-download)" = 'root 700' ] || fail '/root/eeploi-helper-download is not root'\''s, 0700'
grep -qxF "VERSION='$version'" /root/eeploi-helper-download/eeploi-helper || fail "the download is not helper $version"
echo "downloaded: helper $version, signature and SHA-256 checked"
# Only its SHA-256 check, on the file the download left.
sed -n -e "s/$HELPER_SHA256/$(printf '%064d' 0)/" -e '/sha256sum -c/,$p' "$tmp/download" > "$tmp/download-other"
if out=$(bash -euo pipefail "$tmp/download-other" 2>&1); then fail 'the download took another SHA-256'; fi
grep -qxF "eeploi-helper $version is not the release eeploi expects (SHA-256), nothing changed" <<< "$out" || { echo "$out"; fail 'another SHA-256 did not stop the download with its message'; }
echo 'refused: another SHA-256'
