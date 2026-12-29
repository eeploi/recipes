# An older release's rotation is gone, a link too.
[ ! -e /etc/logrotate.d/eeploi ] && [ ! -L /etc/logrotate.d/eeploi ] \
  || { echo "/etc/logrotate.d/eeploi: an older release's, which step 9 removes" >&2; exit 1; }
# D-38: journald keeps at most 500 MB. The drop-in is step 9's, byte for byte, root's and 0644, and
# no config file read after it sets another SystemMaxUse.
journal=/etc/systemd/journald.conf.d/60-eeploi.conf
cmp -s "$journal" <(printf '%s\n' '[Journal]' 'SystemMaxUse=500M') || { echo "$journal: not the drop-in step 9 writes" >&2; exit 1; }
[ "$(stat -c '%F %U:%G %a' "$journal")" = 'regular file root:root 644' ] || { echo "$journal: not a file, root's, 0644" >&2; exit 1; }
max=$(systemd-analyze --no-pager cat-config systemd/journald.conf | sed -n -E 's/^[[:space:]]*SystemMaxUse[[:space:]]*=[[:space:]]*//p' | tail -n 1)
[ "$max" = 500M ] || { echo "journald: SystemMaxUse $max, not 500M" >&2; exit 1; }
