# 4. SSH: custom port, keys only, no root login, few tries, no forwarding but local (an SSH tunnel to
#    the database), no NIST curves or SHA-1 in what it offers, host keys ed25519 and RSA only (eeploi
#    pins the ed25519 one). 00- sorts first: sshd keeps the first value it reads, so a 50-cloud-init.conf
#    with password login can't win. An old eeploi.conf goes. Logins only for the deploy user's own
#    group, sudo (the owner's admin user) and eeploi-ssh (for site users' keys; nobody is in it yet).
STEP='4. SSH'
[[ " $(id -nG "$DEPLOY_USER") " == *" $DEPLOY_USER "* ]] \
  || { echo 'the deploy user is in no group of its own name, SSH is as it was' >&2; exit 1; }
# D-31: sudo logs in, so before any write it holds nobody but the owner's admin user, once made
# (/etc/eeploi/admin-user), and is nobody's main group. A first boot has deleted the image's users
# (first-boot/00-image.sh); run by hand, a user in sudo stops here.
ssh_admin=''
if [ -f /etc/eeploi/admin-user ] && [ ! -L /etc/eeploi/admin-user ]; then ssh_admin=$(cat /etc/eeploi/admin-user); fi
ssh_sudo=$(getent group sudo) || { echo 'there is no sudo group, SSH is as it was' >&2; exit 1; }
[ -z "${ssh_sudo##*:}" ] || [ "${ssh_sudo##*:}" = "$ssh_admin" ] \
  || { echo 'the sudo group has members, SSH is as it was' >&2; exit 1; }
[ "$(awk -F: -v g="$(cut -d: -f3 <<< "$ssh_sudo")" '$4 == g { n++ } END { print n + 0 }' /etc/passwd)" = 0 ] \
  || { echo 'sudo is a user'\''s main group, SSH is as it was' >&2; exit 1; }
getent group eeploi-ssh > /dev/null || groupadd -r eeploi-ssh
# Diffie-Hellman groups of 3072 bits and up only (the moduli file counts 3071), in a file of our
# own: /etc/ssh/moduli is the package's, and a changed one would hold back its security updates.
SSH_MODULI_TMP=$(mktemp /etc/ssh/.eeploi-moduli.XXXXXX)
awk '$1 ~ /^#/ { print; next } $5 >= 3071 { print; n++ } END { exit !n }' /etc/ssh/moduli > "$SSH_MODULI_TMP" \
  || { rm -f "$SSH_MODULI_TMP"; echo 'no moduli of 3072 bits and up in /etc/ssh/moduli, SSH is as it was' >&2; exit 1; }
chmod 644 "$SSH_MODULI_TMP"
mv -f "$SSH_MODULI_TMP" /etc/ssh/eeploi-moduli
# D-3: local forwarding stays, for database tunnels.
# D-31: the sudo group logs in too, for the owner's admin user.
# D-4: NIST curves, SHA-1 and ECDSA removed from the defaults; user keys left alone.
# The config before stays aside until sshd takes the new one, and comes back when it doesn't. One
# left aside by a run that was cut off is that config, so it stays (as step 6).
SSHD_CONF=/etc/ssh/sshd_config.d/00-eeploi.conf
[ -f "$SSHD_CONF.prev" ] || [ ! -f "$SSHD_CONF" ] || cp -a "$SSHD_CONF" "$SSHD_CONF.prev"
cat > "$SSHD_CONF" <<SSHD
Port $SSH_PORT
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
AllowGroups $DEPLOY_USER sudo eeploi-ssh
MaxAuthTries 3
LoginGraceTime 20
MaxStartups 10:30:60
X11Forwarding no
AllowAgentForwarding no
AllowTcpForwarding local
AllowStreamLocalForwarding local
PermitTunnel no
ModuliFile /etc/ssh/eeploi-moduli
KexAlgorithms -ecdh-sha2-nistp256,ecdh-sha2-nistp384,ecdh-sha2-nistp521
MACs -hmac-sha1-etm@openssh.com,hmac-sha1
HostKeyAlgorithms -ecdsa-sha2-nistp256,ecdsa-sha2-nistp384,ecdsa-sha2-nistp521,ecdsa-sha2-nistp256-cert-v01@openssh.com,ecdsa-sha2-nistp384-cert-v01@openssh.com,ecdsa-sha2-nistp521-cert-v01@openssh.com,sk-ecdsa-sha2-nistp256@openssh.com,sk-ecdsa-sha2-nistp256-cert-v01@openssh.com
HostKey /etc/ssh/ssh_host_ed25519_key
HostKey /etc/ssh/ssh_host_rsa_key
SSHD
if ! sshd -t; then
  if [ -f "$SSHD_CONF.prev" ]; then mv -f "$SSHD_CONF.prev" "$SSHD_CONF"; else rm -f "$SSHD_CONF"; fi
  echo 'sshd refuses the new config, the SSH config is as it was' >&2; exit 1
fi
rm -f "$SSHD_CONF.prev" /etc/ssh/sshd_config.d/eeploi.conf
# Ubuntu's sshd-socket-generator writes ssh.socket's addresses from the Port above, on IPv4 and
# IPv6. Without it, both addresses are written here: a bare port binds IPv6 only, since
# ssh.socket sets BindIPv6Only=ipv6-only.
rm -f /etc/systemd/system/ssh.socket.d/eeploi.conf
if [ ! -x /usr/lib/systemd/system-generators/sshd-socket-generator ] && [ ! -x /lib/systemd/system-generators/sshd-socket-generator ]; then
  mkdir -p /etc/systemd/system/ssh.socket.d
  printf '[Socket]
ListenStream=
ListenStream=0.0.0.0:%s
ListenStream=[::]:%s
' "$SSH_PORT" "$SSH_PORT" > /etc/systemd/system/ssh.socket.d/eeploi.conf
fi
