apt_config=$(apt-config dump)
# apt runs the security updates.
grep -qxF 'APT::Periodic::Unattended-Upgrade "1";' <<< "$apt_config"
# Security updates only (Ubuntu's and Ubuntu Pro's), Ubuntu's own list cleared, and each project's
# own source exactly where step 1 added it (D-6, D-35); no origin pattern.
# shellcheck disable=SC2016 # the ${} is apt's
origins='Unattended-Upgrade::Allowed-Origins:: "${distro_id}:${distro_codename}-security";
Unattended-Upgrade::Allowed-Origins:: "${distro_id}ESMApps:${distro_codename}-apps-security";
Unattended-Upgrade::Allowed-Origins:: "${distro_id}ESM:${distro_codename}-infra-security";'
origin() { [ ! -f "/etc/apt/sources.list.d/$1.sources" ] || origins+=$'\n'"Unattended-Upgrade::Allowed-Origins:: \"$2\";"; }
# shellcheck disable=SC2016 # the ${} is apt's
{
  origin sury-php 'deb.sury.org:${distro_codename}'
  origin nginx 'nginx:stable'
  origin nodesource '. nodistro:nodistro'
  origin redis 'packages.redis.io:${distro_codename}'
  origin mariadb 'MariaDB:${distro_codename}'
  origin mysql 'MySQL:'
  origin pgdg 'apt.postgresql.org:${distro_codename}-pgdg'
}
[ "$(grep '^Unattended-Upgrade::Allowed-Origins:: ' <<< "$apt_config")" = "$origins" ] \
  || { echo 'unattended-upgrades: not the origins eeploi sets' >&2; exit 1; }
if grep '^Unattended-Upgrade::Origins-Pattern:: ' <<< "$apt_config" >/dev/null; then
  echo 'unattended-upgrades: an origin pattern is set' >&2; exit 1
fi
# A package update keeps the config files eeploi changed.
for option in --force-confdef --force-confold; do
  grep -ixF "DPkg::Options:: \"$option\";" <<< "$apt_config" >/dev/null || { echo "dpkg: not $option" >&2; exit 1; }
done
# needrestart is installed and restarts services on its own.
command -v needrestart >/dev/null
grep -rqs "^\$nrconf{restart} = 'a';" /etc/needrestart/conf.d/
# SCTP, RDS and TIPC can't be loaded, and are not loaded. If one can't be unloaded, a reboot does.
for module in sctp rds tipc; do
  modprobe -n -v "$module" | grep 'install /bin/false' >/dev/null || { echo "$module can be loaded" >&2; exit 1; }
  [ ! -d "/sys/module/$module" ] || { echo "$module is loaded" >&2; exit 1; }
done
# The settings come back at boot: the file has each line.
for setting in 'net.ipv4.conf.*.accept_redirects = 0' 'net.ipv6.conf.*.accept_redirects = 0' \
  'net.ipv4.conf.*.send_redirects = 0' 'net.ipv4.conf.all.log_martians = 1' \
  'net.ipv4.conf.default.log_martians = 1' 'net.ipv6.conf.all.use_tempaddr = 0' \
  'net.ipv6.conf.default.use_tempaddr = 0' 'net.ipv6.conf.*.use_tempaddr = 0' \
  'net.ipv4.tcp_congestion_control = bbr'; do
  grep -qxF "$setting" /etc/sysctl.d/60-eeploi-network.conf || { echo "60-eeploi-network.conf: not $setting" >&2; exit 1; }
done
# D-32: BBR. tcp_bbr loads at boot and is in use.
[ "$(cat /etc/modules-load.d/60-eeploi-bbr.conf)" = tcp_bbr ] || { echo '60-eeploi-bbr.conf: not tcp_bbr' >&2; exit 1; }
[ "$(cat /proc/sys/net/ipv4/tcp_congestion_control)" = bbr ] || { echo 'tcp_congestion_control is not bbr' >&2; exit 1; }
# No interface takes or sends ICMP redirects or makes IPv6 temporary addresses; martians are
# logged. An interface that goes away while this runs is skipped.
# D-32: use_tempaddr stands in for the cloud image's own file, which step 0 deletes.
shopt -s nullglob
for key in /proc/sys/net/ipv4/conf/*/accept_redirects /proc/sys/net/ipv6/conf/*/accept_redirects \
  /proc/sys/net/ipv4/conf/*/send_redirects /proc/sys/net/ipv6/conf/*/use_tempaddr; do
  read -r value 2>/dev/null < "$key" || continue
  [ "$value" = 0 ] || { echo "$key is not 0" >&2; exit 1; }
done
# D-30: UFW's own sysctl file, which it applies at boot after systemd-sysctl, logs martians too:
# each key is there, and only as =1.
for key in net/ipv4/conf/{all,default}/log_martians; do
  [ "$(cat "/proc/sys/$key")" = 1 ] || { echo "/proc/sys/$key is not 1" >&2; exit 1; }
  [ "$(grep -sE "^[[:space:]]*${key}[[:space:]]*=" /etc/ufw/sysctl.conf | sort -u)" = "$key=1" ] \
    || { echo "/etc/ufw/sysctl.conf: not $key=1" >&2; exit 1; }
done
# D-38: no dump of a setuid program, and a kernel panic reboots. The file has each line, and the
# kernel runs with each.
for setting in kernel.panic=10 fs.suid_dumpable=0; do
  key=${setting%=*} value=${setting#*=}
  grep -qxF "$key = $value" /etc/sysctl.d/60-eeploi-kernel.conf || { echo "60-eeploi-kernel.conf: not $key = $value" >&2; exit 1; }
  [ "$(cat "/proc/sys/${key//.//}")" = "$value" ] || { echo "/proc/sys/${key//.//} is not $value" >&2; exit 1; }
done
# D-38: apport doesn't run: where its unit is installed, it is masked and not active. list-unit-files
# fails when no unit file matches.
apport=$(systemctl list-unit-files --no-legend apport.service | awk '$1 == "apport.service" { print $2 }') || true
if [ -n "$apport" ]; then
  [ "$apport" = masked ] || { echo "apport.service: $apport, not masked" >&2; exit 1; }
  ! systemctl is-active --quiet apport.service || { echo "apport.service is active" >&2; exit 1; }
fi
# D-38: core dumps don't pipe to apport, after a reboot too.
core_pattern=$(cat /proc/sys/kernel/core_pattern)
case $core_pattern in '|'*apport*) echo "core_pattern pipes to apport: $core_pattern" >&2; exit 1 ;; esac
# Ctrl+Alt+Del restarts nothing: the target is masked, and a burst of presses does nothing now; the
# drop-in has the line for the next boot.
[ "$(systemctl is-enabled ctrl-alt-del.target 2>/dev/null)" = masked ] \
  || { echo 'ctrl-alt-del.target is not masked' >&2; exit 1; }
[ "$(systemctl show -p CtrlAltDelBurstAction --value)" = none ] \
  || { echo 'CtrlAltDelBurstAction is not none' >&2; exit 1; }
grep -qxF 'CtrlAltDelBurstAction=none' /etc/systemd/system.conf.d/60-eeploi-ctrl-alt-del.conf \
  || { echo '60-eeploi-ctrl-alt-del.conf: not CtrlAltDelBurstAction=none' >&2; exit 1; }
# No login notice with nothing left to do: cloud-init's for CVE-2026-122155 where step 0 locked
# root's password, Vultr's box alone in /etc/motd.
if [ -e /etc/eeploi/root-locked ] && [ -e /etc/update-motd.d/93-cve-cloud-init ]; then
  echo "cloud-init's CVE-2026-122155 login notice is still there" >&2; exit 1
fi
if grep -qsF 'PLEASE NOTE' /etc/motd && grep -qsF 'Remove this message by editing /etc/motd' /etc/motd \
  && ! grep -qvE '^[*].*[*][[:space:]]*$|^[[:space:]]*$' /etc/motd; then
  echo "/etc/motd still holds the provider's cloud-init box" >&2; exit 1
fi
