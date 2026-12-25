# Every program a site needs is installed. Composer by its path in /usr/local/bin: the helper runs
# checks with PATH=/usr/sbin:/usr/bin:/sbin:/bin, where command -v doesn't find it.
for program in nginx "php$PHP" "php-fpm$PHP" redis-server supervisord node npm ufw fail2ban-client minisign; do
  command -v "$program" >/dev/null || { echo "$program is missing" >&2; exit 1; }
done
# PHP loads the gmp, soap and bz2 extensions step 1 installs, on the command line and in FPM.
for php in "php$PHP" "php-fpm$PHP"; do
  php_modules=$("$php" -m) || { echo "$php -m failed" >&2; exit 1; }
  for module in gmp soap bz2; do
    grep -qxF "$module" <<< "$php_modules" || { echo "$php lacks PHP's $module extension" >&2; exit 1; }
  done
done
[ -x /usr/local/bin/composer ] || { echo '/usr/local/bin/composer is missing' >&2; exit 1; }
# Composer is the release step 1 pins, byte for byte (its COMPOSER_SHA256), root's and 0755.
[ "$(sha256sum < /usr/local/bin/composer)" = '04f8b003da4e3a2459056591fbfebd02b4dc3e5adeb158616b90cf55a65113ec  -' ] \
  || { echo 'Composer is not the pinned release' >&2; exit 1; }
[ "$(stat -c %U:%G:%a /usr/local/bin/composer)" = root:root:755 ] || { echo 'Composer is not root'\''s and 0755' >&2; exit 1; }
# npm's global config turns its update notice off, and holds nothing else; no npm of an older
# release in /usr/local, ahead of Node.js's.
[ "$(cat /usr/etc/npmrc)" = 'update-notifier=false' ] || { echo "npm's global config is not the one step 1 writes" >&2; exit 1; }
if [ -e /usr/local/lib/node_modules/npm ] || [ -e /usr/local/bin/npm ]; then echo "an older release's npm is in /usr/local" >&2; exit 1; fi
# The Launchpad PPA's source and key are gone.
if compgen -G '/etc/apt/sources.list.d/ondrej-ubuntu-php-*' >/dev/null || compgen -G '/etc/apt/trusted.gpg.d/ondrej-ubuntu-php*' >/dev/null \
  || [ -e /etc/apt/keyrings/ondrej.asc ]; then
  echo 'the Launchpad PPA is still a source' >&2; exit 1
fi
# D-35: each project's own source, read with its own key only, the key step 1 pins (its SHA-256), and
# each package installed from it, at the major of this release (by the version each source gives):
# pinned_source NAME SHA256 URI SUITE COMPONENT, then from_source PACKAGE PATTERN.
pinned_source() {
  [ "$(sha256sum < "/etc/apt/keyrings/$1.asc")" = "$2  -" ] || { echo "/etc/apt/keyrings/$1.asc is not the key step 1 pins" >&2; exit 1; }
  [ "$(cat "/etc/apt/sources.list.d/$1.sources")" = "$(printf 'Types: deb\nURIs: %s\nSuites: %s\nComponents: %s\nSigned-By: /etc/apt/keyrings/%s.asc' "$3" "$4" "$5" "$1")" ] \
    || { echo "/etc/apt/sources.list.d/$1.sources is not the source step 1 writes" >&2; exit 1; }
}
installed() { [ "$(dpkg-query -W -f '${db:Status-Status}' "$1" 2> /dev/null)" = installed ]; }
from_source() {
  local status
  status=$(dpkg-query -W -f '${db:Status-Status} ${Version}' "$1" 2> /dev/null) || true
  [[ $status == 'installed '* ]] || { echo "$1 is not installed" >&2; exit 1; }
  [[ ${status#installed } =~ $2 ]] || { echo "$1 ${status#installed } is not from its source at the major step 1 holds" >&2; exit 1; }
}
# nginx: nginx.org's 1.30, held there by its pin.
pinned_source nginx 9e1dde9a3501229679707fc7581379c488a00b2f936292ae11bfb9f992f47171 https://nginx.org/packages/ubuntu "$VERSION_CODENAME" nginx
[ "$(cat /etc/apt/preferences.d/nginx.pref)" = "$(printf 'Package: nginx\nPin: version 1.30.*\nPin-Priority: 990')" ] \
  || { echo '/etc/apt/preferences.d/nginx.pref is not the pin step 1 writes' >&2; exit 1; }
from_source nginx '^1\.30\.[0-9]+-[0-9]+~'
# PHP: packages.sury.org's (D-12: its key expires 2028-02-04).
pinned_source sury-php 8d2fc1d4a291afb9f7e4cb2b6f263a73ca74107bc40bf5cfd6346acc31506f3d https://packages.sury.org/php "$VERSION_CODENAME" main
from_source "php$PHP-fpm" "^${PHP//./\\.}\\.[0-9]+-[^-]*\\+debsuryorg"
# Node.js: NodeSource's 24.
pinned_source nodesource b42e0321dabdc24e892115da705cf061167eac12a317f23d329862d0aa0a271d https://deb.nodesource.com/node_24.x nodistro main
from_source nodejs '^24\.[0-9]+\.[0-9]+-[0-9]+nodesource[0-9]+$'
# Redis: packages.redis.io's 8, held there by its pin.
pinned_source redis 55a8b326eaac745c3fdf3e3be75d3dde0190464efa02a66e192abefbd545accf https://packages.redis.io/deb "$VERSION_CODENAME" main
[ "$(cat /etc/apt/preferences.d/redis.pref)" = "$(printf 'Package: redis redis-server redis-tools redis-sentinel\nPin: version 6:8.*\nPin-Priority: 990')" ] \
  || { echo '/etc/apt/preferences.d/redis.pref is not the pin step 1 writes' >&2; exit 1; }
from_source redis-server '^6:8\.[0-9]+\.[0-9]+-[0-9]+rl[0-9]+~'
# The database: a check has no DATABASE, so it goes by what is there. A database's source, or its
# server installed, needs both: that source, and that server from it. MySQL listens on 127.0.0.1
# only.
if installed mariadb-server || [ -e /etc/apt/sources.list.d/mariadb.sources ]; then
  pinned_source mariadb 00adb387f4c12e8982cfc28165d225695621494354cd58108c6845063bfb74b5 https://deb.mariadb.org/12.3/ubuntu "$VERSION_CODENAME" main
  from_source mariadb-server '^1:12\.3\.[0-9]+\+maria~'
fi
if installed mysql-server || [ -e /etc/apt/sources.list.d/mysql.sources ]; then
  pinned_source mysql a4bcd9f16a53cc763f87b9955dbcdced33c7aa90296b157eb6ceef0f156f4327 https://repo.mysql.com/apt/ubuntu "$VERSION_CODENAME" mysql-9.7-lts
  from_source mysql-server '^9\.7\.[0-9.]+-[0-9]+ubuntu'
  [ "$(cat /etc/mysql/mysql.conf.d/eeploi.cnf)" = "$(printf '[mysqld]\nbind-address = 127.0.0.1\nmysqlx-bind-address = 127.0.0.1')" ] \
    || { echo '/etc/mysql/mysql.conf.d/eeploi.cnf is not the file step 1 writes' >&2; exit 1; }
fi
postgresql=$(dpkg-query -W -f '${db:Status-Status} ${Package}\n' 'postgresql-[0-9]*' 2> /dev/null) || true
if grep -qE '^installed postgresql-[0-9]+$' <<< "$postgresql" || [ -e /etc/apt/sources.list.d/pgdg.sources ]; then
  pinned_source pgdg 0144068502a1eddd2a0280ede10ef607d1ec592ce819940991203941564e8e76 https://apt.postgresql.org/pub/repos/apt "$VERSION_CODENAME-pgdg" main
  from_source postgresql-18 '^18\.[0-9]+-[0-9]+\.pgdg'
fi
