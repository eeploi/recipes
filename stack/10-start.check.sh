# The services run, the shared Redis doesn't, and SSH listens on IPv4; ssh.socket, where sshd
# starts from it, is active.
systemctl is-active --quiet nginx "php$PHP-fpm" supervisor fail2ban ssh
! systemctl is-enabled --quiet ssh.socket || systemctl is-active --quiet ssh.socket || { echo 'ssh.socket is enabled but not active' >&2; exit 1; }
if systemctl is-active --quiet redis-server; then echo 'The shared redis-server runs' >&2; exit 1; fi
ss -Hltn "sport = :$SSH_PORT" | grep -q '0\.0\.0\.0:'
