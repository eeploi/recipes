# The user data runs as root, on Ubuntu 26.04 only: the release it calls is this one's.
[ "$(id -u)" -eq 0 ] || { echo 'Run as root' >&2; exit 1; }
. /etc/os-release; [ "$VERSION_ID" = 26.04 ] || { echo "Ubuntu 26.04 only, found $VERSION_ID" >&2; exit 1; }
