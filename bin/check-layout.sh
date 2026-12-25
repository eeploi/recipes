#!/usr/bin/env bash
# Checks the repo layout: there is an OS folder (bin/os-folders.sh), and CI has one entry for each.
# Every file in each OS folder's steps and bootstrap (the user data) has a path the helper takes,
# exists and is no link, and every step in them sets STEP=, has its .check.sh next to it, has one
# marker in markers and is in the README table. The user data calls the helper
# (first-boot/run.sh). Every step of the release holds only the values the helper fills, and so does
# first-boot/start.sh, which starts each of them at a first boot (bin/render.sh --release-step). A
# provider leaves out only steps of the release. Each list of steps
# has a list of probes, whose probes are named, listed and in PROBES.md as below. Every step but the
# final report has one of the six groups its step report names, in order (first-boot/start.sh). Every D-n a
# comment names is an entry in DECISIONS.md, numbered in order. Step 1 and its check pin the same
# Composer and the same sources, and step 7 and its check allow the same origins, one for each source.
set -uo pipefail
export LC_ALL=C # the path rule below matches ASCII only, as the helper's
cd "$(dirname "$0")/.." || exit 1
# shellcheck source=bin/os-folders.sh
. bin/os-folders.sh

# The OS folders, and their lists of steps and user data.
os_folders_load . || { echo "no OS folder (bin/os-folders.sh)"; exit 1; }
steps_lists=("${oses[@]/%//steps}") boot_lists=("${oses[@]/%//bootstrap}")

# Steps without a check, by name. They only run at the first boot eeploi creates. Two talk to the
# network (the helper download, the report to eeploi), so a read-only check has nothing to read;
# D-31: the admin user is the owner's after the first boot, so no check judges it.
NO_CHECK='first-boot/00-helper.sh first-boot/04-admin-user.sh first-boot/11-report.sh'

# The helper's rule for a path in a manifest (recipe-run), as in bin/build-release.sh.
part='[A-Za-z0-9_][A-Za-z0-9._-]*'
path_name="^$part(/$part)*\$"

fail=0
bad() { echo "$1: $2"; fail=1; }
# entry_ok LIST FILE: FILE, an entry of LIST, has a path the helper takes, exists and is no link.
entry_ok() {
  if ! [[ "$2" =~ $path_name ]]; then bad "$1" "$2 is no path the helper takes: each part $part"; return 1; fi
  [ -f "$2" ] || { bad "$1" "$2 does not exist"; return 1; }
  [ ! -L "$2" ] || { bad "$1" "$2 is a link"; return 1; }
}

# shellcheck disable=SC2094 # bad() only prints
for list in "${steps_lists[@]}" "${boot_lists[@]}"; do
  [ -f "$list" ] || { bad "$list" "does not exist"; continue; }
  while IFS= read -r file || [ -n "$file" ]; do
    case "$file" in '' | '#'*) continue ;; esac
    entry_ok "$list" "$file" || continue

    name=${file##*/}
    case "$name" in [0-9][0-9]-*.sh) ;; *) continue ;; esac # start.sh and values.sh are no steps

    grep -q '^STEP=' "$file" || bad "$file" "sets no STEP="
    case " $NO_CHECK " in
      *" $file "*) ;;
      *)
        check=${file%.sh}.check.sh
        [ -f "$check" ] || bad "$file" "has no ${check##*/}"
        [ ! -L "$check" ] || bad "$check" "is a link"
        ;;
    esac
    case $(awk -v f="$file" '$1 !~ /^#/ && $2 == f' markers | wc -l | tr -d ' ') in
      0) bad "$file" "has no marker in markers" ;;
      1) ;;
      *) bad "$file" "has more than one marker in markers" ;;
    esac
    grep -qF "\`$file\`" README.md || bad "$file" "is not in the README table"
  done < "$list"
done

# The user data next to each list of steps calls the helper. Every file of the release (the steps,
# start.sh, the values and first-boot/start.sh) holds no {name} but the helper's five, the values
# bin/render.sh fills with helper_values. ${name} and $x{name} are bash.
for steps in "${steps_lists[@]}"; do
  grep -qxF first-boot/run.sh "${steps%/steps}/bootstrap" || bad "${steps%/steps}/bootstrap" "does not call the helper (first-boot/run.sh)"
  grep -qxF first-boot/start.sh "$steps" || bad "$steps" "has no first-boot/start.sh"
  # shellcheck disable=SC2094 # bad() only prints
  while IFS= read -r file; do
    [ -f "$file" ] || continue
    # shellcheck disable=SC2016 # the $ is in a regex
    ! grep -qvE '\{(user|port|php|version|name)\}$' < <(grep -oE '(^|[^$A-Za-z0-9_])\{[a-z_]+\}' "$file") \
      || bad "$file" "is in the release, and holds a value the helper does not fill"
  done < <(grep -vE '^(#|$)' "$steps")
done

# D-33: the user data holds no value as shell code. Its files hold only {values}, the first boot's
# values as one base64 string in single quotes (first-boot/values.sh), and {helper_download}, whole
# lines eeploi renders; a file in both lists holds the helper's values only, as checked above.
for list in "${boot_lists[@]}"; do
  # shellcheck disable=SC2094 # bad() only prints
  while IFS= read -r file; do
    [ -f "$file" ] || continue
    ! grep -qxF "$file" "${list%/bootstrap}/steps" || continue
    # shellcheck disable=SC2016 # the $ is in a regex
    ! grep -qvE '^(\{values\}|\{helper_download\})$' < <(grep -oE '(^|[^$A-Za-z0-9_])\{[a-z_]+\}' "$file" | grep -oE '\{[a-z_]+\}') \
      || bad "$file" "is in the user data, and holds a value other than {values} and {helper_download}"
  done < <(grep -vE '^(#|$)' "$list")
done
grep -qxF "(umask 077 && printf '%s' '{values}' | base64 -d > /etc/eeploi/first-boot.conf)" first-boot/values.sh \
  || bad first-boot/values.sh "does not write {values} as one base64 string in single quotes"

# D-34: every step but the final report has one group in first-boot/start.sh (STEP_GROUPS), by its
# STEP, and each line there is a step's. In the order a first boot runs them (the user data, the
# release at its call, then the rest of the user data), the groups run one after the other, each
# in one run of steps, exactly as GROUP_NAMES; counted from first-boot/start.sh, which sends them (a
# step before it is in the first group).
GROUP_NAMES='helper packages users ssh-firewall updates web-server'
NO_GROUP='first-boot/11-report.sh'
step_groups=$(sed -n "/^IFS= read -r -d '' STEP_GROUPS <<'GROUPS' || true\$/,/^GROUPS\$/p" first-boot/start.sh | sed '1d;$d')
[ -n "$step_groups" ] || bad first-boot/start.sh "has no STEP_GROUPS"
step_names=$'\n'
for steps in "${steps_lists[@]}"; do
  runs='' last='' sends=0
  # shellcheck disable=SC2094 # bad() only prints
  while IFS= read -r file; do
    [ "$file" != first-boot/start.sh ] || sends=1
    if ! [[ $file =~ /[0-9][0-9]-[^/]*\.sh$ ]] || [ ! -f "$file" ]; then continue; fi
    name=$(sed -n "s/^STEP=\(['\"]\)\(.*\)\1\$/\2/p" "$file" | head -n 1)
    step_names+="$name"$'\n'
    group='' n=0
    while read -r g step; do [ "$step" != "$name" ] || { group=$g; n=$((n + 1)); }; done <<< "$step_groups"
    case " $NO_GROUP " in
      *" $file "*) [ "$n" -eq 0 ] || bad "$file" "is the final report, and has a group"; continue ;;
    esac
    [ "$n" -eq 1 ] || { bad "$file" "has no one group in first-boot/start.sh (STEP_GROUPS, by STEP='$name')"; continue; }
    if [ "$sends" -eq 0 ]; then
      [ "$group" = "${GROUP_NAMES%% *}" ] || bad "$file" "runs before first-boot/start.sh, so its group is ${GROUP_NAMES%% *}, not $group"
      continue
    fi
    [ "$group" = "$last" ] || runs+=" $group"
    last=$group
  done < <(bootstrap=${steps%/steps}/bootstrap
    { sed '/^first-boot\/run\.sh$/q' "$bootstrap"; cat "$steps"; sed '1,/^first-boot\/run\.sh$/d' "$bootstrap"; } | grep -vE '^(#|$)')
  [ "${runs# }" = "$GROUP_NAMES" ] || bad "$steps" "runs the groups as: ${runs# }; not one after the other as: $GROUP_NAMES"
done
while read -r group name; do
  case "$step_names" in *$'\n'"$name"$'\n'*) ;; *) bad first-boot/start.sh "STEP_GROUPS: $name is no step's STEP" ;; esac
done <<< "$step_groups"

# Each line in providers: a name, then the steps of the release it leaves out, if any.
# shellcheck disable=SC2094 # bad() only prints
while read -r provider word rest || [ -n "$provider" ]; do
  case "$provider" in '' | '#'*) continue ;; esac
  [ -z "$word" ] || [ "$word" = without ] || { bad providers "$provider: a name, then without and steps, or nothing"; continue; }
  [ -z "$word" ] || [ -n "$rest" ] || bad providers "$provider: without, and no step"
  for file in $rest; do
    if ! [[ $file =~ /[0-9][0-9]-[^/]*\.sh$ ]] || ! grep -qxF "$file" "${steps_lists[@]}"; then bad providers "$provider: $file is no step of the release"; fi
  done
done < providers

# Every list of steps has a list of probes next to it. Each probe in it has a path the helper
# takes, exists, is no link, is named NN-name.probe.sh with a name no other probe in the list has,
# holds no {name} value (nothing fills it) and is in the probe table in PROBES.md. Every probe in the
# repo is in a list.
listed=' '
for steps in "${steps_lists[@]}"; do
  list=${steps%/steps}/probes
  [ -f "$list" ] || { bad "$list" "does not exist"; continue; }
  names=' '
  # shellcheck disable=SC2094 # bad() only prints
  while IFS= read -r file || [ -n "$file" ]; do
    case "$file" in '' | '#'*) continue ;; esac
    entry_ok "$list" "$file" || continue
    [[ "$file" =~ /[0-9][0-9]-([a-z0-9-]+)\.probe\.sh$ ]] || { bad "$list" "$file is not named NN-name.probe.sh"; continue; }
    name=${BASH_REMATCH[1]}
    case "$names" in *" $name "*) bad "$list" "$file: another probe is named $name" ;; esac
    names+="$name "
    listed+="$file "
    # shellcheck disable=SC2016 # the $ is in a regex
    ! grep -qE '(^|[^$A-Za-z0-9_])\{[a-z_]+\}' "$file" || bad "$file" "holds a {name} value, which nothing fills in a probe"
    grep -qF "\`$file\`" PROBES.md || bad "$file" "is not in the probe table in PROBES.md"
  done < "$list"
done
while IFS= read -r file; do
  case "$listed" in *" $file "*) ;; *) bad "$file" "is in no list of probes" ;; esac
done < <(find first-boot stack "${oses[@]}" -name '*.probe.sh' | LC_ALL=C sort)

# Each line in markers: a known marker, a step that a list of steps runs, and known flags.
# shellcheck disable=SC2094 # bad() only prints
while read -r marker file flags rest || [ -n "$marker" ]; do
  case "$marker" in '' | '#'*) continue ;; esac
  case "$marker" in first-boot | always | window) ;; *) bad markers "$marker is no marker (first-boot, always, window)" ;; esac
  [ -z "$rest" ] || bad markers "$file: more than a marker, a file and flags"
  IFS=, read -ra flag_list <<< "$flags"
  for flag in ${flag_list[@]+"${flag_list[@]}"}; do
    case "$flag" in security | needs-restart | needs-reboot) ;; *) bad markers "$file: $flag is no flag (security, needs-restart, needs-reboot)" ;; esac
  done
  grep -qxF "$file" "${steps_lists[@]}" "${boot_lists[@]}" || bad markers "$file is in no list of steps"
  # A step without a check, or one for a server eeploi creates, never runs on a live server.
  case " $NO_CHECK " in *" $file "*) no_check=1 ;; *) no_check=0 ;; esac
  if [ "$marker" != first-boot ] && { [[ "$file" == first-boot/* ]] || [ "$no_check" -eq 1 ]; }; then
    bad markers "$file can only be first-boot"
  fi
  # On a live server the helper fills only the values bin/render.sh --step fills, and refuses any other:
  # rendered for each OS folder whose lists hold the step.
  if [ "$marker" = always ] && [ -f "$file" ]; then
    for os in "${oses[@]}"; do
      grep -qxF "$file" "$os/steps" "$os/bootstrap" || continue
      RECIPES_OS=$os bin/render.sh --step "$file" > /dev/null || { bad "$file" "is always, and holds a value the helper does not fill"; break; }
    done
  fi
done < markers

# DECISIONS.md numbers its entries D-1, D-2 … in order, each once, each heading as `## D-n: title`.
# Every file an entry's Where names has a D-n comment, and every D-n a comment names (in a script,
# a workflow, markers or a list of steps) is an entry. Files, not git: the release build runs this
# in an extracted tree.
grep -nE '^## D-' DECISIONS.md | grep -vE '^[0-9]+:## D-[0-9]+: ' | while IFS=: read -r line _; do
  echo "DECISIONS.md:$line: no heading ## D-n: title"
done | grep . && fail=1
ids=$(sed -n 's/^## \(D-[0-9]*\): .*/\1/p' DECISIONS.md)
n=0
for id in $ids; do
  n=$((n + 1))
  [ "$id" = "D-$n" ] || { bad DECISIONS.md "$id where D-$n comes"; break; }
done
known=" ${ids//$'\n'/ } "
while read -r id file; do
  [ -f "$file" ] || { bad DECISIONS.md "$id: Where names $file, which does not exist"; continue; }
  grep -qE "#.*$id:" "$file" || bad "$file" "has no $id comment, which DECISIONS.md names it for"
done < <(awk '/^## D-[0-9]+: / { id = substr($2, 1, length($2) - 1) }
  /^- \*\*Where:\*\* / { n = split($0, f, "`"); for (i = 2; i <= n; i += 2) print id, f[i] }' DECISIONS.md)
while IFS=: read -r file line text; do
  for id in $(grep -oE 'D-[0-9]+:' <<< "${text#*#}" | tr -d :); do
    case "$known" in *" $id "*) ;; *) bad "${file#./}:$line" "$id is not in DECISIONS.md" ;; esac
  done
done < <(grep -rnE --include='*.sh' --include=release --include='*.yml' --include=markers --include=steps --include=probes \
  --exclude-dir=.git --exclude-dir=dist '#.*D-[0-9]+:' . || true)

# Step 1 and its check pin the same Composer (one SHA-256 of 64 hex digits). D-35: for each source
# step 1 adds (apt_source NAME URI SUITE COMPONENT), its check has pinned_source NAME with the
# SHA-256 of NAME's key block in step 1, the same URI and the same component, and no other source.
sources=''
for os in "${oses[@]}"; do
  step=$os/01-packages.sh
  [ -f "$step" ] || continue
  check=${step%.sh}.check.sh
  pin=$(sed -n 's/^COMPOSER_SHA256=//p' "$step")
  if ! [[ $pin =~ ^[0-9a-f]{64}$ ]]; then
    bad "$step" "has no one COMPOSER_SHA256 of 64 hex digits"
  elif ! grep -qF "sha256sum < /usr/local/bin/composer)\" = '$pin  -'" "$check"; then
    bad "$check" "does not check the Composer SHA-256 step 1 pins ($pin)"
  fi
  added=$(awk '$1 == "apt_source" && NF == 5 { print $2, $3, $5 }' "$step")
  [ "$(awk '$1 == "pinned_source" && NF == 6 { print $2 }' "$check" | sort)" = "$(cut -d' ' -f1 <<< "$added" | sort)" ] ||
    bad "$check" "its pinned_source names are not the sources step 1 adds"
  while read -r name uri component; do
    [ -n "$name" ] || continue
    sources+=" $name"
    key=$(awk -v start="cat > /etc/apt/keyrings/$name.asc <<'KEY'" '$0 == "KEY" { k = 0 } k { print } $1 " " $2 " " $3 " " $4 == start { k = 1 }' "$step")
    if [ -z "$key" ]; then bad "$step" "has no key block for the $name source"; continue; fi
    sha=$(sha256sum <<< "$key" | cut -d' ' -f1)
    awk -v n="$name" -v s="$sha" -v u="$uri" -v c="$component" \
      '$1 == "pinned_source" && $2 == n && $3 == s && $4 == u && $6 == c { found = 1 } END { exit !found }' "$check" ||
      bad "$check" "does not pin the $name source as step 1 adds it (key SHA-256 $sha, $uri, $component)"
  done <<< "$added"
done
# D-6: step 7 and its check allow the same origins, one for each source a step 1 adds.
origins=$(sed -nE "s/^ *origin ([a-z0-9-]+ '[^']*')$/\1/p" stack/07-updates.sh)
[ "$origins" = "$(sed -nE "s/^ *origin ([a-z0-9-]+ '[^']*')$/\1/p" stack/07-updates.check.sh)" ] ||
  bad stack/07-updates.check.sh "its origins are not step 7's"
[ "$(cut -d' ' -f1 <<< "$origins" | sort -u)" = "$(tr ' ' '\n' <<< "$sources" | grep . | sort -u)" ] ||
  bad stack/07-updates.sh "its origins are not one for each source step 1 adds"

# CI tests each OS folder in its own entry of the matrix in .github/workflows/ci.yml: one line
# "- os: NAME" for each OS folder, and none for another, so a second OS folder is never left untested.
ci_os=$(sed -n 's/^ *- os: //p' .github/workflows/ci.yml | sort)
[ "$ci_os" = "$(printf '%s\n' "${oses[@]}")" ] ||
  bad .github/workflows/ci.yml "its OS entries (${ci_os//$'\n'/ }) are not the OS folders (${oses[*]}): one - os: line for each"

[ "$fail" -eq 0 ] && echo "layout ok"
exit "$fail"
