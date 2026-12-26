# D-36: Supervisor's programs stop with it, and it stops before the database. The drop-in is step
# 10's, a file, byte for byte, root's and 0644, and systemd has loaded it: KillMode=mixed, and
# Supervisor after each database unit the server has.
dropin=/etc/systemd/system/supervisor.service.d/eeploi.conf
cmp -s "$dropin" <(printf '%s\n' '[Unit]' 'After=postgresql.service mysql.service mariadb.service' '' '[Service]' 'KillMode=mixed') \
  || { echo "$dropin: not the drop-in step 10 writes" >&2; exit 1; }
[ "$(stat -c '%F %U:%G %a' "$dropin")" = 'regular file root:root 644' ] || { echo "$dropin: not a file, root's, 0644" >&2; exit 1; }
mode=$(systemctl show -p KillMode --value supervisor.service)
[ "$mode" = mixed ] || { echo "supervisor.service: KillMode $mode, not mixed" >&2; exit 1; }
# A database unit by its own name: MariaDB's mysql.service, where it is there, is mariadb.service.
after=" $(systemctl show -p After --value supervisor.service) "
for unit in postgresql.service mysql.service mariadb.service; do
  [ "$(systemctl show -p LoadState --value "$unit")" = loaded ] || continue
  id=$(systemctl show -p Id --value "$unit")
  case "$after" in *" $id "*) ;; *) echo "supervisor.service: not after $id" >&2; exit 1 ;; esac
done
