# The start of the first boot: in the user data, and again in front of every step of the release,
# which the helper runs each as a script of its own.
# D-33: one report a server, whichever process fails first.
# cloud-init runs this without HOME, and Composer's installer refuses to run without it.
export HOME=/root COMPOSER_HOME=/root/.config/composer

# The first boot's values (first-boot/values.sh), read, never sourced: all eight, each once, in
# their order, no other line.
# REPORT_URL first, so a value that fails its check below is reported.
FIRST_BOOT_CONF=/etc/eeploi/first-boot.conf
# Until the report is there, a failure only takes the values file: without the URL nothing reports.
trap '[ $? -eq 0 ] || rm -f "$FIRST_BOOT_CONF"' EXIT
if [ ! -f "$FIRST_BOOT_CONF" ] || [ -L "$FIRST_BOOT_CONF" ] || [ "$(stat -c %U:%a "$FIRST_BOOT_CONF")" != root:600 ]; then
  echo "$FIRST_BOOT_CONF is no file of root's alone: no first boot here" >&2
  exit 1
fi
# shellcheck disable=SC2034 # the steps of the release read them
REPORT_URL='' DEPLOY_KEY='' TRUSTED_IPS='' RANGES='' DATABASE='' ADMIN_USER='' ADMIN_KEY='' ADMIN_HASH='' FIRST_BOOT_SEEN=' '
while IFS= read -r FIRST_BOOT_LINE || [ -n "$FIRST_BOOT_LINE" ]; do
  [[ $FIRST_BOOT_LINE =~ ^(REPORT_URL|DEPLOY_KEY|TRUSTED_IPS|RANGES|DATABASE|ADMIN_USER|ADMIN_KEY|ADMIN_HASH)= ]] \
    || { echo "a line in $FIRST_BOOT_CONF that is no value" >&2; exit 1; }
  FIRST_BOOT_KEY=${FIRST_BOOT_LINE%%=*}
  case "$FIRST_BOOT_SEEN" in *" $FIRST_BOOT_KEY "*) echo "$FIRST_BOOT_KEY is twice in $FIRST_BOOT_CONF" >&2; exit 1 ;; esac
  FIRST_BOOT_SEEN+="$FIRST_BOOT_KEY "
  printf -v "$FIRST_BOOT_KEY" '%s' "${FIRST_BOOT_LINE#*=}"
done < "$FIRST_BOOT_CONF"
[ "$FIRST_BOOT_SEEN" = ' REPORT_URL DEPLOY_KEY TRUSTED_IPS RANGES DATABASE ADMIN_USER ADMIN_KEY ADMIN_HASH ' ] \
  || { echo "$FIRST_BOOT_CONF does not hold the eight values, in order" >&2; exit 1; }
[[ $REPORT_URL =~ ^https?://[^[:space:]]+$ ]] || { echo "REPORT_URL in $FIRST_BOOT_CONF is no URL" >&2; exit 1; }

# A step that fails tells eeploi which one, once, so eeploi doesn't wait for a report that never
# comes. Only the step name and the last line the failing step printed go out (what failed, such
# as a host or a package), never the rest of the output, and never a known harmless notice. All
# output still reaches cloud-init's log as well.
# A report to eeploi tries every 30 seconds until eeploi takes it (2xx) or refuses it (a 3xx, or
# any other 4xx than 408 and 429: the link has expired or was used), and stops 30 minutes after
# the user data wrote the values, about when eeploi's own window ends. Each try prints its number
# and HTTP code, never the URL.
REPORT_EVERY=30
REPORT_FOR=1800
REPORT_FROM=$(stat -c %Y "$FIRST_BOOT_CONF")
REPORTED=/run/eeploi-first-boot-reported
report() {
  local try=0 code rc
  while :; do
    try=$((try + 1))
    # The code is that of the last status line in the headers, none without an answer. Its first
    # three characters only, as a status line without a reason phrase ends in a CR.
    code=$(curl -s -o /dev/null -D - --max-time 20 "$@" "$REPORT_URL" | awk '/^HTTP\//{ c = substr($2, 1, 3) } END { print c }') && rc=0 || rc=$?
    echo "Report: try $try, HTTP ${code:-none}, curl $rc"
    case "$code" in
      2??) return 0 ;;
      408 | 429) ;;
      3?? | 4??) return 1 ;;
    esac
    [ $(($(date +%s) + REPORT_EVERY)) -lt $((REPORT_FROM + REPORT_FOR)) ] || return 1
    sleep "$REPORT_EVERY"
  done
}
STEP='Start'
SEEN=''
OUTPUT=$(mktemp)
exec > >(tee -a "$OUTPUT") 2> >(tee -a "$OUTPUT" >&2)
# Each step starts with an empty output file, so the line reported is the failing step's own.
trap '[ "$STEP" = "$SEEN" ] || { SEEN=$STEP; : > "$OUTPUT"; }' DEBUG
# Once a server: a failure a step of the release reported, the user data doesn't report again.
report_failure() {
  local line
  [ ! -e "$REPORTED" ] || return 0
  : > "$REPORTED"
  sleep 1
  line=$(grep -v -E '^[[:space:]]*$|needrestart|outdated (hypervisor|binaries)|^Scanning (processes|candidates|linux images)|^Running kernel seems to be up-to-date|^No (services|containers) need to be restarted' "$OUTPUT" | tail -n 1 | tr -d '\000-\010\013-\037\177') || true
  if [ "${#line}" -gt 300 ]; then
    line="${line:0:300}"
    line="${line% *} ..."
  fi
  report --data-urlencode "failed=$STEP" --data-urlencode "error=$line" || true
}
# A failure also takes the values file: it holds the admin user's hash, and nothing runs after it.
trap '[ $? -eq 0 ] || { report_failure; rm -f "$FIRST_BOOT_CONF"; }; rm -f "$OUTPUT"' EXIT

# The other values, checked once the report is there. The admin user's three, its step checks.
[[ $DEPLOY_KEY =~ ^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp256)\ [A-Za-z0-9+/=]+(\ [^\'\"\\]*)?$ ]] || { echo "DEPLOY_KEY in $FIRST_BOOT_CONF is no public key" >&2; exit 1; }
[[ $TRUSTED_IPS =~ ^[0-9A-Fa-f.:/\ ]*[0-9A-Fa-f][0-9A-Fa-f.:/\ ]*$ ]] || { echo "TRUSTED_IPS in $FIRST_BOOT_CONF holds no addresses, or more than addresses" >&2; exit 1; }
# Each range as step 8's check reads it: lowercase, with its prefix length.
read -ra FIRST_BOOT_RANGES <<< "$RANGES"
[ "${#FIRST_BOOT_RANGES[@]}" -gt 0 ] || { echo "RANGES in $FIRST_BOOT_CONF holds no ranges" >&2; exit 1; }
for FIRST_BOOT_RANGE in "${FIRST_BOOT_RANGES[@]}"; do
  [[ $FIRST_BOOT_RANGE =~ ^[0-9a-f.:]+/[0-9]+$ ]] || { echo "RANGES in $FIRST_BOOT_CONF holds more than ranges" >&2; exit 1; }
done
case "$DATABASE" in '' | mariadb-server | mysql-server | postgresql) ;; *) echo "DATABASE in $FIRST_BOOT_CONF is no database eeploi installs" >&2; exit 1 ;; esac
