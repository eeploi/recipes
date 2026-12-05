# 11. Tell eeploi the host keys, so it pins them before its first login. eeploi closes port 22
#     itself, once it logs in on the new port (ConnectNewServer). Over IPv4, as eeploi takes the
#     IPv4 from where the report comes from; with the first stable public IPv6, if there is one.
STEP='11. Report'
ipv6=$(ip -6 -o addr show scope global 2> /dev/null | awk '!/ (temporary|deprecated|tentative|dadfailed) / && $4 !~ /^f[cd]/ { sub("/.*", "", $4); print $4; exit }' || true)
report -4 --data-urlencode "host_keys=$(cat /etc/ssh/ssh_host_*_key.pub)" ${ipv6:+--data-urlencode "ipv6=$ipv6"}
