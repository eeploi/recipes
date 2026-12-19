# 2. Deploy user, SSH key only; PHP-FPM's stock pool closed, no PHP version in a header, uploads up
#    to 16 MB
STEP='2. Deploy user'
# The user, only when it does not exist yet; its password locked either way: it logs in with a key only.
id "$DEPLOY_USER" > /dev/null 2>&1 || useradd -m -s /bin/bash "$DEPLOY_USER"
passwd -l "$DEPLOY_USER" > /dev/null
# eeploi's key (DEPLOY_KEY), only from eeploi's own addresses (TRUSTED_IPS), no forwarding: an older
# line for the same key is replaced. ~/.eeploi is eeploi's own folder (deploys), the user's alone. Written as the user itself: root never writes inside a home the
# user controls.
[ ! -L "/home/$DEPLOY_USER" ] || { echo "/home/$DEPLOY_USER is a link, nothing changed" >&2; exit 1; }
read -ra deploy_ips <<< "$TRUSTED_IPS"
deploy_from=$(IFS=,; echo "${deploy_ips[*]}")
[ -n "$deploy_from" ] || { echo "TRUSTED_IPS is empty: no address for eeploi's key, nothing changed" >&2; exit 1; }
read -r deploy_type deploy_blob _ <<< "$DEPLOY_KEY"
# shellcheck disable=SC2016 # the $ are for the user's shell
runuser -u "$DEPLOY_USER" -- bash -c '
set -eu
umask 077
for path in "$3/.ssh" "$3/.eeploi" "$3/.ssh/authorized_keys"; do
  [ ! -L "$path" ] || { echo "$path is a link, nothing changed" >&2; exit 1; }
done
mkdir -p "$3/.ssh" "$3/.eeploi"
chmod 700 "$3/.ssh" "$3/.eeploi"
touch "$3/.ssh/authorized_keys"
tmp=$(mktemp "$3/.ssh/.authorized_keys.XXXXXX")
{ grep -vF "$2" "$3/.ssh/authorized_keys" || true; echo "$1"; } > "$tmp"
chmod 600 "$tmp"
mv -f "$tmp" "$3/.ssh/authorized_keys"' authorize-key "from=\"$deploy_from\",restrict $DEPLOY_KEY" "$deploy_type $deploy_blob" "/home/$DEPLOY_USER" < /dev/null
# Each site runs as its own user, in a PHP-FPM pool of its own (eeploi-helper php-pool-write). FPM
# needs one pool to start: [www] stays www-data's, on demand, so it holds no processes, two at most,
# and nothing reaches it: its socket is root's, 0600 (nginx runs as www-data).
sed -i -e 's/^pm = .*/pm = ondemand/' -e 's/^pm\.max_children = .*/pm.max_children = 2/' \
  -e 's/^;\?listen\.owner = .*/listen.owner = root/' -e 's/^;\?listen\.group = .*/listen.group = root/' \
  -e 's/^;\?listen\.mode = .*/listen.mode = 0600/' /etc/php/$PHP/fpm/pool.d/www.conf
# No X-Powered-By header with the PHP version, and no upload progress in the session: Laravel
# doesn't use it, and PHP advises it off for CVE-2026-115560. Uploads up to 16 MB, a request and
# each file, as nginx takes them (step 8); memory_limit stays PHP's. A file of its own:
# eeploi-helper rewrites 90-eeploi.ini.
printf '%s\n' '; Written by eeploi at first boot.' 'expose_php = Off' 'session.upload_progress.enabled = 0' \
  'post_max_size = 16M' 'upload_max_filesize = 16M' > /etc/php/$PHP/fpm/conf.d/80-eeploi-server.ini
# The pools share one OPcache: a site runs another's cached script only if it may read the file.
printf '; Written by eeploi at first boot; eeploi-helper (php-pool-write) keeps it.\nopcache.validate_permission = 1\n' > /etc/php/$PHP/fpm/conf.d/90-eeploi.ini
# Only root and the deploy user get a crontab or an at job: a site's schedule goes through eeploi
# into /etc/cron.d, so a hacked site can't plant a job of its own to stay in.
printf 'root\n%s\n' "$DEPLOY_USER" | tee /etc/cron.allow > /etc/at.allow
chmod 644 /etc/cron.allow /etc/at.allow
