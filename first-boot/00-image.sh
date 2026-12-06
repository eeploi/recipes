# 0. The image's extras go, so every server starts the same whatever its provider's image brought
#    (D-32: the users the image made, with cloud-init's sudo rule for them; DigitalOcean's
#    droplet-agent and its apt source; snapd and ModemManager; swap files; sysctl files no package
#    owns. Kept: cloud-init, the network config and the provider's apt mirror. The users deleted
#    are recorded in /etc/eeploi/image-users. Users go only before eeploi-helper is there and while
#    there is no record: on a server eeploi set up, any user is eeploi's or the owner's).
# D-31: a user an image brings in sudo is deleted here, before step 4 would stop on it.
STEP='0. Clean baseline'
image_record=/etc/eeploi/image-users
[ ! -L "$image_record" ] || { echo "$image_record is a link, nothing changed" >&2; exit 1; }
image_admin=''
if [ -f /etc/eeploi/admin-user ] && [ ! -L /etc/eeploi/admin-user ]; then image_admin=$(cat /etc/eeploi/admin-user); fi
# Every user with a regular UID but the deploy user and the owner's admin user, with its group and
# anything it runs, and its home when that is /home/<name>. The record goes in place once all are
# gone, so a run cut off deletes the rest the next time.
if [ ! -f "$image_record" ] && [ ! -e /usr/local/sbin/eeploi-helper ]; then
  touch "$image_record.new"
  while IFS=: read -r image_user image_home; do
    pkill -KILL -u "$image_user" || true
    if [ "$image_home" = "/home/$image_user" ]; then userdel -r -f "$image_user"; else userdel -f "$image_user"; fi
    echo "$image_user" >> "$image_record.new"
    echo "Deleted the image's user $image_user"
  done < <(awk -F: -v d="$DEPLOY_USER" -v a="$image_admin" '$3 >= 1000 && $3 < 65534 && $1 != d && $1 != a { print $1 ":" $6 }' /etc/passwd)
  mv -f "$image_record.new" "$image_record"
fi
touch "$image_record"
chown root:root "$image_record"
chmod 644 "$image_record"
rm -f /etc/sudoers.d/90-cloud-init-users
# A root agent of the provider's, and extras a server doesn't need.
image_purge=()
for image_pkg in droplet-agent snapd modemmanager; do
  [ "$(dpkg-query -W -f '${db:Status-Status}' "$image_pkg" 2> /dev/null)" != installed ] || image_purge+=("$image_pkg")
done
[ "${#image_purge[@]}" -eq 0 ] || DEBIAN_FRONTEND=noninteractive apt-get purge -yq "${image_purge[@]}"
# droplet-agent's own apt source, which the package doesn't remove.
{ grep -lsE 'repos-droplet\.digitalocean\.com' /etc/apt/sources.list.d/*.list /etc/apt/sources.list.d/*.sources || true; } | xargs -r rm -f
# Swap files in fstab: off, out of fstab, deleted. A swap partition stays, and eeploi's own
# (/eeploi-swap, the next step). Takes effect at once.
while IFS= read -r image_swap; do
  if [ ! -f "$image_swap" ] || [ "$image_swap" = /eeploi-swap ]; then continue; fi
  if awk -v f="$image_swap" '$1 == f { found = 1 } END { exit !found }' /proc/swaps; then swapoff "$image_swap"; fi
  image_fstab=$(mktemp /etc/.fstab.XXXXXX)
  awk -v f="$image_swap" '!($1 == f && $3 == "swap")' /etc/fstab > "$image_fstab"
  chmod 644 "$image_fstab"
  mv -f "$image_fstab" /etc/fstab
  rm -f "$image_swap"
  echo "Deleted the swap file $image_swap"
done < <(awk '$1 ~ /^\// && $3 == "swap" { print $1 }' /etc/fstab)
# sysctl files of the image's own, locked ones too (chattr +i); eeploi's (60-eeploi-*) and a
# package's stay. Their values go with the reboot after the first boot.
for image_conf in /etc/sysctl.d/*.conf; do
  [ -e "$image_conf" ] || continue
  case "$image_conf" in /etc/sysctl.d/60-eeploi-*) continue ;; esac
  dpkg -S "$image_conf" > /dev/null 2>&1 && continue
  chattr -i "$image_conf" 2> /dev/null || true
  echo "Deleting $image_conf, which held:"
  cat "$image_conf"
  rm -f "$image_conf"
done
