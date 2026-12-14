# The start of the first boot: in the user data, and again in front of every step of the release,
# which the helper runs each as a script of its own.
# D-33: one report a server, whichever process fails first.
# cloud-init runs this without HOME, and Composer's installer refuses to run without it.
export HOME=/root COMPOSER_HOME=/root/.config/composer

# The first boot's values (first-boot/values.sh), read, never sourced. One rule a key: the key, a
# space, then the pattern its whole value must match. Every key is required, each once, and no
# other line; no CR or NUL anywhere. A new value is one line here and one in the file.
FIRST_BOOT_CONF=/etc/eeploi/first-boot.conf
IFS= read -r -d '' FIRST_BOOT_RULES <<'RULES' || true
REPORT_URL ^https?://[!-~]+$
RECIPES_VERSION ^(0|[1-9][0-9]{0,3})\.(0|[1-9][0-9]{0,4})\.(0|[1-9][0-9]{0,5})$
PROVIDER ^[a-z0-9]([a-z0-9-]{0,30}[a-z0-9])?$
DEPLOY_USER ^[a-z][a-z0-9_-]{1,31}$
SSH_PORT ^(22|1[0-9]{4}|2[0-9]{4}|3[01][0-9]{3}|32[0-6][0-9]{2}|327[0-5][0-9]|3276[0-7])$
PHP ^[0-9]\.[0-9]$
DEPLOY_KEY ^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp256) [A-Za-z0-9+/=]+( [^'"\\]*)?$
TRUSTED_IPS ^[0-9A-Fa-f.:/ ]*[0-9A-Fa-f][0-9A-Fa-f.:/ ]*$
RANGES ^( ?[0-9a-f.:]+/[0-9]+)+$
DATABASE ^(mariadb-server|mysql-server|postgresql)?$
ADMIN_USER ^[a-z]*$
ADMIN_KEY ^[ -~]*$
ADMIN_HASH ^[!-~]*$
RULES
# Until the report is there, a failure only takes the values file: without the URL nothing reports.
trap '[ $? -eq 0 ] || rm -f "$FIRST_BOOT_CONF"' EXIT
first_boot_values() {
  local LC_ALL=C line key value rule seen=' '
  if [ ! -f "$FIRST_BOOT_CONF" ] || [ -L "$FIRST_BOOT_CONF" ] || [ "$(stat -c %U:%a "$FIRST_BOOT_CONF")" != root:600 ]; then
    echo "$FIRST_BOOT_CONF is no file of root's alone: no first boot here" >&2
    return 1
  fi
  # shellcheck disable=SC2094 # both only read it
  tr -d '\000\r' < "$FIRST_BOOT_CONF" | cmp -s - "$FIRST_BOOT_CONF" || { echo "$FIRST_BOOT_CONF holds a CR or a NUL" >&2; return 1; }
  while IFS= read -r line || [ -n "$line" ]; do
    key=${line%%=*} value=${line#*=} rule=''
    if [[ $key =~ ^[A-Z][A-Z_]*$ ]] && [ "$key" != "$line" ]; then rule=$(grep -m 1 "^$key " <<< "$FIRST_BOOT_RULES" || true); fi
    [ -n "$rule" ] || { echo "a line in $FIRST_BOOT_CONF that is no value" >&2; return 1; }
    case "$seen" in *" $key "*) echo "$key is twice in $FIRST_BOOT_CONF" >&2; return 1 ;; esac
    seen+="$key "
    [[ $value =~ ${rule#* } ]] || { echo "$key in $FIRST_BOOT_CONF is not as it must be" >&2; return 1; }
    printf -v "$key" '%s' "$value"
  done < "$FIRST_BOOT_CONF"
  while read -r key _; do
    [ -n "$key" ] || continue
    case "$seen" in *" $key "*) ;; *) echo "no $key in $FIRST_BOOT_CONF" >&2; return 1 ;; esac
  done <<< "$FIRST_BOOT_RULES"
  [ "$DEPLOY_USER" != root ] || { echo "DEPLOY_USER in $FIRST_BOOT_CONF is root" >&2; return 1; }
}
first_boot_values || exit 1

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
  local try=0 headers code rc
  while :; do
    try=$((try + 1))
    # The code is that of the last status line in the headers, none without an answer. Its first
    # three characters only, as a status line without a reason phrase ends in a CR.
    headers=$(curl -s -o /dev/null -D - --max-time 20 "$@" "$REPORT_URL") && rc=0 || rc=$?
    code=$(awk '/^HTTP\//{ c = substr($2, 1, 3) } END { print c }' <<< "$headers")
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
# D-34: eeploi shows how far a first boot got. Each group of steps reports its name as its first step
# starts, once a server (a line in STEP_REPORTED a group): POST to the report URL with /steps/<group>
# appended, no body. One try in the background, for 5 seconds at most, its output nowhere; one that
# fails or gets no answer is skipped, and the first boot never waits for it or tries it again.
# Each step's group, by its STEP. Every step but the final report has one; the six names, in this
# order, are eeploi's (bin/check-layout.sh).
STEP_REPORTED=/run/eeploi-first-boot-steps
IFS= read -r -d '' STEP_GROUPS <<'GROUPS' || true
helper 0. Lock root password
helper 0. Values
helper 0. apt retries
helper 0. cloud-init after AppArmor
helper 0. Stop apt's timers
helper 0. Clean baseline
helper 0. Swap
helper 0. Helper
packages 1. Packages
users 2. Deploy user
users 3. Sudo for the deploy user
users 4. Admin user
ssh-firewall 4. SSH
ssh-firewall 5. Firewall
ssh-firewall 6. fail2ban for SSH on the custom port
ssh-firewall 6. fail2ban: eeploi's addresses
updates 7. Updates and kernel hardening
updates 7. Install updates
web-server 8. nginx: real visitor IPs
web-server 8. nginx
web-server 9. Logs
web-server 10. Start everything
GROUPS
step_report() {
  local group name
  while read -r group name; do [ "$name" != "$STEP" ] || break; done <<< "$STEP_GROUPS"
  [ "$name" = "$STEP" ] || return 0
  ! grep -qsxF "$group" "$STEP_REPORTED" || return 0
  echo "$group" >> "$STEP_REPORTED"
  curl -s -o /dev/null --max-time 5 --data '' "$REPORT_URL/steps/$group" < /dev/null > /dev/null 2>&1 &
}
STEP='Start'
SEEN=''
OUTPUT=$(mktemp)
exec > >(tee -a "$OUTPUT") 2> >(tee -a "$OUTPUT" >&2)
# Each step starts with an empty output file, so the line reported is the failing step's own, and
# sends its group's report.
trap '[ "$STEP" = "$SEEN" ] || { SEEN=$STEP; : > "$OUTPUT"; step_report || true; }' DEBUG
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
