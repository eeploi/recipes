# 8. nginx: real visitor IPs from Cloudflare. D-15: eeploi gives Cloudflare's ranges (RANGES), so this
#    step stays apart from step 8's nginx config, which runs on a live server too.
STEP='8. nginx: real visitor IPs'
# shellcheck disable=SC2153 # set by first-boot/start.sh
read -ra ranges <<< "$RANGES"
{ printf 'set_real_ip_from %s;\n' "${ranges[@]}"; echo 'real_ip_header CF-Connecting-IP;'; } > /etc/nginx/conf.d/cloudflare.conf
# A range nginx can't read fails here, not in step 8, whose rollback doesn't hold this file.
nginx -t
