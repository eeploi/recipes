# 8. nginx: eeploi's own nginx.conf (no version in its headers and error pages), room for large
#    headers, request bodies up to 16 MB, no default site, a catch-all that refuses the TLS handshake
#    for unknown hosts; the old config comes back when nginx refuses the new one or doesn't reload.
#    eeploi's own rotation of nginx's logs, 14 days kept
STEP='8. nginx'
# The files this step changes stay aside until nginx takes the new config, and come back if it
# doesn't: a live server keeps serving its sites. A copy left aside by a run that was cut off is the
# old config, so it stays. Every file this step writes or removes is in nginx_files.
nginx_files='/etc/nginx/nginx.conf /etc/nginx/conf.d/eeploi-fastcgi.conf /etc/nginx/conf.d/eeploi-uploads.conf
/etc/nginx/conf.d/default.conf /etc/nginx/sites-enabled/default /etc/nginx/sites-available/catch-all /etc/nginx/sites-enabled/catch-all
/etc/nginx/ssl/catch-all.crt /etc/nginx/ssl/catch-all.key'
nginx_prev=/etc/nginx/eeploi.prev
nginx_present() { [ -e "$1" ] || [ -L "$1" ]; }
if [ ! -d "$nginx_prev" ]; then
  rm -rf "$nginx_prev.new"
  mkdir "$nginx_prev.new"
  for f in $nginx_files; do
    ! nginx_present "$f" || cp -a --parents "$f" "$nginx_prev.new"
  done
  mv "$nginx_prev.new" "$nginx_prev"
fi
# A copy left aside by an older release has no nginx.conf, which that release never changed: the one
# here is the old one. Without it, a restore would remove nginx.conf.
if [ ! -e "$nginx_prev/etc/nginx/nginx.conf" ]; then
  mkdir -p "$nginx_prev/etc/nginx"
  cp -a /etc/nginx/nginx.conf "$nginx_prev/etc/nginx/nginx.conf.new"
  mv "$nginx_prev/etc/nginx/nginx.conf.new" "$nginx_prev/etc/nginx/nginx.conf"
fi
# Each file comes back in one rename, so a restore cut off halfway never leaves nginx.conf missing.
nginx_restore() {
  for f in $nginx_files; do
    if nginx_present "$nginx_prev$f"; then
      rm -f "$nginx_prev/.restore"
      cp -a "$nginx_prev$f" "$nginx_prev/.restore"
      mv -fT "$nginx_prev/.restore" "$f"
    else
      rm -f "$f"
    fi
  done
  rm -rf "$nginx_prev"
}
# The old config back, taken by a running nginx again, and the step fails.
# D-14: another failure in between restores on the next run.
nginx_refused() {
  nginx_restore
  systemctl try-reload-or-restart nginx || true
  echo "$1" >&2
  exit 1
}
# D-35: eeploi's own nginx.conf, written whole, the same for nginx.org's package and for Ubuntu's (on
# a server built earlier, as this step runs on a live server too). Workers run as www-data, as
# Ubuntu's did: eeploi-helper reads the user from this file, and site isolation counts on it. It
# reads conf.d and sites-enabled, the folders made below, where eeploi-helper links each site.
# No nginx version or build name in the Server header and on error pages (server_tokens off). D-27:
# an nginx update keeps this nginx.conf.
cat > /etc/nginx/nginx.conf <<'NGINX'
# Written by step 8 of the eeploi recipes.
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
}
NGINX
install -d -m 755 /etc/nginx/sites-available /etc/nginx/sites-enabled
# The security policy and Vite's preload Link headers outgrow nginx's default 4k buffer: a 502.
cat > /etc/nginx/conf.d/eeploi-fastcgi.conf <<'NGINX'
fastcgi_buffer_size 32k;
fastcgi_buffers 16 16k;
NGINX
# Request bodies up to 16 MB on every site: a phone photo and the rest of its form, above Livewire's
# 12 MB a file. A larger one gets a 413 before PHP reads it; PHP's limits are the same (step 2).
# nginx refuses a second one in http {}: where another conf.d file already sets one, nginx -t below
# fails and the old config comes back.
cat > /etc/nginx/conf.d/eeploi-uploads.conf <<'NGINX'
client_max_body_size 16m;
NGINX
# No default site: nginx.org's (conf.d/default.conf), or Ubuntu's on a server built earlier.
rm -f /etc/nginx/conf.d/default.conf /etc/nginx/sites-enabled/default
# The catch-all for unknown hosts refuses the TLS handshake before any HTTP, so it needs no
# certificate: the self-signed one an older release made goes.
install -d -m 755 /etc/nginx/ssl
rm -f /etc/nginx/ssl/catch-all.crt /etc/nginx/ssl/catch-all.key
cat > /etc/nginx/sites-available/catch-all <<'NGINX'
server {
    listen 443 ssl default_server;
    listen [::]:443 ssl default_server;
    ssl_reject_handshake on;
}
NGINX
ln -sfn /etc/nginx/sites-available/catch-all /etc/nginx/sites-enabled/catch-all
# A running nginx takes the config now; a stopped one stays stopped.
nginx -t || nginx_refused 'nginx refuses its config, it is as it was'
# D-13: a reload nginx takes, then rejects, isn't caught here.
systemctl try-reload-or-restart nginx || nginx_refused 'nginx did not reload, its config is as it was'
rm -rf "$nginx_prev"
# D-35: nginx's log rotation, eeploi's own, written whole like nginx.conf over the package's (D-27: an
# nginx update keeps it, and logrotate skips the package's new one, left as .dpkg-dist): every log in
# /var/log/nginx, a site's too, daily, 14 kept, compressed but the newest, none while empty; then
# nginx opens its logs again. nginx.org's keeps 52. A new log is www-data's, the workers' user, as
# nginx makes it when it opens the log again; nginx.org's own user isn't there with Ubuntu's nginx.
# Not nginx's config, so not set aside above. Through a pipe: Ubuntu's install (uutils) refused a
# here-document on stdin where the file was already there, as the package's is.
cat <<'ROTATE' | install -D -m 644 /dev/stdin /etc/logrotate.d/nginx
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
