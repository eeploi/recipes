# 1. Packages: nginx, PHP and Node from Ubuntu's own archive, a pinned npm on top, and the database
#    the user data names (DATABASE), if any. Another PHP than Ubuntu's comes from packages.sury.org,
#    which the step before added (01-php-source.sh).
STEP='1. Packages'
# D-5: Ubuntu's PHP, or another one from packages.sury.org.
# The Launchpad PPA an older release added has no builds for new Ubuntu releases: its source and
# key go, whatever the PHP.
rm -f /etc/apt/keyrings/ondrej.asc /etc/apt/trusted.gpg.d/ondrej-ubuntu-php.gpg /etc/apt/trusted.gpg.d/ondrej-ubuntu-php.gpg~ \
  /etc/apt/sources.list.d/ondrej-ubuntu-php-*.list /etc/apt/sources.list.d/ondrej-ubuntu-php-*.sources
apt-get update -q
apt-get install -yq curl gnupg ca-certificates unzip git ufw fail2ban unattended-upgrades needrestart acl minisign
# Without recommends: here they brought a desktop terminal (alacritty), fonts, X11 tools and webpack;
# every program a site needs is a dependency. The line above keeps its few (fail2ban's).
apt-get install -yq --no-install-recommends nginx redis-server supervisor nodejs npm ${DATABASE:+"$DATABASE"} \
  php$PHP-fpm php$PHP-cli php$PHP-common php$PHP-curl php$PHP-mbstring php$PHP-xml php$PHP-zip \
  php$PHP-bcmath php$PHP-intl php$PHP-gd php$PHP-redis php$PHP-mysql php$PHP-pgsql php$PHP-sqlite3
# Ubuntu's own npm can't read an `npm:` alias in `overrides`, which current lockfiles use.
npm install -g --no-audit --no-fund --fetch-retries=5 npm@11.21.3
# The pinned npm takes over Ubuntu's builtin config: without globalignorefile, which npm warns about
# on every run, and without the update notice, as eeploi pins npm. Written whole, so a run again
# gives the same file.
NPMRC=/usr/local/lib/node_modules/npm/npmrc
NPMRC_TMP=$(mktemp "$NPMRC.XXXXXX")
{ [ ! -f "$NPMRC" ] || grep -vE '^[[:space:]]*(globalignorefile|update-notifier)[[:space:]]*=' "$NPMRC" || true; echo 'update-notifier=false'; } > "$NPMRC_TMP"
chmod 644 "$NPMRC_TMP"
mv -f "$NPMRC_TMP" "$NPMRC"
[ -x /usr/local/bin/composer ] || curl -fsSL --retry 5 --retry-all-errors https://getcomposer.org/installer | php -- --install-dir=/usr/local/bin --filename=composer
