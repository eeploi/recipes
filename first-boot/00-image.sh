# 0. The image's extras go, so every server starts the same whatever its provider's image brought
#    (D-32: the users the image made, with cloud-init's sudo rule for them; DigitalOcean's
#    droplet-agent, its keyring, apt source and pin; ModemManager; the server metapackages, then
#    udisks2, multipath-tools, apport, snapd, fwupd, networkd-dispatcher, packagekit with
#    software-properties-common, landscape-common and lxd-installer; what those purges leave to
#    autoremove; swap files; sysctl files no package owns; no key fingerprints of a deleted default
#    user in cloud-init's boot.
#    Kept: cloud-init, the network config, the provider's apt mirror, every other package the
#    metapackages held, jq, rsyslog, ubuntu-pro-client, and what the image itself left to
#    autoremove.
#    The users deleted are recorded in /etc/eeploi/image-users. Users go only before the helper's
#    first good run of the recipes (its state) and while there is no record: on a server eeploi set
#    up, any user is eeploi's or the owner's).
# D-31: a user an image brings in sudo is deleted here, before step 4 would stop on it.
STEP='0. Clean baseline'
image_record=/etc/eeploi/image-users
[ ! -L "$image_record" ] || { echo "$image_record is a link, nothing changed" >&2; exit 1; }
image_admin=''
if [ -f /etc/eeploi/admin-user ] && [ ! -L /etc/eeploi/admin-user ]; then image_admin=$(cat /etc/eeploi/admin-user); fi
# Every user with a regular UID but the deploy user and the owner's admin user, with its group and
# anything it runs, and its home when that is /home/<name>. The record goes in place once all are
# gone, so a run cut off deletes the rest the next time.
if [ ! -f "$image_record" ] && [ ! -e /var/lib/eeploi/recipes/state ]; then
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
# A root agent of the provider's, ModemManager and what a server doesn't use, each only when it goes
# alone: a purge that would take another package, or install one, leaves it installed.
image_installed() { [ "$(dpkg-query -W -f '${db:Status-Status}' "$1" 2> /dev/null)" = installed ]; }
image_alone() {
  local image_sim
  image_sim=$(apt-get -s purge "$@") || return 1
  ! grep -q '^Inst ' <<< "$image_sim" \
    && [ "$(awk '$1 == "Purg" { print $2 }' <<< "$image_sim" | LC_ALL=C sort)" = "$(printf '%s\n' "$@" | LC_ALL=C sort)" ]
}
image_autoremove() { apt-get -s autoremove | awk '$1 == "Remv" || $1 == "Purg" { print $2 }' | LC_ALL=C sort; }
image_left_before=$(image_autoremove)
# D-32: the server metapackages go first, as they hold fwupd (and by it udisks2), multipath-tools,
# apport, snapd, software-properties-common, landscape-common and lxd-installer. Every other
# package one depends on or recommends is marked as installed by hand first, so it stays and no
# autoremove takes it: on some images cloud-init, sudo and apparmor are held by
# ubuntu-server-minimal alone. For a virtual name, each installed package that provides it. The
# list is read into a variable first, so a dpkg-query that fails stops the step; with nothing found
# to keep, the metapackage stays.
# apport and its handler go in one purge, as each holds the other: apport depends on the handler or
# systemd-coredump, so the handler's purge alone would install systemd-coredump. apport's unit stops
# first, which sets core_pattern back to the kernel's own: in their purge, dpkg may remove apport
# before the handler's stop of the unit, which then can't run apport to do it.
# fwupd and fwupd-signed, its signed EFI part, go in one purge, so neither stays without the other.
# jq, which only fwupd may hold, is marked as installed by hand first, so it stays: a tool, no
# daemon, which an owner's scripts may use.
# networkd-dispatcher is held by chrony's Recommends: chrony stays, and polls its sources without
# the hook that marks them online or offline as the network goes up or down.
# software-properties-common (add-apt-repository; step 1 writes its sources itself) depends on
# packagekit, whose apt hook starts its daemon after every apt run: they go in one purge, as
# packagekit's alone would take software-properties-common. landscape-common runs its sysinfo
# script at every SSH login (the login notice). lxd-installer installs LXD's snap on first use, and
# snapd goes above. rsyslog stays (ufw logs to it, in /var/log/syslog), and so does
# ubuntu-pro-client, which ubuntu-minimal depends on.
image_targets='udisks2 multipath-tools apport-core-dump-handler+apport snapd fwupd+fwupd-signed networkd-dispatcher'
image_targets+=' software-properties-common+packagekit landscape-common lxd-installer'
image_providers() {
  dpkg-query -W -f '${db:Status-Status} ${Package} ${Provides}\n' \
    | awk -v name="$1" '$1 == "installed" { for (i = 3; i <= NF; i++) { p = $i; sub(/,$/, "", p); if (p == name) print $2 } }'
}
for image_item in ubuntu-server ubuntu-server-minimal droplet-agent droplet-agent-keyring modemmanager $image_targets; do
  image_pkgs=''
  for image_pkg in ${image_item//+/ }; do
    if image_installed "$image_pkg"; then image_pkgs+=" $image_pkg"; fi
  done
  image_pkgs=${image_pkgs# }
  [ -n "$image_pkgs" ] || continue
  # shellcheck disable=SC2086 # a word a package
  image_alone $image_pkgs || { echo "Kept ${image_pkgs/ / and }: the purge would take or install other packages"; continue; }
  case $image_pkgs in
    ubuntu-server | ubuntu-server-minimal)
      image_deps=$(dpkg-query -W -f '${Depends}, ${Recommends}' "$image_pkgs" | tr ',|' '\n' | awk '{ sub(/:.*/, "", $1); print $1 }')
      image_keep=''
      for image_dep in $image_deps; do
        if image_installed "$image_dep"; then image_found=$image_dep; else image_found=$(image_providers "$image_dep"); fi
        for image_held in $image_found; do
          case " ${image_targets//+/ } " in *" $image_held "*) ;; *) image_keep+=" $image_held" ;; esac
        done
      done
      [ -n "$image_keep" ] || { echo "Kept $image_pkgs: found no package it holds to keep"; continue; }
      # shellcheck disable=SC2086 # a word a package
      apt-mark manual $image_keep > /dev/null
      ;;
    *apport*)
      if systemctl is-active --quiet apport.service; then systemctl stop apport.service; fi
      ;;
    fwupd | "fwupd "*)
      if image_installed jq; then apt-mark manual jq > /dev/null; fi
      ;;
  esac
  # shellcheck disable=SC2086 # a word a package
  DEBIAN_FRONTEND=noninteractive apt-get purge -yq $image_pkgs
done
# What those purges left to autoremove (ModemManager's usb-modeswitch, with the Tcl it runs on), by
# the same rule as above: all in one purge when together they go alone, as each purge reads apt's
# cache and runs dpkg's triggers again (one by one, 44 took 7 minutes of a first boot); otherwise
# each when it goes alone, again until a round purges nothing, as one may go alone only once
# another is gone. No plain autoremove: what the image itself left to autoremove stays.
image_left_after=$(image_autoremove)
image_left=$(LC_ALL=C comm -13 <(printf '%s\n' "$image_left_before") <(printf '%s\n' "$image_left_after"))
# shellcheck disable=SC2086 # a word a package
if [ -n "$image_left" ] && image_alone $image_left; then
  DEBIAN_FRONTEND=noninteractive apt-get purge -yq $image_left
  for image_pkg in $image_left; do echo "Purged $image_pkg, left behind by step 0's purges"; done
  image_left=''
fi
image_purged=1
while [ "$image_purged" = 1 ]; do
  image_purged=0
  for image_pkg in $image_left; do
    image_installed "$image_pkg" || continue
    image_alone "$image_pkg" || continue
    DEBIAN_FRONTEND=noninteractive apt-get purge -yq "$image_pkg"
    echo "Purged $image_pkg, left behind by step 0's purges"
    image_purged=1
  done
done
for image_pkg in $image_left; do
  if image_installed "$image_pkg"; then echo "Kept $image_pkg: the purge would take or install other packages"; fi
done
# droplet-agent's own apt source and pin, which the package doesn't remove.
{ grep -lsE 'repos-droplet\.digitalocean\.com' /etc/apt/sources.list.d/*.list /etc/apt/sources.list.d/*.sources /etc/apt/preferences.d/* || true; } | xargs -r rm -f
# cloud-init keeps the image's default user and logs its keys' fingerprints at every boot; with the
# user deleted, that module fails and so does cloud-init's boot. Nothing needs those lines.
printf '%s\n' 'no_ssh_fingerprints: true' | install -D -m 644 /dev/stdin /etc/cloud/cloud.cfg.d/90-eeploi.cfg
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
