# Every program a site needs is installed. Composer and the pinned npm by their path in /usr/local/bin:
# the helper runs checks with PATH=/usr/sbin:/usr/bin:/sbin:/bin, where command -v finds neither.
for program in nginx "php$PHP" "php-fpm$PHP" redis-server supervisord node ufw fail2ban-client minisign; do
  command -v "$program" >/dev/null || { echo "$program is missing" >&2; exit 1; }
done
# PHP loads the gmp, soap and bz2 extensions step 1 installs, on the command line and in FPM.
for php in "php$PHP" "php-fpm$PHP"; do
  php_modules=$("$php" -m) || { echo "$php -m failed" >&2; exit 1; }
  for module in gmp soap bz2; do
    grep -qxF "$module" <<< "$php_modules" || { echo "$php lacks PHP's $module extension" >&2; exit 1; }
  done
done
for program in /usr/local/bin/composer /usr/local/bin/npm; do
  [ -x "$program" ] || { echo "$program is missing" >&2; exit 1; }
done
# Composer is the release step 1 pins, byte for byte (its COMPOSER_SHA256), root's and 0755.
[ "$(sha256sum < /usr/local/bin/composer)" = '04f8b003da4e3a2459056591fbfebd02b4dc3e5adeb158616b90cf55a65113ec  -' ] \
  || { echo 'Composer is not the pinned release' >&2; exit 1; }
[ "$(stat -c %U:%G:%a /usr/local/bin/composer)" = root:root:755 ] || { echo 'Composer is not root'\''s and 0755' >&2; exit 1; }
# npm is the release step 1 pins (its NPM_VERSION), read from its package.json: a check runs no npm.
[ "$(sed -n 's/^  "version": "\([^"]*\)",*$/\1/p' /usr/local/lib/node_modules/npm/package.json | head -n 1)" = '11.21.3' ] \
  || { echo 'npm is not the pinned release' >&2; exit 1; }
# The pinned npm's builtin config has no globalignorefile, and turns the update notice off, once.
[ "$(grep -E '^[[:space:]]*(globalignorefile|update-notifier)[[:space:]]*=' /usr/local/lib/node_modules/npm/npmrc)" = 'update-notifier=false' ]
# Another PHP than Ubuntu's own (8.5) comes from packages.sury.org: apt checks it with the key
# step 1 pins (15058500A0235D97F5D10063B188E2B695BD4743), byte for byte, and the source is
# that one. The Launchpad PPA's source and key are gone.
if compgen -G '/etc/apt/sources.list.d/ondrej-ubuntu-php-*' >/dev/null || compgen -G '/etc/apt/trusted.gpg.d/ondrej-ubuntu-php*' >/dev/null \
  || [ -e /etc/apt/keyrings/ondrej.asc ]; then
  echo 'the Launchpad PPA is still a source' >&2; exit 1
fi
if [ "$PHP" != 8.5 ] || [ -e /etc/apt/sources.list.d/sury-php.sources ]; then
  [ "$(sha256sum < /etc/apt/keyrings/sury-php.asc)" = '8d2fc1d4a291afb9f7e4cb2b6f263a73ca74107bc40bf5cfd6346acc31506f3d  -' ]
  [ "$(cat /etc/apt/sources.list.d/sury-php.sources)" = "$(printf 'Types: deb\nURIs: https://packages.sury.org/php\nSuites: %s\nComponents: main\nSigned-By: /etc/apt/keyrings/sury-php.asc' "$VERSION_CODENAME")" ]
fi
