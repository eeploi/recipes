# The stop order (D-36: Supervisor's drop-in; D-37: the rest). Each file is step 10's, byte for
# byte, root's and 0644: Supervisor's drop-in, one for nginx and for each PHP-FPM installed, and
# eeploi-cron-wait, enabled and active. systemd has loaded them: Supervisor with KillMode=mixed and 5
# minutes to stop; the wait after Supervisor and before cron, with 5 minutes; nginx and each PHP-FPM
# before Supervisor and the wait; and Supervisor, the wait, nginx and each PHP-FPM after each
# database unit the server has.
after='After=postgresql.service mysql.service mariadb.service'
# same FILE: FILE is a file, root's and 0644, with the lines on stdin.
same() {
  cmp -s "$1" - || { echo "$1: not the file step 10 writes" >&2; exit 1; }
  [ "$(stat -c '%F %U:%G %a' "$1")" = 'regular file root:root 644' ] || { echo "$1: not a file, root's, 0644" >&2; exit 1; }
}
# value UNIT PROPERTY VALUE: systemd has VALUE for UNIT's PROPERTY.
value() {
  local is
  is=$(systemctl show -p "$2" --value "$1")
  [ "$is" = "$3" ] || { echo "$1: $2 $is, not $3" >&2; exit 1; }
}
# ordered UNIT after|before OTHER: systemd has OTHER in UNIT's After or Before.
ordered() {
  local property=After
  [ "$2" = after ] || property=Before
  case " $(systemctl show -p "$property" --value "$1") " in *" $3 "*) ;; *) echo "$1: not $2 $3" >&2; exit 1 ;; esac
}
same /etc/systemd/system/supervisor.service.d/eeploi.conf < <(printf '%s\n' '[Unit]' "$after" '' '[Service]' 'KillMode=mixed' 'TimeoutStopSec=300')
fpm=$(systemctl list-unit-files --no-legend --type=service | awk '$1 ~ /^php[0-9]+\.[0-9]+-fpm\.service$/ { print $1 }')
for unit in nginx.service $fpm; do
  same "/etc/systemd/system/$unit.d/eeploi.conf" < <(printf '%s\n' '[Unit]' 'Before=supervisor.service eeploi-cron-wait.service' "$after")
done
same /etc/systemd/system/eeploi-cron-wait.service <<'UNIT'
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
value eeploi-cron-wait.service UnitFileState enabled
value eeploi-cron-wait.service ActiveState active
value supervisor.service KillMode mixed
value supervisor.service TimeoutStopUSec 5min
value eeploi-cron-wait.service TimeoutStopUSec 5min
ordered eeploi-cron-wait.service after supervisor.service
ordered eeploi-cron-wait.service before cron.service
for unit in nginx.service $fpm; do
  ordered "$unit" before supervisor.service
  ordered "$unit" before eeploi-cron-wait.service
done
# A database unit by its own name: MariaDB's mysql.service, where it is there, is mariadb.service.
for db in ${after#After=}; do
  [ "$(systemctl show -p LoadState --value "$db")" = loaded ] || continue
  id=$(systemctl show -p Id --value "$db")
  for unit in supervisor.service eeploi-cron-wait.service nginx.service $fpm; do ordered "$unit" after "$id"; done
done
