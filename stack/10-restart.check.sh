# D-38: nginx and the database start again 5 s after their main process dies. For each unit installed
# under its own name, the drop-in is step 10's, byte for byte, root's and 0644, and systemd has
# loaded it: Restart=on-failure, 5 s apart; for PostgreSQL's cluster template, in each cluster's unit
# systemd has loaded.
for unit in nginx.service postgresql@.service mysql.service mariadb.service; do
  case "$(systemctl list-unit-files --no-legend "$unit" | awk -v u="$unit" '$1 == u { print $2 }')" in
    '' | alias) continue ;;
  esac
  dropin=/etc/systemd/system/$unit.d/eeploi-restart.conf
  cmp -s "$dropin" <(printf '%s\n' '[Service]' 'Restart=on-failure' 'RestartSec=5s') \
    || { echo "$dropin: not the drop-in step 10 writes" >&2; exit 1; }
  [ "$(stat -c '%F %U:%G %a' "$dropin")" = 'regular file root:root 644' ] || { echo "$dropin: not a file, root's, 0644" >&2; exit 1; }
  loaded=$unit
  if [ "$unit" = postgresql@.service ]; then
    loaded=$(systemctl list-units --all --plain --no-legend 'postgresql@*.service' | awk '{ print $1 }') || true
  fi
  for id in $loaded; do
    is=$(systemctl show -p Restart --value "$id")
    [ "$is" = on-failure ] || { echo "$id: Restart $is, not on-failure" >&2; exit 1; }
    is=$(systemctl show -p RestartUSec --value "$id")
    [ "$is" = 5s ] || { echo "$id: RestartSec $is, not 5s" >&2; exit 1; }
  done
done
