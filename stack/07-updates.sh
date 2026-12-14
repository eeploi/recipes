# 7. Security updates only (and sury.org's PHP), services restarted after one, SCTP, RDS and TIPC
# blocked, no ICMP redirects, martians logged, BBR, no restart by Ctrl+Alt+Del, two login notices gone
STEP='7. Updates and kernel hardening'
# apt.conf lists add up: #clear empties Ubuntu's list of origins (50unattended-upgrades, which has the
# release pocket in it too) and any origin pattern, so security updates only is what is set: Ubuntu's
# security pocket and Ubuntu Pro's two security pockets (ESM), which do nothing on a server without
# Pro and bring universe's security fixes on one with it.
# D-6: a PHP from packages.sury.org (another PHP than Ubuntu's, step 1) gets its updates
# too: a deliberate exception to security updates only. sury.org has no security channel of its
# own, and PHP's security fixes only come as point releases. A server with Ubuntu's PHP doesn't get
# it.
{
  cat <<'APT'
#clear Unattended-Upgrade::Allowed-Origins;
#clear Unattended-Upgrade::Origins-Pattern;
Unattended-Upgrade::Allowed-Origins {
  "${distro_id}:${distro_codename}-security";
  "${distro_id}ESMApps:${distro_codename}-apps-security";
  "${distro_id}ESM:${distro_codename}-infra-security";
};
Unattended-Upgrade::Automatic-Reboot "false";
APT
  if [ -f /etc/apt/sources.list.d/sury-php.sources ]; then
    cat <<'APT'
Unattended-Upgrade::Allowed-Origins { "deb.sury.org:${distro_codename}"; };
APT
  fi
} > /etc/apt/apt.conf.d/52eeploi-unattended
# A package update keeps a config file eeploi changed (www.conf, for one) and takes the package's new
# one where nobody changed it. Without this, unattended-upgrades holds such a package back, its
# security fixes too, and apt-get in a later step would ask. It holds for every apt run, by hand too;
# a fix Ubuntu makes in a file eeploi changed is not taken.
printf 'Dpkg::Options { "--force-confdef"; "--force-confold"; };\n' > /etc/apt/apt.conf.d/52eeploi-conffiles
printf 'APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
' > /etc/apt/apt.conf.d/20auto-upgrades
# needrestart restarts the services a security update patched on its own: a reload would leave an
# old nginx binary running.
mkdir -p /etc/needrestart/conf.d
# shellcheck disable=SC2016 # the $ is meant literally
printf '$nrconf{restart} = '"'a'"';\n' > /etc/needrestart/conf.d/50-eeploi.conf
# Nothing eeploi runs uses SCTP, RDS or TIPC. The local- prefix keeps these apart from Ubuntu's own
# disable-<module>.conf files in kmod. DCCP left the kernel in 6.16.
for module in sctp rds tipc; do
  printf 'install %s /bin/false\n' "$module" > "/etc/modprobe.d/local-disable-$module.conf"
  # A server that already has it loaded drops it now; if it is in use, a reboot does.
  modprobe -r "$module" 2>/dev/null || true
done
# No interface takes or sends ICMP redirects: a server is no router, and a redirect could move its
# traffic. Martians (packets from an address that can't be) are logged. Only what Ubuntu doesn't set
# already; no IPv6 router advertisement lines, some providers route IPv6 by them. The * takes every
# interface, also one that comes later. systemd-sysctl, which reads the file at boot, applies it now.
# D-32: no IPv6 temporary addresses, as Ubuntu's cloud images set in their own file, which step 0
# deletes: a server sends from its fixed address, the one step 11 reports. all and default don't
# reach an interface that is up, so * too.
# D-32: TCP's BBR congestion control on every provider, as Vultr's image sets. No fq qdisc:
# default_qdisc doesn't reach a card that is already up, and the cards come up before
# systemd-sysctl; BBR paces itself. tcp_bbr is a module on Ubuntu's kernel: loaded now and at every
# boot, before systemd-sysctl.
echo tcp_bbr > /etc/modules-load.d/60-eeploi-bbr.conf
modprobe tcp_bbr
cat > /etc/sysctl.d/60-eeploi-network.conf <<'SYSCTL'
net.ipv4.conf.*.accept_redirects = 0
net.ipv6.conf.*.accept_redirects = 0
net.ipv4.conf.*.send_redirects = 0
net.ipv4.conf.all.log_martians = 1
net.ipv4.conf.default.log_martians = 1
net.ipv6.conf.all.use_tempaddr = 0
net.ipv6.conf.default.use_tempaddr = 0
net.ipv6.conf.*.use_tempaddr = 0
net.ipv4.tcp_congestion_control = bbr
SYSCTL
/usr/lib/systemd/systemd-sysctl /etc/sysctl.d/60-eeploi-network.conf
# D-30: UFW applies its own sysctl file at boot, after systemd-sysctl, and Ubuntu's turns martian
# logging off again: its two lines say 1 too, every other line stays. A ufw update keeps the file
# (--force-confold). A last line without a newline gets one, so a line added after it stands alone.
for key in net/ipv4/conf/{all,default}/log_martians; do
  sed -i -E -e "s|^[[:space:]]*${key}[[:space:]]*=.*|$key=1|" -e "\$a\\" /etc/ufw/sysctl.conf
  grep -qxF "$key=1" /etc/ufw/sysctl.conf || echo "$key=1" >> /etc/ufw/sysctl.conf
done
# Ctrl+Alt+Del in a provider's web console doesn't restart the server: one keystroke there could
# cut off a first boot halfway. Masking the target stops one press; CtrlAltDelBurstAction=none stops
# more than seven within two seconds, which otherwise force a reboot. A planned restart (systemctl reboot, the
# provider's reboot) still works. systemd reads the drop-in when it starts, so it starts again here,
# only when the running value isn't none yet.
systemctl mask --quiet ctrl-alt-del.target
mkdir -p /etc/systemd/system.conf.d
printf '[Manager]\nCtrlAltDelBurstAction=none\n' > /etc/systemd/system.conf.d/60-eeploi-ctrl-alt-del.conf
[ "$(systemctl show -p CtrlAltDelBurstAction --value)" = none ] || systemctl daemon-reexec
# Two login notices with nothing left to do. cloud-init's for CVE-2026-122155 asks to check the
# provider's data. Only where step 0 locked root's password: the provider's root password then
# opens nothing, and before step 7's update the only users are the deploy user and the owner's
# admin user, so nothing in it needs changing. first-boot/07-upgrade.sh removes it too, after its
# update; both go once DigitalOcean's and Vultr's images ship cloud-init 26.2-0ubuntu1~26.04.3 or
# newer. Vultr's image has a static box saying cloud-init may still be running: emptied only when
# /etc/motd holds nothing else (every line blank, or starting and ending with *).
[ ! -e /etc/eeploi/root-locked ] || rm -f /etc/update-motd.d/93-cve-cloud-init
if grep -qsF 'PLEASE NOTE' /etc/motd && grep -qsF 'Remove this message by editing /etc/motd' /etc/motd \
  && ! grep -qvE '^[*].*[*][[:space:]]*$|^[[:space:]]*$' /etc/motd; then
  : > /etc/motd
fi
