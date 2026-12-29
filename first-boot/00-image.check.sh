# D-32: the users the image made are gone (/etc/eeploi/image-users, root's, 0644; the owner's admin
# user may have the name of one), with cloud-init's sudo rule; no droplet-agent, its keyring,
# ModemManager, server metapackage, udisks2, multipath-tools, apport with its handler, snapd, fwupd
# with fwupd-signed, networkd-dispatcher, packagekit with software-properties-common,
# landscape-common or lxd-installer that could go alone, nor droplet-agent's apt source or pin;
# cloud-init's 90-eeploi.cfg; no swap file in fstab but eeploi's; no sysctl file but eeploi's and a
# package's. What those purges left to autoremove, and the packages a metapackage held and
# jq, now marked as installed by hand, have no check: after the first boot, apt can't tell them
# from what the image left, or from a package the owner installs.
[ -f /etc/eeploi/image-users ] && [ ! -L /etc/eeploi/image-users ]
[ "$(stat -c '%U:%G %a' /etc/eeploi/image-users)" = 'root:root 644' ]
admin=''
if [ -f /etc/eeploi/admin-user ]; then admin=$(cat /etc/eeploi/admin-user); fi
while IFS= read -r user; do
  [ "$user" = "$admin" ] || ! getent passwd "$user" > /dev/null || { echo "the image's user $user is there"; exit 1; }
done < /etc/eeploi/image-users
[ ! -e /etc/sudoers.d/90-cloud-init-users ] || { echo "cloud-init's sudo rule is there"; exit 1; }
# A package goes alone when its purge would take or install no other package; apport and its
# handler go together, fwupd with fwupd-signed, and packagekit with software-properties-common.
for item in droplet-agent droplet-agent-keyring modemmanager ubuntu-server ubuntu-server-minimal udisks2 multipath-tools \
  apport-core-dump-handler+apport snapd fwupd+fwupd-signed networkd-dispatcher software-properties-common+packagekit \
  landscape-common lxd-installer; do
  pkgs=''
  for pkg in ${item//+/ }; do
    if [ "$(dpkg-query -W -f '${db:Status-Status}' "$pkg" 2> /dev/null)" = installed ]; then pkgs+=" $pkg"; fi
  done
  [ -n "$pkgs" ] || continue
  # shellcheck disable=SC2086 # a word a package
  sim=$(apt-get -s purge $pkgs)
  # shellcheck disable=SC2086 # a word a package
  if ! grep -q '^Inst ' <<< "$sim" \
    && [ "$(awk '$1 == "Purg" { print $2 }' <<< "$sim" | LC_ALL=C sort)" = "$(printf '%s\n' $pkgs | LC_ALL=C sort)" ]; then
    echo "installed, and could go alone: ${pkgs# }"; exit 1
  fi
done
! grep -qsE 'repos-droplet\.digitalocean\.com' /etc/apt/sources.list.d/*.list /etc/apt/sources.list.d/*.sources /etc/apt/preferences.d/* || { echo "droplet-agent's apt source or pin is there"; exit 1; }
cmp -s /etc/cloud/cloud.cfg.d/90-eeploi.cfg <(printf '%s\n' 'no_ssh_fingerprints: true') || { echo "cloud-init's 90-eeploi.cfg is not step 0's"; exit 1; }
[ "$(stat -c '%U:%G %a' /etc/cloud/cloud.cfg.d/90-eeploi.cfg)" = 'root:root 644' ]
while IFS= read -r swap; do
  [ ! -f "$swap" ] || [ "$swap" = /eeploi-swap ] || { echo "the swap file $swap is in fstab"; exit 1; }
done < <(awk '$1 ~ /^\// && $3 == "swap" { print $1 }' /etc/fstab)
for conf in /etc/sysctl.d/*.conf; do
  [ -e "$conf" ] || continue
  case "$conf" in /etc/sysctl.d/60-eeploi-*) continue ;; esac
  dpkg -S "$conf" > /dev/null 2>&1 || { echo "$conf is no package's"; exit 1; }
done
