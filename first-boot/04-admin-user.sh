# 4. The owner's admin user, when eeploi's user data has one: a name, the owner's public key and a
#    password hash, made and hashed in the owner's browser. A home and bash, in sudo, and sudo asks
#    for that password. The key line has no options. No values: no admin user. eeploi never logs in
#    as this user, and nothing after the first boot touches it. Every value is checked before
#    anything is written; an error never prints a value. /etc/eeploi/admin-user records the name,
#    so a run again finds the user this step made and changes nothing. No check: the step verifies
#    the user once; after the first boot it is the owner's (deleted, another key, out of sudo).
# D-31: sudo, and a key line without options.
STEP='4. Admin user'
# The values as data, never as bash: a quoted here-document.
{ read -r _ admin_user; read -r _ admin_key; read -r _ admin_hash; } <<'EEPLOI_ADMIN'
user {admin_user}
key {admin_key}
hash {admin_hash}
EEPLOI_ADMIN
admin_fail() { echo "No admin user made: $1" >&2; exit 1; }
admin_record=/etc/eeploi/admin-user
if [ -z "$admin_user$admin_key$admin_hash" ]; then
  echo 'No admin user'
elif [ -f "$admin_record" ] && [ ! -L "$admin_record" ] && [ "$(cat "$admin_record")" = "$admin_user" ] && id "$admin_user" > /dev/null 2>&1; then
  echo 'The admin user is there, nothing changed'
else
  # Matched byte by byte (LC_ALL=C), for this function only.
  admin_check() {
    local LC_ALL=C admin_fp
    [ -n "$admin_user" ] && [ -n "$admin_key" ] && [ -n "$admin_hash" ] || admin_fail 'a name, a key and a password hash, all three or none'
    [[ $admin_user =~ ^[a-z][a-z0-9_-]{0,31}$ ]] || admin_fail 'the name is lowercase, a letter first, at most 32 characters'
    [ "$admin_user" != root ] && [ "$admin_user" != "$DEPLOY_USER" ] || admin_fail 'the name is root or the deploy user'
    if getent passwd "$admin_user" > /dev/null || getent group "$admin_user" > /dev/null; then admin_fail 'a user or group of that name exists'; fi
    # One key line, its type first: no options in front, and no newline or other control character.
    [[ $admin_key =~ ^(ssh-ed25519|ecdsa-sha2-nistp256|ssh-rsa)\ [A-Za-z0-9+/]+={0,2}(\ [!-~]+)*$ ]] \
      || admin_fail 'the key is no ed25519, ECDSA P-256 or RSA public key line without options'
    # ssh-keygen reads the key itself: its type must be the one the line names, RSA 3072 bits and up.
    admin_fp=$(ssh-keygen -l -f /dev/stdin <<< "$admin_key" 2> /dev/null) || admin_fail 'the key does not read as a public key'
    case "${admin_key%% *} ${admin_fp%% *} ${admin_fp##* }" in
      'ssh-ed25519 256 (ED25519)' | 'ecdsa-sha2-nistp256 256 (ECDSA)') ;;
      'ssh-rsa '*' (RSA)') [ "${admin_fp%% *}" -ge 3072 ] || admin_fail 'the RSA key has fewer than 3072 bits' ;;
      *) admin_fail 'the key is not of the type its line names' ;;
    esac
    # A crypt hash only: SHA-512 ($6$) or yescrypt ($y$), never a password.
    [[ $admin_hash =~ ^\$6\$(rounds=[0-9]+\$)?[./0-9A-Za-z]{1,16}\$[./0-9A-Za-z]{86}$ ]] \
      || [[ $admin_hash =~ ^\$y\$[./0-9A-Za-z]+\$[./0-9A-Za-z]+\$[./0-9A-Za-z]{43}$ ]] \
      || admin_fail 'the password is no SHA-512 or yescrypt hash'
    [ ! -L /etc/eeploi ] || admin_fail '/etc/eeploi is a link'
  }
  admin_check
  useradd -m -s /bin/bash -U -G sudo "$admin_user"
  printf '%s:%s\n' "$admin_user" "$admin_hash" | chpasswd -e
  install -d -m 700 -o "$admin_user" -g "$admin_user" "/home/$admin_user/.ssh"
  printf '%s\n' "$admin_key" > "/home/$admin_user/.ssh/authorized_keys"
  chown "$admin_user:$admin_user" "/home/$admin_user/.ssh/authorized_keys"
  chmod 600 "/home/$admin_user/.ssh/authorized_keys"
  mkdir -p /etc/eeploi
  printf '%s\n' "$admin_user" > "$admin_record"
  chmod 644 "$admin_record"
  # Verified here, once: after the first boot the user is the owner's, and no check judges it.
  [[ " $(id -nG "$admin_user") " == *' sudo '* ]] && [ "$(getent shadow "$admin_user" | cut -d: -f2)" = "$admin_hash" ] \
    && [ "$(cat "/home/$admin_user/.ssh/authorized_keys")" = "$admin_key" ] || admin_fail 'the user is not as written'
  echo 'The admin user is made'
fi
