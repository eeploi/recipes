#!/usr/bin/env bash
# Tests step 4's admin user (first-boot/04-admin-user.sh), which has no check, on the CI server, as root,
# after step 4's SSH config (port 10022) and the deploy user's key (/root/ci-key). For CI only.
# - Each bad value (name, key, hash, or only some of the three) stops the step with "No admin user
#   made:", never prints the value, and leaves /etc as it was.
# - No values: no admin user, /etc the same.
# - Good values make the user: a home (750) and bash, in sudo, the password from its hash, the one key line
#   as given (a comment with shell in it stays text), the record. A second run changes nothing.
# - The admin user logs in with its key; sudo asks for its password and takes it. The deploy user
#   still logs in; a user in eeploi-ssh does; a user in none of the groups doesn't.
# - sudo with a member, or as a user's main group, stops the step, with values or without.
# - The fingerprint's default-user skips the admin user (D-31).
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=bin/helper-env.sh
. bin/helper-env.sh

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail() { echo "admin user: $1" >&2; exit 1; }

# The step as the helper's values leave it: only the three admin values are left over. render puts
# them in as given, as eeploi renders them: data, not bash.
if template=$(bin/render.sh --step first-boot/04-admin-user.sh 2> "$tmp/left"); then fail "nothing left to fill"; fi
[ "$(sed 's/.*: //' "$tmp/left" | paste -sd' ')" = '{admin_user} is not replaced {admin_key} is not replaced {admin_hash} is not replaced' ] \
  || { cat "$tmp/left"; fail "the step does not render"; }
render() {
  local s=$template
  s=${s//'{admin_user}'/"$1"}
  s=${s//'{admin_key}'/"$2"}
  s=${s//'{admin_hash}'/"$3"}
  printf '%s\n' "$s" > "$tmp/step"
}
login() { ssh -i "$1" -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR \
  -p 10022 "$2@127.0.0.1" "${@:3}"; }

key() { local f=$tmp/$1${2:-}; ssh-keygen -q -t "$1" ${2:+-b "$2"} -N '' -C test -f "$f" && cat "$f.pub"; }
ed=$(key ed25519)
ec256=$(key ecdsa 256)
ec384=$(key ecdsa 384)
rsa3072=$(key rsa 3072)
rsa2048=$(key rsa 2048)
hash6=$(openssl passwd -6 secret)
plain=secret

# unchanged WHAT: /etc and the services as in $tmp/before, or the difference and a failure.
unchanged() { state > "$tmp/after"; diff "$tmp/before" "$tmp/after" || fail "/etc changed $1"; }

# stops NAME KEY HASH: the step fails with its own error, shows no value, and /etc is as it was
# ($tmp/before, taken once: none of these writes anything).
stops() {
  render "$@"
  if as_helper "$tmp/step" > "$tmp/out" 2>&1; then cat "$tmp/out"; fail "the step passed with [$1] [$2] [$3]"; fi
  grep -q '^No admin user made: ' "$tmp/out" || { cat "$tmp/out"; fail "the step failed otherwise with [$1] [$2] [$3]"; }
  # The key and the hash, and a name too long to be a word of the errors.
  for value in "${2#* }" "$3" "$(if [ ${#1} -ge 8 ]; then echo "$1"; fi)"; do
    [ ${#value} -lt 4 ] || ! grep -qF -- "$value" "$tmp/out" || fail "the error shows a value: [$value]"
  done
  unchanged "with [$1] [$2] [$3]"
}

[ ! -e /etc/eeploi/admin-user ] || fail "a record before the test"
# Else every case below stops on sudo, not on its own value.
[ -z "$(getent group sudo | cut -d: -f4)" ] || fail "sudo has members before the test"
state > "$tmp/before"

# Only some of the three.
stops owner '' ''
stops '' "$ed" "$hash6"
stops owner "$ed" ''
# The name.
stops Owner "$ed" "$hash6"
stops 1owner "$ed" "$hash6"
stops -owner "$ed" "$hash6"
stops ab "$ed" "$hash6"
stops abcdefghijklm "$ed" "$hash6"
stops owner1 "$ed" "$hash6"
stops own-er "$ed" "$hash6"
stops own_er "$ed" "$hash6"
stops 'own er' "$ed" "$hash6"
stops ' owner' "$ed" "$hash6"
stops 'owner ' "$ed" "$hash6"
stops "owner$(printf '\r')" "$ed" "$hash6"
stops deploy "$ed" "$hash6"
stops www-data "$ed" "$hash6"
stops sudo "$ed" "$hash6"
stops eeploi-ssh "$ed" "$hash6"
stops shop_example "$ed" "$hash6"
# The helper's reserved names, refused as such whether they exist here or not.
for name in root eeploi ploi forge ubuntu postgres mysql redis admin wheel adm docker lxd incus libvirt kvm sgx; do
  stops "$name" "$ed" "$hash6"
  grep -qxF 'No admin user made: that name is reserved' "$tmp/out" || { cat "$tmp/out"; fail "$name is not refused as reserved"; }
done
# The key.
stops owner "command=\"/bin/true\" $ed" "$hash6"
stops owner "restrict $ed" "$hash6"
stops owner "from=\"192.0.2.1\",$ed" "$hash6"
stops owner "$ec384" "$hash6"
stops owner "$rsa2048" "$hash6"
stops owner "ssh-rsa ${ed#* }" "$hash6"
stops owner "ssh-ed25519 ${rsa3072#* }" "$hash6"
stops owner "sk-ssh-ed25519@openssh.com ${ed#* }" "$hash6"
stops owner "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBroken" "$hash6"
stops owner "$ed$(printf '\r')" "$hash6"
stops owner "$ed " "$hash6"
stops owner " $ed" "$hash6"
# The hash.
stops owner "$ed" "$plain"
stops owner "$ed" "$(openssl passwd -1 secret)"
stops owner "$ed" '!'
stops owner "$ed" '*'
stops owner "$ed" "$hash6:0"
stops owner "$ed" "${hash6%?}"
stops owner "$ed" "$hash6 "

# No values: no admin user, nothing changed.
render '' '' ''
as_helper "$tmp/step" > "$tmp/out" 2>&1 || { cat "$tmp/out"; fail "the step failed without values"; }
grep -qxF 'No admin user' "$tmp/out" || { cat "$tmp/out"; fail "no 'No admin user'"; }
unchanged "without values"

# sudo with a member, or as a user's main group: the step stops first, with values or without.
useradd -M -N -s /usr/sbin/nologin intruder
gpasswd -a intruder sudo > /dev/null
state > "$tmp/before"
stops owner "$ed" "$hash6"
grep -qxF 'No admin user made: the sudo group has members' "$tmp/out" || { cat "$tmp/out"; fail "sudo with a member"; }
stops '' '' ''
grep -qxF 'No admin user made: the sudo group has members' "$tmp/out" || { cat "$tmp/out"; fail "sudo with a member, no values"; }
gpasswd -d intruder sudo > /dev/null
usermod -g sudo intruder
state > "$tmp/before"
stops '' '' ''
grep -qxF "No admin user made: sudo is a user's main group" "$tmp/out" || { cat "$tmp/out"; fail "sudo as a main group"; }
userdel intruder
[ -z "$(getent group sudo | cut -d: -f4)" ] || fail "sudo is not empty again"
state > "$tmp/before"

# The other key types are taken (each in a fresh step, then removed again).
for good in "$ec256" "$rsa3072"; do
  render other "$good" "$hash6"
  as_helper "$tmp/step" > /dev/null || fail "the step refused ${good%% *}"
  userdel -f -r other 2> /dev/null || true # -f: an SSH session may linger; a warning on the mail spool
  ! id other > /dev/null 2>&1 || fail "other is still there"
  rm /etc/eeploi/admin-user
done

# Good values, the key's comment with shell in it: it stays text.
owner_key="$ed '\$(touch /tmp/pwned)'\`touch /tmp/pwned\`"
render owner "$owner_key" "$hash6"
as_helper "$tmp/step" || fail "the step failed with good values"
[ ! -e /tmp/pwned ] || fail "the key's comment ran"
[ "$(getent passwd owner | cut -d: -f6,7)" = /home/owner:/bin/bash ] || fail "not /home/owner and bash"
[[ " $(id -nG owner) " == *' sudo '* ]] || fail "not in sudo"
[ "$(getent shadow owner | cut -d: -f2)" = "$hash6" ] || fail "not the password hash given"
[ "$(cat /home/owner/.ssh/authorized_keys)" = "$owner_key" ] || fail "not the one key line given"
[ "$(stat -c '%U:%G %a' /home/owner /home/owner/.ssh /home/owner/.ssh/authorized_keys | paste -sd' ')" = 'owner:owner 750 owner:owner 700 owner:owner 600' ] \
  || fail "the home, the key's folder or file has another owner or mode"
[ "$(stat -c '%F %U:%G %a' /etc/eeploi/admin-user)" = 'regular file root:root 644' ] || fail "the record"
[ "$(cat /etc/eeploi/admin-user)" = owner ] || fail "the record names another user"
! bash stack/fingerprint.sh | grep -qx 'default-user owner' || fail "the fingerprint shows the admin user as an image's user"

# Again: nothing changed.
state > "$tmp/before"
as_helper "$tmp/step" > "$tmp/out" 2>&1 || { cat "$tmp/out"; fail "the second run failed"; }
grep -qxF 'The admin user is there, nothing changed' "$tmp/out" || { cat "$tmp/out"; fail "the second run did something"; }
unchanged "on a second run"

# Logins: the admin user with its key, sudo with its password only. The deploy user still logs in.
login "$tmp/ed25519" owner true || fail "the admin user can't log in"
if login "$tmp/ed25519" owner sudo -n true 2> /dev/null; then fail "sudo without a password"; fi
login "$tmp/ed25519" owner 'echo secret | sudo -S -p "" id -u' | grep -qx 0 || fail "sudo refused the password"
login /root/ci-key deploy true || fail "the deploy user can't log in"
# A user in eeploi-ssh logs in; in none of the groups, it doesn't.
useradd -m -s /bin/bash stranger
install -d -m 700 -o stranger -g stranger /home/stranger/.ssh
install -m 600 -o stranger -g stranger "$tmp/ed25519.pub" /home/stranger/.ssh/authorized_keys
if login "$tmp/ed25519" stranger true 2> /dev/null; then fail "a user in none of the groups logs in"; fi
gpasswd -a stranger eeploi-ssh > /dev/null
login "$tmp/ed25519" stranger true || fail "a user in eeploi-ssh can't log in"
userdel -f -r stranger 2> /dev/null || true
! id stranger > /dev/null 2>&1 || fail "stranger is still there"
[ -z "$(getent group eeploi-ssh | cut -d: -f4)" ] || fail "eeploi-ssh is not empty again"

echo "admin user ok"
