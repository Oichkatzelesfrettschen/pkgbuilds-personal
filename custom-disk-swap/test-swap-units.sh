#!/bin/sh
# usage: test-swap-units.sh DIR
# Checks the swap files this package ships: the unit graph, the order of the
# two tiers, the guards that keep a swap file off the root filesystem, and
# ensure-swapfile on a missing, an existing and a foreign file.
set -eu

src=${1:?usage: test-swap-units.sh DIR}
work=$(mktemp -d)
trap 'rm -rf "$work"' 0 HUP INT TERM
fail() { printf 'test-swap-units: %s\n' "$1" >&2; exit 1; }

units=$work/root/usr/lib/systemd/system
install -Dm755 "$src/ensure-swapfile" "$work/root/usr/lib/custom-disk-swap/ensure-swapfile"
for u in custom-fast-swapfile.service custom-data-swapfile.service \
    srv-fasttmp-swapfile.swap srv-data-swapfile.swap; do
    install -Dm644 "$src/$u" "$units/$u"
done
# The two mounts come from custom-fast-temporary-directories and /etc/fstab.
for m in fasttmp data; do
    printf '[Mount]\nWhat=/dev/null\nWhere=/srv/%s\nType=ext4\n' "$m" >"$units/srv-$m.mount"
done
systemd-analyze verify --man=no --root="$work/root" \
    srv-fasttmp-swapfile.swap srv-data-swapfile.swap

for m in fasttmp data; do
    case $m in fasttmp) s=custom-fast-swapfile.service ;; data) s=custom-data-swapfile.service ;; esac
    for u in "$s" "srv-$m-swapfile.swap"; do
        grep -Fxq "ConditionPathIsMountPoint=/srv/$m" "$src/$u" ||
            fail "$u can act on the root filesystem when /srv/$m is not mounted"
    done
    # ensure-swapfile without arguments makes /srv/fasttmp/swapfile.
    case $m in
        fasttmp) want='ExecStart=/usr/lib/custom-disk-swap/ensure-swapfile' ;;
        data) want='ExecStart=/usr/lib/custom-disk-swap/ensure-swapfile /srv/data/swapfile 16G swap-mx500' ;;
    esac
    grep -Fxq "$want" "$src/$s" || fail "$s makes another file than $m/swapfile"
    for key in Requires After; do
        grep -Fxq "$key=$s" "$src/srv-$m-swapfile.swap" || fail "srv-$m-swapfile.swap: $key=$s missing"
    done
    grep -Fxq "What=/srv/$m/swapfile" "$src/srv-$m-swapfile.swap" || fail "$m: wrong file"
done
grep -Fq 'swapfile=${1:-/srv/fasttmp/swapfile}' "$src/ensure-swapfile" || fail "ensure-swapfile: other default path"
fast=$(sed -n 's/^Priority=//p' "$src/srv-fasttmp-swapfile.swap")
data=$(sed -n 's/^Priority=//p' "$src/srv-data-swapfile.swap")
[ "$fast" -gt "$data" ] || fail "the spill tier would fill before the fast tier"
if grep -Eq '^[[:space:]]*\[zram' "$src/zram-generator.conf"; then
    fail "zram and zswap would both be active"
fi

f=$work/swapfile
sh "$src/ensure-swapfile" "$f" 1M label-a
[ "$(blkid -p -o value -s TYPE "$f")" = swap ] || fail "no swap area created"
[ "$(stat -c %a "$f")" = 600 ] || fail "swap file is readable by others"
before=$(sha256sum <"$f")
sh "$src/ensure-swapfile" "$f" 2M label-b
[ "$before" = "$(sha256sum <"$f")" ] || fail "an existing swap area was changed"
printf 'data\n' >"$work/other"
if sh "$src/ensure-swapfile" "$work/other" 1M label-c 2>/dev/null; then
    fail "a file that is no swap area was accepted"
fi
[ "$(cat "$work/other")" = data ] || fail "a foreign file was overwritten"
printf 'test-swap-units: all checks passed\n'
