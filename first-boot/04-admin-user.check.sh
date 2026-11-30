# The admin user step 4 made, if any (/etc/eeploi/admin-user, root's, names it): it is there and in
# sudo. No record: the server has no admin user from eeploi, nothing to check.
record=/etc/eeploi/admin-user
if [ -e "$record" ] || [ -L "$record" ]; then
  [ "$(stat -c '%F %U:%G' "$record")" = 'regular file root:root' ]
  admin=$(cat "$record")
  [[ " $(id -nG "$admin") " == *' sudo '* ]] || { echo "the admin user is not in sudo" >&2; exit 1; }
fi
