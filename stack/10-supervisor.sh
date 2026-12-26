# 10. Supervisor: its programs stop with it, and before the database. Ubuntu's unit stops supervisord
#     alone (KillMode=process): when systemd's stop timeout kills supervisord, a program still running
#     outlives the unit, and a reboot waits another 90 s for it. And it is ordered after the network
#     only, as the database is, so a shutdown stops both at once, while a job may still need the
#     database.
#     D-36: KillMode=mixed sends SIGKILL to every process left in the unit at that timeout, or as
#     soon as supervisord has exited. After= each database's unit (one not installed is ignored)
#     stops Supervisor first, and at boot starts it after the database.
STEP='10. Supervisor'
printf '%s\n' '[Unit]' 'After=postgresql.service mysql.service mariadb.service' '' '[Service]' 'KillMode=mixed' \
  | install -D -m 644 /dev/stdin /etc/systemd/system/supervisor.service.d/eeploi.conf
systemctl daemon-reload
