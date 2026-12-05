#!/usr/bin/env bash
# Runs report() from first-boot/start.sh against a fake eeploi on localhost, with a try every
# second and a short cap: taken at once, taken after failures, refused at once, refused after
# failures, a redirect, the cap with eeploi down and with no connection at all. The URL's token
# never shows in the output. Then step 11 itself, with a fake ip: over IPv4, with the server's
# IPv6, and without one. For CI.
set -euo pipefail
cd "$(dirname "$0")/.."

tmp=$(mktemp -d)
server=''
trap '[ -z "$server" ] || kill "$server" 2> /dev/null; rm -rf "$tmp"' EXIT

# The fake eeploi answers each POST with the next code in $tmp/codes, then with the last one, and
# writes each request body to $tmp/bodies.
cat > "$tmp/server.py" <<'PY'
import http.server, sys
codes_file, bodies_file, port_file = sys.argv[1:4]
class Handler(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        body = self.rfile.read(int(self.headers.get('Content-Length', 0)))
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
server = http.server.HTTPServer(('127.0.0.1', 0), Handler)
with open(port_file, 'w') as f:
    f.write(str(server.server_port))
server.serve_forever()
PY
python3 "$tmp/server.py" "$tmp/codes" "$tmp/bodies" "$tmp/port" &
server=$!
for _ in $(seq 50); do [ -s "$tmp/port" ] && break; sleep 0.1; done
port=$(cat "$tmp/port")

# report() as the server runs it, from the rendered first boot.
report=$(bin/render.sh | sed -n '/^report() {$/,/^}$/p')

fail=0
# case_ NAME CODES CAP EXPECT MIN MAX UP: with a cap of CAP seconds, report() exits EXPECT (0 or
# 1) after MIN to MAX tries. The cap counts whole seconds, so it allows one try more or less. UP
# is 1 when the fake eeploi listens, so it must have got the report on each try.
case_() {
  local name=$1 codes=$2 cap=$3 expect=$4 min=$5 max=$6 up=$7 rc tries
  echo "$codes" > "$tmp/codes"
  : > "$tmp/bodies"
  bash -c "
    set -euo pipefail
    REPORT_URL='http://127.0.0.1:$port/report/secret-token?signature=secret-signature'
    $report
    REPORT_EVERY=1 REPORT_FOR=$cap
    report --data-urlencode 'host_keys=ssh-ed25519 AAAA'
  " > "$tmp/out" 2>&1 && rc=0 || rc=$?
  sed 's/^/  /' "$tmp/out"
  tries=$(grep -c '^Report: try ' "$tmp/out" || true)
  if [ "$rc" -ne "$expect" ]; then
    echo "$name: exit $rc, not $expect"
    fail=1
  elif [ "$tries" -lt "$min" ] || [ "$tries" -gt "$max" ]; then
    echo "$name: $tries tries, not $min to $max"
    fail=1
  elif grep -q secret "$tmp/out"; then
    echo "$name: the token is in the output"
    fail=1
  elif [ "$up" -eq 1 ] && [ "$(grep -cx 'host_keys=ssh-ed25519+AAAA' "$tmp/bodies")" -ne "$tries" ]; then
    echo "$name: eeploi did not get the report on each try"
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

# Step 11 as the server runs it, with the host keys from $tmp/ssh, a fake ip that prints
# $tmp/ip-out, and a curl that writes its arguments to $tmp/curl-args before it runs.
step=$(bin/render.sh | sed -n "/^STEP='11\. Report'$/,/^$/p" | sed "s|/etc/ssh/|$tmp/ssh/|g")
mkdir "$tmp/ssh" "$tmp/bin"
echo 'ssh-ed25519 AAAA' > "$tmp/ssh/ssh_host_ed25519_key.pub"
cat > "$tmp/bin/ip" <<SH
#!/usr/bin/env bash
[ "\$*" = '-6 -o addr show scope global' ] && cat '$tmp/ip-out'
SH
cat > "$tmp/bin/curl" <<SH
#!/usr/bin/env bash
printf '%s\n' "\$@" > '$tmp/curl-args'
exec '$(command -v curl)' "\$@"
SH
chmod +x "$tmp/bin/ip" "$tmp/bin/curl"

# step_ NAME BODY: step 11, with ip printing stdin, sends BODY once, over IPv4.
step_() {
  local name=$1 body=$2 rc
  cat > "$tmp/ip-out"
  echo 200 > "$tmp/codes"
  : > "$tmp/bodies"
  PATH="$tmp/bin:$PATH" bash -c "
    set -euo pipefail
    REPORT_URL='http://127.0.0.1:$port/report/secret-token?signature=secret-signature'
    $report
    $step
  " > "$tmp/out" 2>&1 && rc=0 || rc=$?
  sed 's/^/  /' "$tmp/out"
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

step_ 'step 11, with an IPv6' 'host_keys=ssh-ed25519+AAAA&ipv6=2001%3Adb8%3A%3A1' <<'IP'
2: eth0    inet6 fd00::1/64 scope global \       valid_lft forever preferred_lft forever
2: eth0    inet6 2001:db8::5/64 scope global temporary dynamic \       valid_lft 86000sec preferred_lft 14000sec
2: eth0    inet6 2001:db8::6/64 scope global deprecated dynamic \       valid_lft 86000sec preferred_lft 0sec
2: eth0    inet6 2001:db8::1/64 scope global \       valid_lft forever preferred_lft forever
2: eth0    inet6 2001:db8::2/64 scope global \       valid_lft forever preferred_lft forever
IP
step_ 'step 11, only addresses not to send' 'host_keys=ssh-ed25519+AAAA' <<'IP'
2: eth0    inet6 2001:db8::5/64 scope global temporary dynamic \       valid_lft 86000sec preferred_lft 14000sec
2: eth0    inet6 fdaa::1/64 scope global \       valid_lft forever preferred_lft forever
IP
step_ 'step 11, without an IPv6' 'host_keys=ssh-ed25519+AAAA' < /dev/null
# A port nothing listens on: the fake eeploi's, once it is stopped.
kill "$server"
wait "$server" 2> /dev/null || true
server=''
case_ 'no connection, the cap' 200 4 1 3 5 0

exit "$fail"
