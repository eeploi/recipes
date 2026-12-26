#!/usr/bin/env bash
# The probes on a whole server, as CI builds one, with secrets planted where a probe reads: in an
# nginx server block (in a quoted ; and a comment too, and in a file after one whose } # and quote
# inside a word would put a reading out of step with nginx's), a PHP-FPM pool and ini file, apt's config,
# SSH's, the database's (MariaDB's or MySQL's option file, PostgreSQL's conf.d, as RENDER_DATABASE
# built the server) and a UFW rule's comment; Redis with a password, an IP banned, and eeploi's
# addresses in fail2ban's ignore list. bin/test-probes.sh must pass, with none of
# them in the output and the lines expected. Then a probe with a line more that prints a secret,
# writes to /etc, or writes to stderr must fail it. Last, with Redis as it was and the other secrets
# still planted, the helper's server-report must pass (bin/test-server-report.sh). The server is as it was after, also on a failure.
# For CI only, as root, in the server container.
set -euo pipefail
cd "$(dirname "$0")/.."

php=$(sed -n 's/^PHP=//p' /etc/eeploi/recipes.conf)
www=/etc/php/$php/fpm/pool.d/www.conf
planted=()
# Never in a pipe: there plant runs in a subshell, and restore wouldn't know the file.
plant() { planted+=("$1"); cat > "$1"; }
restore() {
  rm -f ${planted[@]+"${planted[@]}"} /etc/written
  [ ! -f /root/www.conf ] || cp /root/www.conf "$www"
  redis_back
  rm -f /root/www.conf
  [ -z "${copy:-}" ] || rm -rf "$copy"
  ufw delete allow 8082/tcp > /dev/null || true
  fail2ban-client set sshd unbanip 203.0.113.7 > /dev/null || true
}
# redis_back: Redis's config as it was, and the shared Redis stopped again unless it ran before (step
# 10 stops it, and its check fails while it runs).
redis_back() {
  [ -f /root/redis.conf ] || return 0
  cp /root/redis.conf /etc/redis/redis.conf
  rm /root/redis.conf
  if [ "$redis_was" = active ]; then systemctl restart redis-server; else systemctl stop redis-server; fi
}
redis_was=$(systemctl is-active redis-server || true)
trap restore EXIT

# The database step 1 installed, its secret planted, and the lines its probe and the versions probe
# print.
database=${RENDER_DATABASE:?the database the server was built with}
case "$database" in
  mariadb-server | mysql-server)
    plant "/etc/mysql/${database%-server}.conf.d/99-planted.cnf" <<< $'[mysqld]\nplanted-option = PLANTED-mysql'
    db_expect=('mysql:^option bind-address 127[.]0[.]0[.]1$' "versions:^package $database ") ;;
  postgresql)
    plant /etc/postgresql/18/main/conf.d/99-planted.conf <<< "primary_conninfo = 'host=db.example password=PLANTED-pg'"
    db_expect=('postgresql:^cluster 18/main port 5432$' 'postgresql:^cluster 18/main listen_addresses localhost$'
      'versions:^package postgresql-18 ') ;;
  *) echo "no database to probe: $database" >&2; exit 1 ;;
esac
plant /etc/nginx/conf.d/planted.conf <<'NGINX'
server {
    listen 8081;
    server_name planted.example;
    add_header X-Planted "a; listen PLANTED-nginx-quote";
    fastcgi_param APP_KEY PLANTED-nginx-param; # listen PLANTED-nginx-comment
    add_header X-A}# "
    server_tokens "
    ;
}
NGINX
plant /etc/nginx/conf.d/zz-planted.conf <<'NGINX'
server {
    listen 8083;
    location / { fastcgi_param DB_PASSWORD PLANTED-nginx-later; }
}
NGINX
nginx -t 2> /dev/null
cp "$www" /root/www.conf
printf 'env[DB_PASSWORD] = PLANTED-fpm-env\nphp_admin_value[mysqli.default_pw] = PLANTED-fpm-admin\n' >> "$www"
plant "/etc/php/$php/fpm/conf.d/99-planted.ini" <<< 'mysqli.default_pw = PLANTED-php-ini'
plant /etc/apt/apt.conf.d/99planted <<< 'Acquire::http::Proxy "http://user:PLANTED-apt@proxy.example:3128";'
plant /etc/ssh/sshd_config.d/99-planted.conf <<< 'Banner /etc/ssh/PLANTED-ssh'
ufw allow 8082/tcp comment PLANTED-ufw > /dev/null
cp /etc/redis/redis.conf /root/redis.conf
echo 'requirepass PLANTED-redis' >> /etc/redis/redis.conf
systemctl restart redis-server
fail2ban-client set sshd banip 203.0.113.7 > /dev/null

composer=$(COMPOSER_ALLOW_SUPERUSER=1 composer --version --no-plugins --no-interaction 2> /dev/null | awk '{ print $3; exit }')
npm=$(npm --version)
[[ $npm =~ ^[0-9]+[.][0-9]+[.][0-9]+$ ]] || { echo "npm --version gives no version: $npm" >&2; exit 1; }
# eeploi's addresses (bin/render.sh), in the ignore list of every jail, never show either.
secrets=(--secret PLANTED --secret 203.0.113.7 --secret 203.0.113.10 --secret 2001:db8::10)
args=("${secrets[@]}")
# The OS's own security updates, as step 7 sets them: Ubuntu's by origin, Debian's by its pattern.
# shellcheck source=bin/os-folders.sh
. bin/os-folders.sh
# shellcheck disable=SC2016 # the ${} is apt's
case "$(os_folder)" in
  debian-*) apt_security='apt:^origin-pattern origin=Debian,codename=[$][{]distro_codename[}]-security,label=Debian-Security$' ;;
  *) apt_security='apt:^allowed-origin [$][{]distro_id[}]:[$][{]distro_codename[}]-security$' ;;
esac
# shellcheck disable=SC2016 # the ${} is apt's
for expect in 'ssh:^port 10022$' 'ssh:^permitrootlogin no$' 'ssh:^passwordauthentication no$' 'ssh:^allowgroups deploy$' 'ssh:^allowgroups sudo$' 'ssh:^allowgroups eeploi-ssh$' \
  'ufw:^status active$' 'ufw:^rule 10022/tcp ALLOW IN Anywhere$' 'ufw:^rule 8082/tcp ALLOW IN Anywhere$' \
  'fail2ban:^running yes$' 'fail2ban:^jail sshd banned 1 total-banned 1 ' 'fail2ban:^jail recidive banned ' \
  'apt:^dpkg-option --force-confold$' "$apt_security" \
  'apt:^updates [0-9]+$' 'apt:^security-updates [0-9]+$' \
  'kernel:^module sctp blocked not-loaded$' 'kernel:^sysctl net[.]ipv4[.]conf[.][*][.]send_redirects 0$' \
  'nginx:^server [0-9]+ ssl_reject_handshake on$' 'nginx:^server [0-9]+ listen 443 ssl default_server$' \
  'nginx:^server [0-9]+ server_name planted[.]example$' 'nginx:^server [0-9]+ listen 8081$' 'nginx:^server [0-9]+ listen 8083$' \
  'nginx:^http fastcgi_buffer_size 32k$' 'nginx:^http real_ip_header CF-Connecting-IP$' \
  'nginx:^http server_tokens off$' 'nginx:^nginx-conf-dpkg-dist no$' \
  "php-fpm:^pool $php www pm[.]max_children 2\$" "php-fpm:^pool $php www listen[.]mode 0600\$" \
  "php-fpm:^ini $php expose_php Off\$" "php-fpm:^ini $php opcache[.]validate_permission On\$" \
  'redis:^listen 127[.]0[.]0[.]1:6379$' 'redis:^password yes$' \
  'versions:^package nginx ' "versions:^package php$php-fpm " 'versions:^package nodejs ' 'versions:^package redis-server ' \
  "versions:^npm $npm\$" "versions:^composer $composer\$" "${db_expect[@]}"; do
  args+=(--expect "$expect")
done
bin/test-probes.sh "${args[@]}"

copy=$(mktemp -d)
cp -a . "$copy/recipes"
for line in 'echo leak PLANTED-x' 'touch /etc/written' 'echo oops >&2'; do
  cp stack/04-ssh.probe.sh "$copy/recipes/stack/"
  echo "$line" >> "$copy/recipes/stack/04-ssh.probe.sh"
  if out=$("$copy/recipes/bin/test-probes.sh" --secret PLANTED); then echo "$out"; echo "a probe with $line passed"; exit 1; fi
  rm -f /etc/written
done
echo 'probes on the server ok'

# The helper's report, with the other secrets still planted: the checks and probes recipe-run kept.
# Redis first as step 10 left it, or its check fails.
redis_back
bin/test-server-report.sh "${secrets[@]}"
