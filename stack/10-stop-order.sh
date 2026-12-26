# 10. Stop order: at a shutdown, running work finishes first and the site stops last, the reverse of
#     the boot order. Ubuntu's units stop side by side: cron stops alone, and a task it started runs
#     on until the last shutdown step kills it, after the database has gone; Supervisor gets systemd's
#     90 s; nginx and PHP-FPM are ordered after the network only, so the site goes down at once.
#     D-36: KillMode=mixed sends SIGKILL to every process left in Supervisor's unit at its stop
#     timeout, or as soon as supervisord has exited. After= each database's unit (one not installed
#     is ignored) stops Supervisor first, and at boot starts it after the database.
#     D-37: cron stops first, so no new task starts; eeploi-cron-wait then waits up to 5 minutes for
#     the tasks cron left running, while the workers and the site still run; then Supervisor, its
#     programs up to 5 minutes; then nginx and every PHP-FPM; then each site's Redis and the
#     database. At boot the other way round, cron last. The wait, nginx and PHP-FPM name the
#     database's units and the wait themselves too: a unit that isn't running at a shutdown, such as
#     Supervisor stopped by hand, has no stop of its own to order the others by.
STEP='10. Stop order'
after='After=postgresql.service mysql.service mariadb.service'
printf '%s\n' '[Unit]' "$after" '' '[Service]' 'KillMode=mixed' 'TimeoutStopSec=300' \
  | install -D -m 644 /dev/stdin /etc/systemd/system/supervisor.service.d/eeploi.conf
fpm=$(systemctl list-unit-files --no-legend --type=service | awk '$1 ~ /^php[0-9]+\.[0-9]+-fpm\.service$/ { print $1 }')
for unit in nginx.service $fpm; do
  printf '%s\n' '[Unit]' 'Before=supervisor.service eeploi-cron-wait.service' "$after" \
    | install -D -m 644 /dev/stdin "/etc/systemd/system/$unit.d/eeploi.conf"
done
# cron's tasks are what is left in its control group once cron has stopped. Stopped while cron runs,
# the wait ends at once. Through a pipe, as the drop-ins: Ubuntu's install (uutils) refused a
# here-document on stdin where the file was already there.
cat <<'UNIT' | install -D -m 644 /dev/stdin /etc/systemd/system/eeploi-cron-wait.service
[Unit]
Description=Wait at shutdown for the tasks cron started
After=supervisor.service postgresql.service mysql.service mariadb.service
Before=cron.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStop=/bin/sh -c 'systemctl -q is-active cron.service || while grep -qx "populated 1" /sys/fs/cgroup/system.slice/cron.service/cgroup.events 2>/dev/null; do sleep 1; done'
TimeoutStopSec=300

[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable --now --no-reload eeploi-cron-wait.service
