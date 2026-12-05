# D-32: the users the image made are gone (/etc/eeploi/image-users, root's, 0644; the owner's admin
# user may have the name of one), with cloud-init's sudo rule; no droplet-agent, snapd or
# ModemManager, nor droplet-agent's apt source; no swap file in fstab but eeploi's; no sysctl file but eeploi's
# and a package's.
[ "$(stat -c '%F %U:%G %a' /etc/eeploi/image-users)" = 'regular file root:root 644' ]
admin=''
if [ -f /etc/eeploi/admin-user ]; then admin=$(cat /etc/eeploi/admin-user); fi
while IFS= read -r user; do
  [ "$user" = "$admin" ] || ! getent passwd "$user" > /dev/null || { echo "the image's user $user is there"; exit 1; }
done < /etc/eeploi/image-users
[ ! -e /etc/sudoers.d/90-cloud-init-users ] || { echo "cloud-init's sudo rule is there"; exit 1; }
for pkg in droplet-agent snapd modemmanager; do
  [ "$(dpkg-query -W -f '${db:Status-Status}' "$pkg" 2> /dev/null)" != installed ] || { echo "$pkg is installed"; exit 1; }
done
! grep -qsE 'repos-droplet\.digitalocean\.com' /etc/apt/sources.list.d/*.list /etc/apt/sources.list.d/*.sources || { echo "droplet-agent's apt source is there"; exit 1; }
while IFS= read -r swap; do
  [ ! -f "$swap" ] || [ "$swap" = /eeploi-swap ] || { echo "the swap file $swap is in fstab"; exit 1; }
done < <(awk '$1 ~ /^\// && $3 == "swap" { print $1 }' /etc/fstab)
for conf in /etc/sysctl.d/*.conf; do
  [ -e "$conf" ] || continue
  case "$conf" in /etc/sysctl.d/60-eeploi-*) continue ;; esac
  dpkg -S "$conf" > /dev/null 2>&1 || { echo "$conf is no package's"; exit 1; }
done
