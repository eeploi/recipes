# The first boot installed every update Ubuntu offered the server then: its record is there, root's.
[ "$(stat -c '%F %U:%G' /etc/eeploi/updated)" = 'regular file root:root' ] \
  || { echo 'the first boot installed no updates' >&2; exit 1; }
# No login notice with nothing left to do: cloud-init's for CVE-2026-122155, Vultr's box in /etc/motd.
[ ! -e /etc/update-motd.d/93-cve-cloud-init ] \
  || { echo "cloud-init's CVE-2026-122155 login notice is still there" >&2; exit 1; }
if grep -qsF 'PLEASE NOTE' /etc/motd && grep -qsF 'Remove this message by editing /etc/motd' /etc/motd; then
  echo "/etc/motd still holds the provider's cloud-init box" >&2
  exit 1
fi
