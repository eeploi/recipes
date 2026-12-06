# 0. Swap: eeploi's own swap file, /eeploi-swap, of 2 GB or a tenth of the root disk, whichever is
#    less, read from the disk here; in fstab, and on before the packages install. vm.swappiness 10
#    (/etc/sysctl.d/60-eeploi-swap.conf): swap holds idle pages and spikes, not the working set.
#    A file already on as swap stays as it is (D-32: the image's swap went in step 0 before).
STEP='0. Swap'
SWAP_FILE=/eeploi-swap
if ! awk -v f="$SWAP_FILE" '$1 == f { found = 1 } END { exit !found }' /proc/swaps; then
  swap_mb=$(( $(df -B1M --output=size / | tail -n 1) / 10 ))
  [ "$swap_mb" -le 2048 ] || swap_mb=2048
  # In place, not deleted first: the path stays the same file.
  truncate -s 0 "$SWAP_FILE"
  chmod 600 "$SWAP_FILE"
  fallocate -l "${swap_mb}M" "$SWAP_FILE"
  mkswap "$SWAP_FILE" > /dev/null
  swapon "$SWAP_FILE"
  echo "Swap on: $swap_mb MB in $SWAP_FILE"
fi
chown root:root "$SWAP_FILE"
chmod 600 "$SWAP_FILE"
# A last line without its newline gets one first.
[ ! -s /etc/fstab ] || [ -z "$(tail -c 1 /etc/fstab)" ] || echo >> /etc/fstab
grep -qE "^${SWAP_FILE}[[:space:]]" /etc/fstab || echo "$SWAP_FILE none swap sw 0 0" >> /etc/fstab
echo 'vm.swappiness = 10' > /etc/sysctl.d/60-eeploi-swap.conf
sysctl -q -w vm.swappiness=10
