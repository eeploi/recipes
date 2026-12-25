# The user data runs as root, on Debian 13 only: the release it calls is this one's.
[ "$(id -u)" -eq 0 ] || { echo 'Run as root' >&2; exit 1; }
. /etc/os-release; [ "$ID-$VERSION_ID" = debian-13 ] || { echo "Debian 13 only, found $ID $VERSION_ID" >&2; exit 1; }
