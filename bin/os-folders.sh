# shellcheck shell=bash
# Sourced by every script that reads an OS folder: the one rule for what an OS folder is.
# An OS folder is a top-level folder named ID-VERSION_ID, as eeploi-helper reads them from the
# server's os-release (ubuntu-26.04; later such as debian-13), each part by the helper's rule, that
# holds a list of steps (steps). A second OS folder needs no change to the scripts.
# bash 3.2 too: bin/release runs on macOS.

os_name='^[a-z0-9][a-z0-9.]{0,15}-[a-z0-9][a-z0-9.]{0,15}$' # ID and VERSION_ID, as the helper's os_target

# os_folders_in: the OS folders among paths read one per line, relative to the repo's top (as
# git ls-tree -r --name-only prints them), one per line, in C order.
os_folders_in() {
  local line name
  while IFS= read -r line; do
    case $line in */*/*) continue ;; */steps) ;; *) continue ;; esac
    name=${line%/steps}
    if [[ $name =~ $os_name ]]; then printf '%s\n' "$name"; fi
  done | LC_ALL=C sort -u
}

# os_folders [DIR]: the OS folders in DIR (default: here), one per line, in C order.
os_folders() {
  local list
  for list in "${1:-.}"/*/steps; do
    if [ -f "$list" ]; then printf '%s\n' "${list#"${1:-.}"/}"; fi
  done | os_folders_in
}

# os_folders_at COMMIT: the OS folders of that commit, one per line, in C order.
os_folders_at() { git ls-tree -r --name-only "$1" | os_folders_in; }

# os_folder: the one OS folder a script works on: RECIPES_OS, which must be one, or else the only
# one there is. Says why not on stderr and returns 1.
os_folder() {
  local all
  all=$(os_folders)
  [ -n "$all" ] || { echo "no OS folder here" >&2; return 1; }
  if [ -n "${RECIPES_OS:-}" ]; then
    grep -qxF -- "$RECIPES_OS" <<< "$all" || { echo "RECIPES_OS is no OS folder: $RECIPES_OS (these are: $(paste -sd ' ' - <<< "$all"))" >&2; return 1; }
    printf '%s\n' "$RECIPES_OS"
  elif [ "$(grep -c . <<< "$all")" -eq 1 ]; then
    printf '%s\n' "$all"
  else
    echo "set RECIPES_OS to one of the OS folders: $(paste -sd ' ' - <<< "$all")" >&2
    return 1
  fi
}
