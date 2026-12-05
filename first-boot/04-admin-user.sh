# 4. The owner's admin user, from the user data, if any. Each value is checked before anything is
#    written, an error never prints one. The record makes a run again change nothing.
# D-31: sudo, a key line without options, verified once here, no check.
STEP='4. Admin user'
# The values as data, never as bash: a quoted here-document, each line as it is (no space trimmed).
{ IFS= read -r admin_user; IFS= read -r admin_key; IFS= read -r admin_hash; } <<'EEPLOI_ADMIN'
user {admin_user}
key {admin_key}
hash {admin_hash}
EEPLOI_ADMIN
admin_user=${admin_user#user} admin_key=${admin_key#key} admin_hash=${admin_hash#hash}
admin_user=${admin_user# } admin_key=${admin_key# } admin_hash=${admin_hash# }
admin_fail() { echo "No admin user made: $1" >&2; exit 1; }
admin_record=/etc/eeploi/admin-user
admin_known=''
if [ -f "$admin_record" ] && [ ! -L "$admin_record" ]; then admin_known=$(cat "$admin_record"); fi
# D-31: sudo logs in over SSH, so again here (step 4 stops first), also without values: nobody in
# sudo but the user this step made, and nobody's main group (step 0 deleted the image's users).
admin_sudo=$(getent group sudo) || admin_fail 'there is no sudo group'
[ -z "${admin_sudo##*:}" ] || [ "${admin_sudo##*:}" = "$admin_known" ] || admin_fail 'the sudo group has members'
[ "$(awk -F: -v g="$(cut -d: -f3 <<< "$admin_sudo")" '$4 == g { n++ } END { print n + 0 }' /etc/passwd)" = 0 ] \
  || admin_fail 'sudo is a user'\''s main group'
if [ -z "$admin_user$admin_key$admin_hash" ]; then
  echo 'No admin user'
elif [ -n "$admin_known" ] && [ "$admin_known" = "$admin_user" ] && id "$admin_user" > /dev/null 2>&1; then
  echo 'The admin user is there, nothing changed'
else
  # A function only to match byte by byte (LC_ALL=C) here, not in the steps after it.
  admin_check() {
    local LC_ALL=C admin_fp
    [[ -n $admin_user && -n $admin_key && -n $admin_hash ]] || admin_fail 'a name, a key and a password hash, all three or none'
    # Letters only, so never a site user's name (those have a _).
    [[ $admin_user =~ ^[a-z]{3,12}$ ]] || admin_fail 'the name is 3 to 12 lowercase letters'
    # The names the helper keeps (its RESERVED_USERS and RESERVED_GROUPS), the panels' homes among them.
    case $admin_user in
      root | eeploi | ploi | forge | ubuntu | www-data | postgres | mysql | redis | nobody | nogroup | admin | wheel | sudo | adm \
        | staff | shadow | disk | kmem | tty | utmp | crontab | docker | lxd | incus | incus-admin | libvirt | libvirt-qemu | kvm \
        | video | render | input | sgx | systemd-journal | systemd-network | lpadmin | sambashare | operator | daemon | bin | sys \
        | backup | syslog | ssl-cert) admin_fail 'that name is reserved' ;;
    esac
    # root and the deploy user among them.
    if getent passwd "$admin_user" > /dev/null || getent group "$admin_user" > /dev/null; then admin_fail 'a user or group of that name exists'; fi
    # One key line, its type first: no options in front, and no newline or other control character.
    [[ $admin_key =~ ^[a-z0-9-]+\ [A-Za-z0-9+/]+={0,2}(\ [!-~]+)*$ ]] || admin_fail 'the key is no public key line without options'
    # ssh-keygen reads the key itself: ed25519, ECDSA P-256 or RSA of 3072 bits and up, the type the line names.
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
  }
  admin_check
  useradd -m -s /bin/bash -U -G sudo "$admin_user"
  # Not the image's HOME_MODE: no other user lists the owner's home.
  chmod 750 "/home/$admin_user"
  printf '%s:%s\n' "$admin_user" "$admin_hash" | chpasswd -e
  install -d -m 700 -o "$admin_user" -g "$admin_user" "/home/$admin_user/.ssh"
  install -m 600 -o "$admin_user" -g "$admin_user" /dev/stdin "/home/$admin_user/.ssh/authorized_keys" <<< "$admin_key"
  [[ " $(id -nG "$admin_user") " == *' sudo '* && "$(getent shadow "$admin_user" | cut -d: -f2)" == "$admin_hash"
    && "$(cat "/home/$admin_user/.ssh/authorized_keys")" == "$admin_key" ]] || admin_fail 'the user is not as written'
  install -m 644 /dev/stdin "$admin_record" <<< "$admin_user"
  echo 'The admin user is made'
fi
