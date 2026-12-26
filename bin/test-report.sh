#!/usr/bin/env bash
# Runs report() from first-boot/start.sh against a fake eeploi on localhost, with a try every
# second and a short cap: taken at once, taken after failures, refused at once, refused after
# failures, a redirect, the cap with eeploi down and with no connection at all. The URL's token
# never shows in the output. Then step 11 itself, with a fake ip: over IPv4, with the server's
# IPv6, and without one. Then the step reports (step_report() in first-boot/start.sh): every step's
# STEP in the order a first boot sets them sends the six groups, each once, in order, over IPv4;
# with a fake eeploi that hangs on them, and with none at all, step_report returns at once and
# prints nothing, and a report after it still gets its retries; a failing step's failure report
# goes over IPv4. With REPORT_URL none (D-33), no curl runs at all: step 11 and a failing step only
# say there is no report, no group is marked sent, and the failure still deletes the values file.
# For CI.
set -euo pipefail
cd "$(dirname "$0")/.."

tmp=$(mktemp -d)
server=''
trap '[ -z "$server" ] || kill "$server" 2> /dev/null; rm -rf "$tmp"' EXIT

# The fake eeploi answers each POST with the next code in $tmp/codes, then with the last one, and
# writes each request body to $tmp/bodies. A step report (a path with /steps/) it writes to
# $tmp/steps and answers 204, after 30 seconds while $tmp/hang is there.
cat > "$tmp/server.py" <<'PY'
import http.server, os, sys, time
codes_file, bodies_file, port_file = sys.argv[1:4]
tmp = os.path.dirname(codes_file)
class Handler(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        body = self.rfile.read(int(self.headers.get('Content-Length', 0)))
        if '/steps/' in self.path:
            with open(os.path.join(tmp, 'steps'), 'a') as f:
                f.write(self.path + '\n')
            if os.path.exists(os.path.join(tmp, 'hang')):
                time.sleep(30)
            self.send_response(204)
            self.end_headers()
            return
        with open(bodies_file, 'ab') as f:
            f.write(body + b'\n')
        with open(codes_file) as f:
            codes = f.read().split()
        code = codes.pop(0) if len(codes) > 1 else codes[0]
        with open(codes_file, 'w') as f:
            f.write(' '.join(codes))
        self.send_response(int(code))
        self.send_header('Content-Length', '0')
        self.end_headers()
    def log_message(self, *args):
        pass
server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Handler)
with open(port_file, 'w') as f:
    f.write(str(server.server_port))
server.serve_forever()
PY
python3 "$tmp/server.py" "$tmp/codes" "$tmp/bodies" "$tmp/port" &
server=$!
for _ in $(seq 50); do [ -s "$tmp/port" ] && break; sleep 0.1; done
port=$(cat "$tmp/port")

# report() and step 11 as the server runs them, from one render of the first boot. Each case
# counts the cap from its own start (REPORT_FROM). Step 11 reads
# the host keys from $tmp/ssh.
rendered=$(bin/render.sh)
report=$(sed -n '/^report() {$/,/^}$/p' <<< "$rendered")
step=$(sed -n "/^STEP='11\. Report'$/,/^$/{s|/etc/ssh/|$tmp/ssh/|g;p;}" <<< "$rendered")
# step_report() with the list of groups above it, and every STEP= of a first boot from
# first-boot/start.sh on, which sends them, in order.
step_report=$(sed -n "/^IFS= read -r -d '' STEP_GROUPS <<'GROUPS' || true$/,/^}$/p" <<< "$rendered")
step_lines=$(sed -n "/^STEP='Start'$/,\$p" <<< "$rendered" | grep -E '^STEP=')
# first-boot/start.sh from there to its last EXIT trap: the output file, the DEBUG trap that sends
# the step reports and the failure report.
traps=$(sed -n "/^STEP='Start'$/,/^trap .* EXIT$/p" <<< "$rendered")
if [ -z "$report" ] || [ -z "$step" ] || ! grep -q '^step_report() {$' <<< "$step_report" || ! grep -q "' DEBUG$" <<< "$traps"; then
  echo 'report(), step 11, step_report() or the DEBUG trap is not in the render'
  exit 1
fi
mkdir "$tmp/ssh" "$tmp/bin"
echo 'ssh-ed25519 AAAA' > "$tmp/ssh/ssh_host_ed25519_key.pub"
# A fake ip that prints $tmp/ip-out, and a curl that writes its arguments to $tmp/curl-args, a
# step report's to $tmp/step-curl-args.
cat > "$tmp/bin/ip" <<'SH'
#!/usr/bin/env bash
[ "$*" = '-6 -o addr show scope global' ] && cat "$T/ip-out"
SH
cat > "$tmp/bin/curl" <<'SH'
#!/usr/bin/env bash
case "$*" in */steps/*) printf '%s\n' "$@" > "$T/step-curl-args" ;; *) printf '%s\n' "$@" > "$T/curl-args" ;; esac
PATH=${PATH#"$T/bin:"} exec curl "$@"
SH
chmod +x "$tmp/bin/ip" "$tmp/bin/curl"

fail=0
# run_ NAME CODES SCRIPT: runs SCRIPT after report() and step_report(), with the report URL $url,
# while the fake eeploi answers CODES, and shows its output. Captured, so a report left running with
# the output open holds it up. Sets rc to its exit and secs to its time; fails when the token is in
# the output.
url="http://127.0.0.1:$port/report/secret-token?signature=secret-signature"
run_() {
  local start=$SECONDS
  echo "$2" > "$tmp/codes"
  : > "$tmp/bodies"
  out=$(PATH="$tmp/bin:$PATH" T=$tmp bash -c "
    set -euo pipefail
    REPORT_URL='$url'
    REPORT_FROM=\$(date +%s)
    STEP_REPORTED='$tmp/step-reported'
    $report
    $step_report
    $3
  " 2>&1) && rc=0 || rc=$?
  secs=$((SECONDS - start))
  printf '%s\n' "$out" > "$tmp/out"
  [ -z "$out" ] || sed 's/^/  /' "$tmp/out"
  ! grep -q secret "$tmp/out" || { echo "$1: the token is in the output"; fail=1; return 1; }
}

# case_ NAME CODES CAP EXPECT MIN MAX UP: with a cap of CAP seconds, report() exits EXPECT (0 or
# 1) after MIN to MAX tries. The cap counts whole seconds, so it allows one try more or less. UP
# is 1 when the fake eeploi listens, so it must have got the report on each try.
case_() {
  local name=$1 cap=$3 expect=$4 min=$5 max=$6 up=$7 tries
  run_ "$name" "$2" "REPORT_EVERY=1 REPORT_FOR=$cap
    report --data-urlencode 'host_keys=ssh-ed25519 AAAA'" || return 0
  tries=$(grep -c '^Report: try ' "$tmp/out" || true)
  if [ "$rc" -ne "$expect" ]; then
    echo "$name: exit $rc, not $expect"
    fail=1
  elif [ "$tries" -lt "$min" ] || [ "$tries" -gt "$max" ]; then
    echo "$name: $tries tries, not $min to $max"
    fail=1
  elif [ "$up" -eq 1 ] && [ "$(grep -cx 'host_keys=ssh-ed25519+AAAA' "$tmp/bodies")" -ne "$tries" ]; then
    echo "$name: eeploi did not get the report on each try"
    fail=1
  else
    echo "$name: ok"
  fi
}

# step_ NAME BODY: step 11, with ip printing stdin, sends BODY once, over IPv4.
step_() {
  local name=$1 body=$2
  cat > "$tmp/ip-out"
  run_ "$name" 200 "REPORT_EVERY=1 REPORT_FOR=4
    $step" || return 0
  if [ "$rc" -ne 0 ]; then
    echo "$name: exit $rc, not 0"
    fail=1
  elif ! grep -qx -- -4 "$tmp/curl-args"; then
    echo "$name: not over IPv4 (no curl -4)"
    fail=1
  elif [ "$(cat "$tmp/bodies")" != "$body" ]; then
    echo "$name: eeploi got '$(cat "$tmp/bodies")', not '$body'"
    fail=1
  else
    echo "$name: ok"
  fi
}

case_ 'taken at once' 200 30 0 1 1 1
case_ 'taken after failures' '503 530 408 429 500 204' 30 0 6 6 1
case_ 'refused at once' 410 30 1 1 1 1
case_ 'refused after failures' '503 410' 30 1 2 2 1
case_ 'a redirect' 302 30 1 1 1 1
case_ 'eeploi down, the cap' 503 4 1 3 5 1
step_ 'step 11, with an IPv6' 'host_keys=ssh-ed25519+AAAA&ipv6=2001%3Adb8%3A%3A1' <<'IP'
2: eth0    inet6 fd00::1/64 scope global \       valid_lft forever preferred_lft forever
2: eth0    inet6 2001:db8::5/64 scope global temporary dynamic \       valid_lft 86000sec preferred_lft 14000sec
2: eth0    inet6 2001:db8::6/64 scope global deprecated dynamic \       valid_lft 86000sec preferred_lft 0sec
2: eth0    inet6 2001:db8::1/64 scope global \       valid_lft forever preferred_lft forever
2: eth0    inet6 2001:db8::2/64 scope global \       valid_lft forever preferred_lft forever
IP
step_ 'step 11, only addresses not to send' 'host_keys=ssh-ed25519+AAAA' <<'IP'
2: eth0    inet6 2001:db8::7/64 scope global tentative \       valid_lft forever preferred_lft forever
2: eth0    inet6 2001:db8::8/64 scope global dadfailed tentative \       valid_lft forever preferred_lft forever
2: eth0    inet6 2001:db8::5/64 scope global temporary dynamic \       valid_lft 86000sec preferred_lft 14000sec
2: eth0    inet6 fdaa::1/64 scope global \       valid_lft forever preferred_lft forever
IP
step_ 'step 11, without an IPv6' 'host_keys=ssh-ed25519+AAAA' < /dev/null
# steps_ NAME CODES SCRIPT: run_ for the step reports, with a URL without a query, as eeploi's, a
# try every second, and no step reported yet.
steps_() {
  : > "$tmp/steps"
  rm -f "$tmp/step-reported"
  url="http://127.0.0.1:$port/report/secret-token" run_ "$1" "$2" "REPORT_EVERY=1 REPORT_FOR=30
    $3"
}
# got_steps [--any] GROUP...: the fake eeploi got a step report for each GROUP, in order (with
# --any, in any order: two sent at once may arrive swapped), and no other, within 3 seconds.
got_steps() {
  local want sort=cat
  [ "$1" != --any ] || { sort='sort'; shift; }
  want=$(printf '/report/secret-token/steps/%s\n' "$@" | $sort)
  for _ in $(seq 30); do [ "$($sort "$tmp/steps")" != "$want" ] || return 0; sleep 0.1; done
  echo "  got: $(tr '\n' ' ' < "$tmp/steps")"
  return 1
}
# none_ NAME: no step report came, and none is marked sent.
none_() {
  sleep 1
  if [ "$rc" -ne 0 ] || [ -n "$out" ] || [ -s "$tmp/steps" ] || [ -s "$tmp/bodies" ] || [ -s "$tmp/step-reported" ]; then
    echo "$1: exit $rc, output, a request or a group marked sent"
    fail=1
  else
    echo "$1: ok"
  fi
}

# Every STEP of a first boot in order, each waiting for its report: the six, each once.
steps_ 'step reports, in order' 200 "${step_lines//$'\n'/$'; step_report; wait\n'}; step_report; wait" || true
if [ "$rc" -ne 0 ] || [ -n "$out" ]; then
  echo "step reports, in order: exit $rc, or output"
  fail=1
elif ! got_steps helper packages users ssh-firewall updates web-server; then
  echo 'step reports, in order: not the six groups, each once, in order'
  fail=1
else
  echo 'step reports, in order: ok'
fi

# A step report gets one try of 5 seconds at most, over IPv4: curl with --max-time 5 and -4, and no
# --retry.
if [ "$(grep -A 1 -x -- --max-time "$tmp/step-curl-args" | tail -n 1)" != 5 ] || grep -q -- --retry "$tmp/step-curl-args" \
  || ! grep -qx -- -4 "$tmp/step-curl-args"; then
  echo "step reports, one try over IPv4: curl's arguments: $(tr '\n' ' ' < "$tmp/step-curl-args")"
  fail=1
else
  echo 'step reports, one try over IPv4: ok'
fi

# A report URL with a query or a fragment, and an empty STEP: no step report.
: > "$tmp/steps"
rm -f "$tmp/step-reported"
run_ 'step reports, a URL with a query' 200 "STEP='0. Values'; step_report; wait" || true
none_ 'step reports, a URL with a query'
url="http://127.0.0.1:$port/report/secret-token#x" run_ 'step reports, a URL with a fragment' 200 "STEP='0. Values'; step_report; wait" || true
none_ 'step reports, a URL with a fragment'
steps_ 'step reports, an empty STEP' 200 "STEP=''; step_report; wait" || true
none_ 'step reports, an empty STEP'

# A fake eeploi that takes each step report and hangs: two groups, then a report that eeploi takes
# on its second try. Only the report's two tries print, in about a second.
touch "$tmp/hang"
steps_ 'step reports, eeploi hangs' '503 200' "STEP='0. Values'; step_report
  STEP='1. Packages'; step_report
  report --data-urlencode 'host_keys=ssh-ed25519 AAAA'" || true
if [ "$rc" -ne 0 ] || [ "$secs" -gt 3 ]; then
  echo "step reports, eeploi hangs: exit $rc after $secs seconds, not 0 within 3"
  fail=1
elif [ "$(grep -c '^Report: try ' <<< "$out")" -ne 2 ] || [ "$(grep -c . <<< "$out")" -ne 2 ]; then
  echo 'step reports, eeploi hangs: not just the two tries of the report in the output'
  fail=1
elif [ "$(grep -cx 'host_keys=ssh-ed25519+AAAA' "$tmp/bodies")" -ne 2 ] || ! got_steps --any helper packages; then
  echo 'step reports, eeploi hangs: eeploi did not get both step reports and both tries'
  fail=1
else
  echo 'step reports, eeploi hangs: ok'
fi

# The real DEBUG trap, with eeploi hanging on step reports: two steps, the second fails. One
# failure report, with that step and its last line, the values file gone, within 3 seconds (the
# failure report waits 1), over IPv4, and nothing printed but the steps' lines and the report's try.
rm -f "$tmp/reported"
: > "$tmp/curl-args"
touch "$tmp/conf"
steps_ 'step reports, a failing step' 200 "REPORTED='$tmp/reported' FIRST_BOOT_CONF='$tmp/conf'
  $traps
  STEP='0. Values'
  echo 'a line'
  STEP='1. Packages'
  echo 'the last line'
  false" || true
if [ "$rc" -ne 1 ] || [ "$secs" -gt 3 ]; then
  echo "step reports, a failing step: exit $rc after $secs seconds, not 1 within 3"
  fail=1
elif [ "$(grep -c . <<< "$out")" -ne 3 ] || [ "$(grep -c '^Report: try 1, HTTP 200' <<< "$out")" -ne 1 ]; then
  echo 'step reports, a failing step: not the two lines and one try in the output'
  fail=1
elif [ "$(cat "$tmp/bodies")" != 'failed=1.+Packages&error=the+last+line' ] || [ -e "$tmp/conf" ] || ! got_steps --any helper packages; then
  echo 'step reports, a failing step: not one failure report of step 1 and its line, the values file gone, and both groups'
  fail=1
elif ! grep -qx -- -4 "$tmp/curl-args"; then
  echo 'step reports, a failing step: the failure report not over IPv4 (no curl -4)'
  fail=1
else
  echo 'step reports, a failing step: ok'
fi

# No step report's curl outlives its 5 seconds: none left 6 seconds after the last one started.
sleep 6
if pgrep -f 'secret-token/steps/' > /dev/null; then
  echo 'step reports, 5 seconds at most: a curl still runs'
  fail=1
else
  echo 'step reports, 5 seconds at most: ok'
fi
rm -f "$tmp/hang"

# REPORT_URL none: step 11 after a step that starts a group, then a failing step with the real
# traps. Only the "No report" lines and the step's own print; no curl runs, nothing comes in, no
# group is marked sent; the failure deletes the values file.
# none_report NAME EXPECT LINES: run_ exited EXPECT, printed LINES and nothing else, and nothing
# tried to report.
none_report() {
  if [ "$rc" -ne "$2" ] || [ "$out" != "$3" ]; then
    echo "$1: exit $rc, not $2, or not only the lines expected"
    fail=1
  elif [ -e "$tmp/curl-args" ] || [ -e "$tmp/step-curl-args" ] || [ -s "$tmp/bodies" ] || [ -s "$tmp/steps" ] || [ -e "$tmp/step-reported" ]; then
    echo "$1: a curl ran, a request came in or a group is marked sent"
    fail=1
  else
    echo "$1: ok"
  fi
}
rm -f "$tmp/curl-args" "$tmp/step-curl-args" "$tmp/step-reported" "$tmp/reported"
: > "$tmp/steps"
url=none run_ 'REPORT_URL none, step 11' 200 "STEP='0. Values'; step_report; wait
  $step" || true
sleep 1
none_report 'REPORT_URL none, step 11' 0 'No report: REPORT_URL is none'
touch "$tmp/conf"
url=none run_ 'REPORT_URL none, a failing step' 200 "REPORTED='$tmp/reported' FIRST_BOOT_CONF='$tmp/conf'
  $traps
  STEP='1. Packages'
  echo 'the last line'
  false" || true
sleep 1
none_report 'REPORT_URL none, a failing step' 1 $'the last line\nNo report: REPORT_URL is none'
[ ! -e "$tmp/conf" ] || { echo 'REPORT_URL none, a failing step: the values file is still there'; fail=1; }

# A port nothing listens on: the fake eeploi's, once it is stopped.
kill "$server"
wait "$server" 2> /dev/null || true
server=''
case_ 'no connection, the cap' 200 4 1 3 5 0
steps_ 'step reports, no connection' 200 "STEP='0. Values'; step_report; STEP='1. Packages'; step_report" || true
if [ "$rc" -ne 0 ] || [ "$secs" -gt 1 ] || [ -n "$out" ]; then
  echo "step reports, no connection: exit $rc after $secs seconds, or output"
  fail=1
elif [ "$(cat "$tmp/step-reported")" != $'helper\npackages' ]; then
  echo 'step reports, no connection: not both groups marked sent'
  fail=1
else
  echo 'step reports, no connection: ok'
fi

exit "$fail"
