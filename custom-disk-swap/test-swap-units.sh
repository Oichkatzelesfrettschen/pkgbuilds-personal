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

# The value of KEY in SECTION of a unit file; every assignment prints one line, so
# a second one, an empty reset or a key in another section changes the output.
get() {
    awk -v s="[$2]" -v k="$3=" '/^\[/ { on = ($0 == s) } on && index($0, k) == 1 { print "=" substr($0, length(k) + 1) }' "$src/$1"
}
want() {
    [ "$(get "$1" "$2" "$3")" = "=$4" ] || fail "$1: [$2] $3 is not exactly '$4'"
}
for m in fasttmp data; do
    swap=srv-$m-swapfile.swap
    # ensure-swapfile without arguments makes /srv/fasttmp/swapfile.
    case $m in
        fasttmp) s=custom-fast-swapfile.service args='' prio=50 discard=discard ;;
        data) s=custom-data-swapfile.service args=' /srv/data/swapfile 16G swap-mx500' prio=10 discard=discard=once ;;
    esac
    want "$s" Unit ConditionPathIsMountPoint "/srv/$m"
    want "$s" Unit RequiresMountsFor "/srv/$m"
    want "$s" Unit DefaultDependencies no
    want "$s" Unit Before "$swap"
    want "$s" Service Type oneshot
    want "$s" Service RemainAfterExit yes
    want "$s" Service ExecStart "/usr/lib/custom-disk-swap/ensure-swapfile$args"
    want "$swap" Unit ConditionPathIsMountPoint "/srv/$m"
    want "$swap" Unit Requires "$s"
    want "$swap" Unit After "$s"
    want "$swap" Swap What "/srv/$m/swapfile"
    want "$swap" Swap Priority "$prio"
    want "$swap" Swap Options "$discard"
done
[ "$(grep -E '^swapfile=' "$src/ensure-swapfile")" = 'swapfile=${1:-/srv/fasttmp/swapfile}' ] ||
    fail "ensure-swapfile: other default path"
[ "$(awk '$1 == "w!" { print $2, $7 }' "$src/zswap.conf" | sed 's#/sys/module/zswap/parameters/##' | tr '\n' ' ')" = \
    'compressor zstd max_pool_percent 25 shrinker_enabled Y enabled Y ' ] || fail "zswap.conf: other values"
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
