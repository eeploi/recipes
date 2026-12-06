# 0. Values: the deploy user, the SSH port, the PHP version and the provider in
#    /etc/eeploi/recipes.conf, so a later run of the steps on this server reads them from there, and
#    the helper takes only its own provider's release. KEY=value, read, never sourced.
STEP='0. Values'
# The provider, from the first boot's values, by the helper's rule (recipe-run): a-z, 0-9 and
# inner -, at most 32.
LC_ALL=C grep -qxE '[a-z0-9]([a-z0-9-]{0,30}[a-z0-9])?' <<< "$PROVIDER" || { echo 'the provider is no name the helper takes, nothing changed' >&2; exit 1; }
[ ! -L /etc/eeploi ] || { echo '/etc/eeploi is a link, nothing changed' >&2; exit 1; }
mkdir -p /etc/eeploi
chown root:root /etc/eeploi
chmod 755 /etc/eeploi
RECIPES_CONF_TMP=$(mktemp /etc/eeploi/.recipes.conf.XXXXXX)
printf '# Written by step 0 of the eeploi recipes. KEY=value, each key once.\nDEPLOY_USER=%s\nSSH_PORT=%s\nPHP=%s\nPROVIDER=%s\n' "$DEPLOY_USER" "$SSH_PORT" "$PHP" "$PROVIDER" > "$RECIPES_CONF_TMP"
chown root:root "$RECIPES_CONF_TMP"
chmod 644 "$RECIPES_CONF_TMP"
mv -f "$RECIPES_CONF_TMP" /etc/eeploi/recipes.conf
