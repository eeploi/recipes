# 0. cloud-init waits for udev: on Ubuntu 26.04, cloud-init-local otherwise races the rename of the
#    network card during its DHCP, and cloud-init's boot stages fail (canonical/cloud-init#7210).
#    D-29: a workaround; remove once cloud-init fixes the race.
STEP='0. cloud-init waits for udev'
printf '%s\n' '[Unit]' 'Wants=systemd-udev-settle.service' 'After=apparmor.service systemd-udev-settle.service' \
  | install -D -m 644 /dev/stdin /etc/systemd/system/cloud-init-local.service.d/eeploi.conf
systemctl daemon-reload
# The boot this step first ran in: the check reads cloud-init's status only after a reboot.
first_boot_id=$(cat /etc/eeploi/first-boot-id 2> /dev/null) || true
[[ $first_boot_id =~ ^[0-9a-f-]{36}$ ]] || first_boot_id=$(< /proc/sys/kernel/random/boot_id)
printf '%s\n' "$first_boot_id" | install -D -m 644 /dev/stdin /etc/eeploi/first-boot-id
