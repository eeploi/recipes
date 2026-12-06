# 3. Sudo for the deploy user: only eeploi-helper, which checks every argument. The rule is checked
#    with visudo before it goes live.
STEP='3. Sudo for the deploy user'
[ -x /usr/local/sbin/eeploi-helper ] || { echo 'eeploi-helper is not installed, no sudo rule' >&2; exit 1; }
SUDOERS_TMP=$(mktemp /etc/sudoers.d/.eeploi.XXXXXX)
echo "$DEPLOY_USER ALL=(root) NOPASSWD: /usr/local/sbin/eeploi-helper" > "$SUDOERS_TMP"
chmod 440 "$SUDOERS_TMP"
visudo -cqf "$SUDOERS_TMP" || { rm -f "$SUDOERS_TMP"; echo 'The sudo rule did not pass visudo, nothing changed' >&2; exit 1; }
mv -f "$SUDOERS_TMP" /etc/sudoers.d/eeploi
