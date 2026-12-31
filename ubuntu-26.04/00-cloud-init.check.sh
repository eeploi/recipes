# cloud-init-local waits for udev and AppArmor (D-29: canonical/cloud-init#7210): the drop-in is
# step 0's, a file, byte for byte, root's and 0644, and systemd has loaded it.
dropin=/etc/systemd/system/cloud-init-local.service.d/eeploi.conf
cmp -s "$dropin" <(printf '%s\n' '[Unit]' 'Wants=systemd-udev-settle.service' 'After=apparmor.service systemd-udev-settle.service') \
  || { echo "$dropin: not the drop-in step 0 writes" >&2; exit 1; }
[ "$(stat -c '%F %U:%G %a' "$dropin")" = 'regular file root:root 644' ] || { echo "$dropin: not a file, root's, 0644" >&2; exit 1; }
first_boot=/etc/eeploi/first-boot-id
if [ "$(stat -c '%F %U:%G %a' "$first_boot" 2> /dev/null)" != 'regular file root:root 644' ] \
  || [[ ! $(< "$first_boot") =~ ^[0-9a-f-]{36}$ ]]; then
  echo "$first_boot: not a file, root's, 0644, with a boot ID" >&2
  exit 1
fi
# A server without cloud-init has the drop-in only.
if [ "$(systemctl show -p LoadState --value cloud-init-local.service)" != not-found ]; then
  [[ " $(systemctl show -p Wants --value cloud-init-local.service) " == *' systemd-udev-settle.service '* ]] \
    || { echo 'cloud-init-local.service: does not want systemd-udev-settle.service' >&2; exit 1; }
  after=" $(systemctl show -p After --value cloud-init-local.service) "
  for unit in apparmor.service systemd-udev-settle.service; do
    [[ $after == *" $unit "* ]] || { echo "cloud-init-local.service: not after $unit" >&2; exit 1; }
  done
  # After a reboot, cloud-init's boot had no error. Not in the boot the step first ran in: on
  # Vultr, a module fails there on the image's user, which step 0 deleted (D-32).
  if [ "$(< /proc/sys/kernel/random/boot_id)" != "$(< "$first_boot")" ] \
    && [ "$(cloud-init status 2> /dev/null | sed -n 's/^status: //p')" = error ]; then
    echo 'cloud-init: status error after this boot (cloud-init status --long)' >&2
    exit 1
  fi
fi
