# 9. Logs: rotate eeploi's worker and scheduler logs, as the deploy user, whose folder they're in;
#    journald keeps at most 500 MB
STEP='9. Logs'
cat > /etc/logrotate.d/eeploi <<ROTATE
/home/$DEPLOY_USER/.eeploi/*/*.log {
    su $DEPLOY_USER $DEPLOY_USER
    daily
    rotate 7
    compress
    missingok
    notifempty
    copytruncate
}
ROTATE
# D-38: journald's own cap is a tenth of the file system, up to 4 GB. It reads its config when it
# starts, so it starts again when the file changed.
journal=/etc/systemd/journald.conf.d/60-eeploi.conf
journal_conf=$'[Journal]\nSystemMaxUse=500M'
journal_changed=0
cmp -s "$journal" <(printf '%s\n' "$journal_conf") || journal_changed=1
printf '%s\n' "$journal_conf" | install -D -m 644 /dev/stdin "$journal"
[ "$journal_changed" = 0 ] || systemctl restart systemd-journald
