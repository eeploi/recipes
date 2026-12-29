# 9. Logs: journald keeps at most 500 MB
STEP='9. Logs'
# D-38: journald's own cap is a tenth of the file system, up to 4 GB. It reads its config when it
# starts, so it starts again when the file changed.
journal=/etc/systemd/journald.conf.d/60-eeploi.conf
journal_conf=$'[Journal]\nSystemMaxUse=500M'
journal_changed=0
cmp -s "$journal" <(printf '%s\n' "$journal_conf") || journal_changed=1
printf '%s\n' "$journal_conf" | install -D -m 644 /dev/stdin "$journal"
[ "$journal_changed" = 0 ] || systemctl restart systemd-journald
