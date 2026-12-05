# 11. Tell eeploi the host keys, so it pins them before its first login. eeploi closes port 22
#     itself, once it logs in on the new port (ConnectNewServer).
#     The report goes over IPv4: eeploi takes the server's IPv4 from where it comes from. It also
#     names the server's public IPv6, if it has one: the first global address that is not
#     temporary, deprecated, tentative or failed, nor a private one (fc00::/7). None sends no field.
STEP='11. Report'
ipv6=$(ip -6 -o addr show scope global 2> /dev/null | awk '!a && !/ (temporary|deprecated|tentative|dadfailed) / && $4 !~ /^f[cd]/ { sub("/.*", "", $4); a = $4 } END { print a }' || true)
report -4 --data-urlencode "host_keys=$(cat /etc/ssh/ssh_host_*_key.pub)" ${ipv6:+--data-urlencode "ipv6=$ipv6"}
