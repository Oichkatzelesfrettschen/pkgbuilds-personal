#!/bin/bash
# usage: test-split-transaction.sh TMP_PKG OLD_TUNING_PKG NEW_TUNING_PKG SWAP_PKG
# Moves the swap policy between packages in a private pacman root and checks that
# either half alone is refused, that every file changes its owner, and that an
# edited file under /etc survives. Runs unprivileged under fakeroot; the
# scriptlets stay off, so the host is untouched. Not part of check(): it needs
# four built packages.
set -euo pipefail
[[ $# -eq 4 ]] || { sed -n '2,8p' "$0"; exit 64; }
tmp_pkg=$1 old=$2 new=$3 swap=$4
work=$(mktemp -d); trap 'rm -rf -- "$work"' EXIT
fail() { printf 'test-split-transaction: %s\n' "$1" >&2; exit 1; }
mkdir -p "$work"/{root/var/lib/pacman,cache,hooks}
printf '[options]\nArchitecture = auto\nSigLevel = Never\nLocalFileSigLevel = Never\n' >"$work/conf"
base=(fakeroot pacman --root "$work/root" --dbpath "$work/root/var/lib/pacman" --config "$work/conf")
put=("${base[@]}" --cachedir "$work/cache" --hookdir "$work/hooks" --logfile "$work/log"
  --disable-sandbox --noconfirm --noscriptlet)
"${put[@]}" -Udd "$tmp_pkg" "$old" >/dev/null

if out=$("${put[@]}" -Udd "$swap" 2>&1); then fail "the swap half went in alone"; fi
[[ $out == *'in conflict (custom-cachyos-system-tuning<1.14.0)'* ]] || fail "refused for another reason: $out"
if out=$("${put[@]}" -U "$new" 2>&1); then fail "the tuning half went in alone"; fi
[[ $out == *"'custom-disk-swap' required by custom-cachyos-system-tuning"* ]] || fail "refused for another reason: $out"

# The two /etc files reach the new owner without a .pacnew when nobody edited them,
# apart from zram-generator.conf, whose comment changed (the scriptlet adopts it).
cp -a "$work/root" "$work/plain"
sed "s#$work/root#$work/plain#g" "$work/conf" >"$work/conf2"
fakeroot pacman --root "$work/plain" --dbpath "$work/plain/var/lib/pacman" --config "$work/conf2" \
  --cachedir "$work/cache" --hookdir "$work/hooks" --logfile "$work/log" --disable-sandbox \
  --noconfirm --noscriptlet -Udd "$swap" "$new" >/dev/null 2>&1 || fail "the unedited move was refused"
[[ -f $work/plain/etc/systemd/zram-generator.conf ]] || fail "zram-generator.conf is gone, so zram would return"
left=$(cd "$work/plain/etc" && find . -name '*.pac*' | sort | tr '\n' ' ')
[[ $left == './systemd/zram-generator.conf.pacnew ' ]] || fail "unexpected leftovers: $left"

printf '# local edit\n' >>"$work/root/etc/sysctl.d/99-swap-reclaim.conf"
"${put[@]}" -Udd "$swap" "$new" >/dev/null 2>&1 || fail "both halves together were refused"
for f in etc/sysctl.d/99-swap-reclaim.conf etc/systemd/zram-generator.conf \
  usr/lib/systemd/system/{custom-fast-swapfile.service,custom-data-swapfile.service} \
  usr/lib/systemd/system/{srv-fasttmp-swapfile.swap,srv-data-swapfile.swap} \
  usr/lib/systemd/system/swap.target.wants/{srv-fasttmp-swapfile.swap,srv-data-swapfile.swap} \
  usr/lib/systemd/system/-.slice.d/10-managed-oom-swap.conf; do
  [[ $("${base[@]}" -Qqo "$work/root/$f") == custom-disk-swap ]] || fail "$f has another owner"
done
grep -Fxq '# local edit' "$work/root/etc/sysctl.d/99-swap-reclaim.conf" || fail "a local edit was lost"
[[ ! -e $work/root/usr/lib/tmpfiles.d/custom-cachyos-system-tuning-zswap.conf ]] || fail "two zswap files"
whole=$("${base[@]}" -Qkk custom-disk-swap custom-cachyos-system-tuning 2>&1 | grep -c ' 0 altered files') || true
[[ $whole == 2 ]] || fail "a package misses files"
printf 'test-split-transaction: all checks passed\n'
