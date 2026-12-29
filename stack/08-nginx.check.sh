# The catch-all for unknown hosts is on, the default server for 443 on IPv4 and IPv6, refuses the
# TLS handshake, and has no certificate of its own.
[ "$(readlink /etc/nginx/sites-enabled/catch-all)" = /etc/nginx/sites-available/catch-all ] || { echo 'the catch-all is off' >&2; exit 1; }
grep -qx '    listen 443 ssl default_server;' /etc/nginx/sites-available/catch-all || { echo 'the catch-all is not the IPv4 default' >&2; exit 1; }
grep -qxF '    listen [::]:443 ssl default_server;' /etc/nginx/sites-available/catch-all || { echo 'the catch-all is not the IPv6 default' >&2; exit 1; }
grep -qx '    ssl_reject_handshake on;' /etc/nginx/sites-available/catch-all || { echo 'the catch-all does not refuse the handshake' >&2; exit 1; }
if grep -q 'ssl_certificate' /etc/nginx/sites-available/catch-all; then
  echo 'the catch-all still has a certificate' >&2; exit 1
fi
[ -d /etc/nginx/ssl ]
# No old config left aside: a run that was cut off leaves one.
[ ! -e /etc/nginx/eeploi.prev ] || { echo 'an old nginx config is left aside (/etc/nginx/eeploi.prev)' >&2; exit 1; }
# nginx.conf is eeploi's, as step 8 writes it: workers as www-data, conf.d and sites-enabled read,
# server_tokens off. D-27: an nginx update keeps it. No default site of the package's.
[ "$(cat /etc/nginx/nginx.conf)" = '# Written by step 8 of the eeploi recipes.
user www-data;
worker_processes auto;
pid /run/nginx.pid;
error_log /var/log/nginx/error.log;

events {
    worker_connections 1024;
}

http {
    include /etc/nginx/mime.types;
    default_type application/octet-stream;
    sendfile on;
    tcp_nopush on;
    types_hash_max_size 2048;
    server_tokens off;
    access_log /var/log/nginx/access.log;
    gzip on;
    include /etc/nginx/conf.d/*.conf;
    include /etc/nginx/sites-enabled/*;
}' ] || { echo 'nginx.conf is not the one step 8 writes' >&2; exit 1; }
for d in sites-available sites-enabled; do [ -d "/etc/nginx/$d" ] || { echo "/etc/nginx/$d is missing" >&2; exit 1; }; done
# D-35: no site user enters nginx's log folder: root's, and only nginx's workers (www-data) pass through.
[ "$(stat -c '%F %U:%G %a' /var/log/nginx)" = 'directory root:www-data 710' ] || { echo "/var/log/nginx: not a folder, root's and www-data's, 0710" >&2; exit 1; }
# D-35: nginx's log rotation is eeploi's, as step 8 writes it, root's and 0644: 14 kept.
rotate=/etc/logrotate.d/nginx
cmp -s "$rotate" - <<'ROTATE' || { echo "$rotate: not the rotation step 8 writes" >&2; exit 1; }
# Written by step 8 of the eeploi recipes.
/var/log/nginx/*.log {
    daily
    missingok
    rotate 14
    compress
    delaycompress
    notifempty
    create 0640 www-data adm
    sharedscripts
    postrotate
        if [ -f /run/nginx.pid ]; then
            kill -USR1 "$(cat /run/nginx.pid)"
        fi
    endscript
}
ROTATE
[ "$(stat -c '%F %U:%G %a' "$rotate")" = 'regular file root:root 644' ] || { echo "$rotate: not a file, root's, 0644" >&2; exit 1; }
[ ! -e /etc/nginx/conf.d/default.conf ] || { echo "nginx's default site is on (conf.d/default.conf)" >&2; exit 1; }
# No nginx version in a header or an error page: no file nginx reads turns server_tokens on again (on
# or build), in any block. Comments don't count. A rough reading, not the probe's: a # inside a
# quoted value hides the rest of its line. nginx takes On or BUILD too.
# nginx -t below fails when nginx can't read its config.
dump=$(nginx -T 2> /dev/null) || true
config=$(printf '%s\n' "$dump" | sed 's/#.*//')
if grep -qiE "(^|[;{}])[[:space:]]*server_tokens[[:space:]]+[\"']?(on|build)[\"']?[[:space:]]*;" <<< "$config"; then
  echo 'nginx turns server_tokens on again' >&2; exit 1
fi
# nginx accepts its config. D-11: nginx -t reads the config on disk.
nginx -t
# Request bodies up to 16 MB on every site: nginx reads eeploi-uploads.conf, in http {}, where nginx
# -t above refuses a second client_max_body_size. A server block may set its own.
if ! grep -qxF '# configuration file /etc/nginx/conf.d/eeploi-uploads.conf:' <<< "$dump" \
  || ! grep -qxF 'client_max_body_size 16m;' /etc/nginx/conf.d/eeploi-uploads.conf; then
  echo 'nginx does not read client_max_body_size 16m from eeploi-uploads.conf' >&2; exit 1
fi
