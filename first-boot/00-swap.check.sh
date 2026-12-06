# eeploi's swap file is on (swapon --show lists it), root:root and 0600, in fstab, and
# vm.swappiness is 10, in its file and in effect.
grep -qx /eeploi-swap < <(swapon --show=NAME --noheadings) || { echo '/eeploi-swap is no swap in use'; exit 1; }
[ "$(stat -c '%U:%G %a' /eeploi-swap)" = 'root:root 600' ]
grep -qE '^/eeploi-swap[[:space:]]+none[[:space:]]+swap[[:space:]]' /etc/fstab || { echo '/eeploi-swap is not in fstab'; exit 1; }
grep -qx 'vm.swappiness = 10' /etc/sysctl.d/60-eeploi-swap.conf
[ "$(cat /proc/sys/vm/swappiness)" = 10 ] || { echo 'vm.swappiness is not 10'; exit 1; }
