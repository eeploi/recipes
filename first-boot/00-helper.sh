# 0. eeploi-helper: downloaded from its signed release and checked (eeploi renders that part), then
#    installed, root's, with helper.conf naming the deploy user and the new-server marker that allows
#    firewall-close-22. The helper runs the release; step 3 gives the deploy user its sudo rule.
# D-33: the helper must be there before the call.
STEP='0. Helper'
{helper_download}
[ ! -L /usr/local/sbin/eeploi-helper ] || { echo '/usr/local/sbin/eeploi-helper is a link, nothing changed' >&2; exit 1; }
install -m 755 -o root -g root /root/eeploi-helper-download/eeploi-helper /usr/local/sbin/eeploi-helper
rm -rf /root/eeploi-helper-download
HELPER_CONF_TMP=$(mktemp /etc/eeploi/.helper.conf.XXXXXX)
echo "DEPLOY_USER=$DEPLOY_USER" > "$HELPER_CONF_TMP"
chmod 644 "$HELPER_CONF_TMP"
mv -f "$HELPER_CONF_TMP" /etc/eeploi/helper.conf
NEW_SERVER_TMP=$(mktemp /etc/eeploi/.new-server.XXXXXX)
echo '# Created by eeploi: eeploi-helper may run firewall-close-22 here' > "$NEW_SERVER_TMP"
chmod 644 "$NEW_SERVER_TMP"
mv -f "$NEW_SERVER_TMP" /etc/eeploi/new-server
