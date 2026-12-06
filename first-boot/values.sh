# The first boot's values, in /etc/eeploi/first-boot.conf: root's, 0600, deleted after the release
# ran or at the first failure. eeploi gives the whole file as one base64 string, so no value is ever
# shell code here; first-boot/start.sh reads and checks every line, in the user data and in every
# step of the release.
# D-33: the user data holds no other value than this string and the helper's download.
[ ! -L /etc/eeploi ] || { echo '/etc/eeploi is a link, nothing changed' >&2; exit 1; }
mkdir -p /etc/eeploi
chown root:root /etc/eeploi
chmod 755 /etc/eeploi
rm -f /etc/eeploi/first-boot.conf
(umask 077 && printf '%s' '{values}' | base64 -d > /etc/eeploi/first-boot.conf)
