# The first boot's values for the steps of the release, in /etc/eeploi/first-boot.conf: root's, 0600,
# deleted after the release ran. Data, never bash: a quoted here-document, one KEY=value a line.
# first-boot/start.sh reads and checks them, in the user data and in every step of the release.
# D-33: the steps of the release hold no other values than the helper's.
[ ! -L /etc/eeploi ] || { echo '/etc/eeploi is a link, nothing changed' >&2; exit 1; }
mkdir -p /etc/eeploi
chown root:root /etc/eeploi
chmod 755 /etc/eeploi
rm -f /etc/eeploi/first-boot.conf
(umask 077 && cat > /etc/eeploi/first-boot.conf) <<'EEPLOI_VALUES'
REPORT_URL={report_url}
DEPLOY_KEY={deploy_key}
TRUSTED_IPS={trusted_ips}
RANGES={ranges}
DATABASE={database}
ADMIN_USER={admin_user}
ADMIN_KEY={admin_key}
ADMIN_HASH={admin_hash}
EEPLOI_VALUES
