# 1. Packages: nginx, PHP and Node from Ubuntu's own archive, a pinned npm on top, and the database
#    the user data names (DATABASE), if any. Only another PHP version than Ubuntu's adds
#    packages.sury.org, as a fixed source with a pinned key.
STEP='1. Packages'
# D-5: Ubuntu's PHP, or another one from packages.sury.org.
# The Launchpad PPA an older release added has no builds for new Ubuntu releases: its source and
# key go, whatever the PHP.
rm -f /etc/apt/keyrings/ondrej.asc /etc/apt/trusted.gpg.d/ondrej-ubuntu-php.gpg /etc/apt/trusted.gpg.d/ondrej-ubuntu-php.gpg~ \
  /etc/apt/sources.list.d/ondrej-ubuntu-php-*.list /etc/apt/sources.list.d/ondrej-ubuntu-php-*.sources
apt-get update -q
apt-get install -yq curl gnupg ca-certificates unzip git ufw fail2ban unattended-upgrades needrestart acl minisign
# The PHP source: only for another PHP than Ubuntu 26.04's own (8.5).
if [ "$PHP" != 8.5 ]; then
# D-5: another PHP than Ubuntu's own comes from packages.sury.org/php (Ondřej Surý), a fixed
# source with its signing key pinned, 15058500A0235D97F5D10063B188E2B695BD4743 (RSA 3072, from
# https://packages.sury.org/php/apt.gpg; D-12: it expires 2028-02-04). It replaces the Launchpad
# PPA, removed above. Suites: resolute, Ubuntu 26.04's codename.
install -d -m 755 /etc/apt/keyrings
cat > /etc/apt/keyrings/sury-php.asc <<'KEY'
-----BEGIN PGP PUBLIC KEY BLOCK-----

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
dIWqjhhcyJCHsdyUkP0=
=uUxL
-----END PGP PUBLIC KEY BLOCK-----
KEY
cat > /etc/apt/sources.list.d/sury-php.sources <<'SOURCES'
Types: deb
URIs: https://packages.sury.org/php
Suites: resolute
Components: main
Signed-By: /etc/apt/keyrings/sury-php.asc
SOURCES
# While packages.sury.org syncs its mirrors, an index can have the wrong size for a while. apt-get
# update reads this source only (Ubuntu's were updated just above, and keep their lists). On a
# sync error it tries again every 60 s, for ten minutes, then stops step 1 with a message; on any
# other error it stops at once, with apt's first error. Either is the last line of the step's
# output, the line a first boot reports. No fallback to Ubuntu's PHP: the server gets the PHP
# version chosen.
SURY_UNTIL=$(($(date +%s) + 600))
until SURY_OUT=$(apt-get update -q -o Dir::Etc::SourceList=/etc/apt/sources.list.d/sury-php.sources \
  -o Dir::Etc::SourceParts=- -o APT::Get::List-Cleanup=0 2>&1); do
  # On stderr, as the line after it, so the two reach the first boot's output in this order.
  printf '%s\n' "$SURY_OUT" >&2
  grep -qE 'File has unexpected size|Hash Sum mismatch' <<< "$SURY_OUT" || { grep -m 1 '^E: ' <<< "$SURY_OUT" >&2 || true; exit 1; }
  [ "$(date +%s)" -lt "$SURY_UNTIL" ] || { echo 'The PHP source is updating; try again later.' >&2; exit 1; }
  sleep 60
done
printf '%s\n' "$SURY_OUT"
fi
# Without recommends: here they brought a desktop terminal (alacritty), fonts, X11 tools and webpack;
# every program a site needs is a dependency. The line above keeps its few (fail2ban's).
# gmp, soap and bz2 too: apps require them (gmp: elliptic-curve crypto) and a developer's PHP has them.
apt-get install -yq --no-install-recommends nginx redis-server supervisor nodejs npm ${DATABASE:+"$DATABASE"} \
  php$PHP-fpm php$PHP-cli php$PHP-common php$PHP-curl php$PHP-mbstring php$PHP-xml php$PHP-zip \
  php$PHP-bcmath php$PHP-intl php$PHP-gd php$PHP-redis php$PHP-mysql php$PHP-pgsql php$PHP-sqlite3 \
  php$PHP-gmp php$PHP-soap php$PHP-bz2
# The downloads below run only once checked: pinned_download NAME URL SHA256 FILE downloads URL to
# FILE, a temp file the caller made, and checks it against its pinned SHA256. A download that fails
# or doesn't match: FILE goes, and the step stops with a message.
pinned_download() {
  curl -fsSL --retry 5 --retry-all-errors -o "$4" "$2" || { rm -f "$4"; echo "$1 did not download." >&2; exit 1; }
  [ "$(sha256sum < "$4")" = "$3  -" ] || { rm -f "$4"; echo "$1 does not match its pinned SHA-256." >&2; exit 1; }
}
# Ubuntu's own npm can't read an `npm:` alias in `overrides`, which current lockfiles use. npm: one
# pinned release, the registry's tarball checked against its pinned SHA-256, installed from that file.
# It bundles what it needs, so the install fetches nothing (--offline). A bump is these two lines,
# and the version in the check.
NPM_VERSION=11.21.3
NPM_SHA256=ee5fc68e724c4bdba38db9d96d9c661d4e736e4be7001ae44d2fbbaa52159514
NPM_TGZ=$(mktemp --suffix=.tgz)
pinned_download "npm $NPM_VERSION" "https://registry.npmjs.org/npm/-/npm-$NPM_VERSION.tgz" "$NPM_SHA256" "$NPM_TGZ"
npm install -g --offline --no-audit --no-fund "$NPM_TGZ" || { rm -f "$NPM_TGZ"; echo "npm $NPM_VERSION did not install." >&2; exit 1; }
rm -f "$NPM_TGZ"
# The pinned npm takes over Ubuntu's builtin config: without globalignorefile, which npm warns about
# on every run, and without the update notice, as eeploi pins npm. Written whole, so a run again
# gives the same file.
NPMRC=/usr/local/lib/node_modules/npm/npmrc
NPMRC_TMP=$(mktemp "$NPMRC.XXXXXX")
{ [ ! -f "$NPMRC" ] || grep -vE '^[[:space:]]*(globalignorefile|update-notifier)[[:space:]]*=' "$NPMRC" || true; echo 'update-notifier=false'; } > "$NPMRC_TMP"
chmod 644 "$NPMRC_TMP"
mv -f "$NPMRC_TMP" "$NPMRC"
# Composer: one pinned release, checked against its pinned SHA-256 before it is installed. A bump is
# these two lines, and the SHA-256 in the check. Any other Composer in its place is replaced; a
# download that fails or doesn't match leaves the one there as it was. It is root's and 0755, also
# when the one there had the right bytes.
COMPOSER_VERSION=2.11.3
COMPOSER_SHA256=04f8b003da4e3a2459056591fbfebd02b4dc3e5adeb158616b90cf55a65113ec
COMPOSER=/usr/local/bin/composer
if ! { [ -f "$COMPOSER" ] && [ "$(sha256sum < "$COMPOSER")" = "$COMPOSER_SHA256  -" ]; }; then
  COMPOSER_TMP=$(mktemp "$COMPOSER.XXXXXX")
  pinned_download "Composer $COMPOSER_VERSION" "https://getcomposer.org/download/$COMPOSER_VERSION/composer.phar" "$COMPOSER_SHA256" "$COMPOSER_TMP"
  mv -fT "$COMPOSER_TMP" "$COMPOSER"
fi
chown root:root "$COMPOSER"
chmod 755 "$COMPOSER"
