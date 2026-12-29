#!/usr/bin/env bash
# Step 10's stop order (D-36: Supervisor's drop-in; D-37: the rest), as root in the always steps'
# container (systemd, with cron and Supervisor from Ubuntu and nginx from nginx.org, no database
# and no PHP), after bin/run-twice.sh has run step 10. For CI only.
# - The check fails with a line more in each file step 10 writes, another owner, another mode, a link
#   to the same lines; with Supervisor's drop-in on disk but not loaded (Ubuntu's own unit says
#   KillMode=process); with a file loaded without one of its lines or units (Supervisor's stop
#   timeout; nginx's Before= Supervisor and the wait; the wait's After=, Before= or stop timeout); with
#   the wait disabled or stopped (a stop while cron runs ends at once); with a PHP-FPM (a stand-in
#   php8.4-fpm.service) without its drop-in or loaded without its Before=; and with a database unit
#   (a stand-in mariadb.service) that Supervisor, the wait, nginx or PHP-FPM is loaded without being
#   after. After each, the step puts it right again, and the check passes. With none of the three
#   database units there, Supervisor starts.
# - One transaction stops cron, the wait, Supervisor and nginx, as a shutdown does (a test target
#   that conflicts with each, as shutdown.target does with every unit), with Supervisor's limit cut
#   to 5 s for the test: a task cron started, 15 s long, holds the stop until it ends, while
#   Supervisor runs and nginx answers; then Supervisor stops, and a program that ignores SIGTERM is
#   killed at the limit, while nginx still answers; nginx stops after it. With the wait's limit cut to
#   5 s too, a task that runs on holds the stop for 5 s only, and is still in cron's control group.
#   Without Supervisor's drop-in, that program outlives Ubuntu's own unit.
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=bin/helper-env.sh
. bin/helper-env.sh

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
bin/render.sh --step stack/10-stop-order.sh > "$tmp/step"
bin/render.sh --check stack/10-stop-order.sh > "$tmp/check"
step() { as_helper "$tmp/step"; }
check() { as_helper "$tmp/check"; }
# fails WHAT MESSAGE: the check fails, with MESSAGE as a line of its own; then the step puts it right.
fails() {
  if check 2> "$tmp/out"; then echo "check passed with $1"; exit 1; fi
  grep -qxF "$2" "$tmp/out" || { echo "check with $1, not: $2"; cat "$tmp/out"; exit 1; }
  step
  check
}
# loads FILE SED: systemd loads FILE as SED changes it, then FILE has step 10's lines again, not loaded.
loads() {
  cp -p "$1" "$tmp/keep"
  sed "$2" "$tmp/keep" > "$1"
  systemctl daemon-reload
  cp -p "$tmp/keep" "$1"
}

sup=/etc/systemd/system/supervisor.service.d/eeploi.conf
web=/etc/systemd/system/nginx.service.d/eeploi.conf
cw=/etc/systemd/system/eeploi-cron-wait.service
fpm_unit=/etc/systemd/system/php8.4-fpm.service
check
for file in "$sup" "$web" "$cw"; do
  echo '# more' >> "$file"; fails "a line more in $file" "$file: not the file step 10 writes"
  chown nobody "$file"; fails "another owner of $file" "$file: not a file, root's, 0644"
  chmod 664 "$file"; fails "$file at 664" "$file: not a file, root's, 0644"
  mv "$file" "$tmp/file"; ln -s "$tmp/file" "$file"; fails "$file a link" "$file: not a file, root's, 0644"
done
mv "$sup" "$tmp/file"
systemctl daemon-reload
cp -p "$tmp/file" "$sup"
fails "Supervisor's drop-in not loaded" "supervisor.service: KillMode process, not mixed"
loads "$sup" '/^TimeoutStopSec=/d'
fails "Supervisor's drop-in loaded without its stop timeout" "supervisor.service: TimeoutStopUSec 1min 30s, not 5min"
loads "$web" '/^Before=/d'
fails "nginx's drop-in loaded without Before=" "nginx.service: not before supervisor.service"
loads "$web" 's/ eeploi-cron-wait.service$//'
fails "nginx's drop-in loaded without the wait" "nginx.service: not before eeploi-cron-wait.service"
loads "$cw" '/^After=/d'
fails "the wait loaded without After=" "eeploi-cron-wait.service: not after supervisor.service"
loads "$cw" '/^Before=/d'
fails "the wait loaded without Before=" "eeploi-cron-wait.service: not before cron.service"
loads "$cw" '/^TimeoutStopSec=/d'
fails "the wait loaded without its stop timeout" "eeploi-cron-wait.service: TimeoutStopUSec 1min 30s, not 5min"
systemctl disable -q eeploi-cron-wait.service
fails "the wait disabled" "eeploi-cron-wait.service: UnitFileState disabled, not enabled"
start=$SECONDS
systemctl stop eeploi-cron-wait.service
[ $((SECONDS - start)) -lt 5 ] || { echo "a stop of the wait while cron runs took $((SECONDS - start)) s"; exit 1; }
fails "the wait stopped" "eeploi-cron-wait.service: ActiveState inactive, not active"

# The stand-in runs, so systemd keeps it loaded as loads leaves it: a unit not loaded is read anew
# from disk.
printf '%s\n' '[Service]' 'ExecStart=/bin/sleep infinity' > "$fpm_unit"
systemctl daemon-reload
systemctl start php8.4-fpm.service
fails "a PHP-FPM without its drop-in" "$fpm_unit.d/eeploi.conf: not the file step 10 writes"
loads "$fpm_unit.d/eeploi.conf" '/^Before=/d'
fails "PHP-FPM's drop-in loaded without Before=" "php8.4-fpm.service: not before supervisor.service"
printf '%s\n' '[Service]' 'ExecStart=/bin/sleep infinity' > /etc/systemd/system/mariadb.service
loads "$sup" '/^After=/d'
fails "Supervisor's drop-in loaded without After=" "supervisor.service: not after mariadb.service"
loads "$cw" 's/^After=.*/After=supervisor.service/'
fails "the wait loaded without the database's units" "eeploi-cron-wait.service: not after mariadb.service"
loads "$web" '/^After=/d'
fails "nginx's drop-in loaded without After=" "nginx.service: not after mariadb.service"
loads "$fpm_unit.d/eeploi.conf" '/^After=/d'
fails "PHP-FPM's drop-in loaded without After=" "php8.4-fpm.service: not after mariadb.service"
systemctl stop php8.4-fpm.service
rm -r /etc/systemd/system/mariadb.service "$fpm_unit" "$fpm_unit.d"
systemctl daemon-reload
for unit in postgresql.service mysql.service mariadb.service; do
  [ "$(systemctl show -p LoadState --value "$unit")" = not-found ] || { echo "$unit is there"; exit 1; }
done
check

# The stop. A program that ignores SIGTERM under Supervisor; a site on 127.0.0.1:8080; a task, which
# runs as many seconds as its argument says; the test target.
printf '%s\n' '#!/bin/sh' 'trap "" TERM' 'exec sleep 86400' > /usr/local/bin/stubborn
# shellcheck disable=SC2016 # the task's own expansion
printf '%s\n' '#!/bin/sh' 'touch /run/task-started' 'sleep "$1"' 'touch /run/task-done' > /usr/local/bin/task
chmod 755 /usr/local/bin/stubborn /usr/local/bin/task
printf '%s\n' '[program:stubborn]' 'command=/usr/local/bin/stubborn' 'stopwaitsecs=600' > /etc/supervisor/conf.d/stubborn.conf
printf '%s\n' 'server { listen 127.0.0.1:8080; return 204; }' > /etc/nginx/conf.d/zz-test.conf
printf '%s\n' '[Service]' 'TimeoutStopSec=5' > /etc/systemd/system/supervisor.service.d/zz-test.conf
units=(cron.service eeploi-cron-wait.service supervisor.service nginx.service)
printf '%s\n' '[Unit]' "Conflicts=${units[*]}" "After=${units[*]}" > /etc/systemd/system/eeploi-test-stop.target
systemctl daemon-reload
systemctl reload nginx
systemctl restart supervisor

answers() { [[ $(timeout 2 bash -c 'exec 3<>/dev/tcp/127.0.0.1/8080 && printf "GET / HTTP/1.0\r\n\r\n" >&3 && head -n 1 <&3' 2> /dev/null) == *' 204 '* ]]; }
running() { [[ $(supervisorctl status stubborn) == *RUNNING* ]]; }
# up: the four run, the program too, and nginx answers.
up() {
  systemctl start "${units[@]}"
  for _ in $(seq 30); do running && break; sleep 1; done
  running || { supervisorctl status; exit 1; }
  answers || { echo "nginx doesn't answer on 127.0.0.1:8080"; exit 1; }
}
# task SECS: cron starts a task that runs SECS seconds; back once it has started.
task() {
  rm -f /run/task-started /run/task-done
  echo "* * * * * root /usr/local/bin/task $1" > /etc/cron.d/eeploi-test
  for _ in $(seq 75); do [ ! -e /run/task-started ] || break; sleep 1; done
  rm /etc/cron.d/eeploi-test
  [ -e /run/task-started ] || { echo "cron didn't start the task"; journalctl -u cron.service -n 20 --no-pager; exit 1; }
}
# stop: one transaction stops the four. Each half second until it ends, a line: Supervisor's state,
# whether the task has ended, whether nginx answers.
stop() {
  local pid state ended site
  : > "$tmp/samples"
  systemctl start eeploi-test-stop.target &
  pid=$!
  while kill -0 "$pid" 2> /dev/null; do
    state=$(systemctl is-active supervisor.service || true)
    ended=runs site=down
    [ ! -e /run/task-done ] || ended=ended
    ! answers || site=answers
    echo "$state $ended $site" >> "$tmp/samples"
    sleep 0.5
  done
  wait "$pid"
}
# at UNIT PROPERTY: when UNIT entered or left a state, in µs (CLOCK_MONOTONIC).
at() { systemctl show -p "$2TimestampMonotonic" --value "$1"; }
# took UNIT: how long UNIT took to stop, in whole seconds.
took() { echo $((($(at "$1" InactiveEnter) - $(at "$1" ActiveExit)) / 1000000)); }
# limit UNIT: UNIT took its limit of 5 s to stop.
limit() { local t; t=$(took "$1"); [ "$t" -ge 4 ] && [ "$t" -lt 15 ]; }
# order: cron stopped before the wait began, the wait ended before Supervisor began to stop, and
# Supervisor had stopped before nginx began to.
order() {
  [ "$(at cron.service InactiveEnter)" -le "$(at eeploi-cron-wait.service ActiveExit)" ] || { echo "the wait began before cron had stopped"; exit 1; }
  [ "$(at eeploi-cron-wait.service InactiveEnter)" -le "$(at supervisor.service ActiveExit)" ] || { echo "Supervisor began to stop before the wait ended"; exit 1; }
  [ "$(at supervisor.service InactiveEnter)" -le "$(at nginx.service ActiveExit)" ] || { echo "nginx began to stop before Supervisor had stopped"; exit 1; }
  echo "the wait took $(took eeploi-cron-wait.service) s, Supervisor $(took supervisor.service) s"
  limit supervisor.service || { echo "Supervisor didn't stop at its limit of 5 s"; exit 1; }
  if pgrep -fx 'sleep 86400'; then echo "the program outlived the unit"; exit 1; fi
}

up
task 15
stop
order
cat "$tmp/samples"
[ -e /run/task-done ] || { echo "the task didn't end by itself"; exit 1; }
[ "$(took eeploi-cron-wait.service)" -ge 8 ] || { echo "the stop didn't wait for the task"; exit 1; }
awk '($2 == "runs" && $1 != "active") || ($1 == "active" || $1 == "deactivating") && $3 != "answers" { bad = 1 } END { exit bad }' "$tmp/samples" \
  || { echo "while the task ran, Supervisor didn't run; or while Supervisor ran, nginx didn't answer"; exit 1; }
grep -q '^active runs answers$' "$tmp/samples" || { echo "no sample while the task ran"; exit 1; }
grep -q '^deactivating ended answers$' "$tmp/samples" || { echo "no sample while Supervisor stopped"; exit 1; }

mkdir -p /etc/systemd/system/eeploi-cron-wait.service.d
printf '%s\n' '[Service]' 'TimeoutStopSec=5' > /etc/systemd/system/eeploi-cron-wait.service.d/zz-test.conf
systemctl daemon-reload
up
task 600
stop
order
limit eeploi-cron-wait.service || { echo "the wait didn't end at its limit of 5 s"; exit 1; }
grep -qx 'populated 1' /sys/fs/cgroup/system.slice/cron.service/cgroup.events || { echo "the task is not in cron's control group"; exit 1; }
echo 1 > /sys/fs/cgroup/system.slice/cron.service/cgroup.kill
systemctl reset-failed eeploi-cron-wait.service
rm -r /etc/systemd/system/eeploi-cron-wait.service.d
systemctl daemon-reload

up
mv "$sup" "$tmp/file"
systemctl daemon-reload
systemctl stop supervisor.service
pgrep -fx 'sleep 86400' || { echo "the program stopped with Ubuntu's own unit: the test proves nothing"; exit 1; }
pkill -KILL -fx 'sleep 86400'
cp -p "$tmp/file" "$sup"
rm /usr/local/bin/stubborn /usr/local/bin/task /run/task-* /etc/supervisor/conf.d/stubborn.conf /etc/nginx/conf.d/zz-test.conf \
  /etc/systemd/system/supervisor.service.d/zz-test.conf /etc/systemd/system/eeploi-test-stop.target
step
systemctl start supervisor.service
systemctl reload nginx
check
