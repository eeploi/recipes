# The helper is in place, owned by root, and the sudo rule passes visudo.
[ "$(stat -c '%U %a' /usr/local/sbin/eeploi-helper)" = 'root 755' ]
[ -f /etc/eeploi/helper.conf ]
visudo -cqf /etc/sudoers.d/eeploi
# The one rule, for the deploy user, and nothing else in the file; root's, 0440.
[ "$(stat -c '%U %a' /etc/sudoers.d/eeploi)" = 'root 440' ]
[ "$(cat /etc/sudoers.d/eeploi)" = "$DEPLOY_USER ALL=(root) NOPASSWD: /usr/local/sbin/eeploi-helper" ]
