# 10. Restart after a crash
#     D-38: when nginx or the database fails, systemd starts it again 5 s later: its main process
#     died, or the OOM killer killed one of its processes and systemd stopped the unit (its default
#     OOMPolicy=stop). The units leave nginx and PostgreSQL's cluster down (Restart=no), and MySQL
#     and MariaDB down after an exit with an error (on-abort). A drop-in for each unit installed
#     under its own name: nginx, PostgreSQL's cluster template, MySQL, MariaDB (where MariaDB is
#     there, mysql.service is its alias). PHP-FPM's own unit has Restart=on-failure already.
STEP='10. Restart after a crash'
for restart_unit in nginx.service postgresql@.service mysql.service mariadb.service; do
  case "$(systemctl list-unit-files --no-legend "$restart_unit" | awk -v u="$restart_unit" '$1 == u { print $2 }')" in
    '' | alias) continue ;;
  esac
  printf '%s\n' '[Service]' 'Restart=on-failure' 'RestartSec=5s' \
    | install -D -m 644 /dev/stdin "/etc/systemd/system/$restart_unit.d/eeploi-restart.conf"
done
systemctl daemon-reload
