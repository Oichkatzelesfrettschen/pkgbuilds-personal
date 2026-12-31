#!/bin/bash
# usage: test-split-transaction.sh TMP_PKG OLD_TUNING_PKG NEW_TUNING_PKG SWAP_PKG
# Moves the swap policy between packages in a private pacman root and checks that
# either half alone is refused, that every file changes its owner, and that an
# edited file under /etc survives. pacman skips the dependencies on packages of
# the distribution (-dd), which a private root lacks. Runs unprivileged under fakeroot; the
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
here=$(cd -- "$(dirname -- "$0")" && pwd)
[[ -f $work/plain/etc/systemd/zram-generator.conf ]] || fail "zram-generator.conf is gone, so zram would return"
left=$(cd "$work/plain/etc" && find . -name '*.pac*' | sort | tr '\n' ' ')
[[ $left == './systemd/zram-generator.conf.pacnew ' ]] || fail "unexpected leftovers: $left"
# The scriptlet's own function, on the files the transaction left.
adopt() { sh -c '. "$1"; _adopt_moved_zram_config "$2"' sh "$here/custom-disk-swap.install" "$1/etc/systemd/zram-generator.conf"; }
adopt "$work/plain"
cmp -s "$here/zram-generator.conf" "$work/plain/etc/systemd/zram-generator.conf" || fail "the unedited zram file kept its old text"
[[ ! -e $work/plain/etc/systemd/zram-generator.conf.pacnew ]] || fail "a .pacnew stays beside the adopted file"

for f in sysctl.d/99-swap-reclaim.conf systemd/zram-generator.conf; do printf '# local edit\n' >>"$work/root/etc/$f"; done
"${put[@]}" -Udd "$swap" "$new" >/dev/null 2>&1 || fail "both halves together were refused"
for f in etc/sysctl.d/99-swap-reclaim.conf etc/systemd/zram-generator.conf \
  usr/lib/systemd/system/{custom-fast-swapfile.service,custom-data-swapfile.service} \
  usr/lib/systemd/system/{srv-fasttmp-swapfile.swap,srv-data-swapfile.swap} \
  usr/lib/systemd/system/swap.target.wants/{srv-fasttmp-swapfile.swap,srv-data-swapfile.swap} \
  usr/lib/systemd/system/-.slice.d/10-managed-oom-swap.conf usr/lib/systemd/oomd.conf.d/95-custom-disk-swap.conf \
  usr/lib/tmpfiles.d/custom-disk-swap-zswap.conf usr/lib/custom-disk-swap/ensure-swapfile \
  etc/systemd/system-generators/xswap-generator; do
  [[ $("${base[@]}" -Qqo "$work/root/$f") == custom-disk-swap ]] || fail "$f has another owner"
done
adopt "$work/root"
for f in sysctl.d/99-swap-reclaim.conf systemd/zram-generator.conf; do
  grep -Fxq '# local edit' "$work/root/etc/$f" || fail "the local edit of $f was lost"
done
[[ -z $(find "$work/root" "$work/plain" -name '*.pacsave') ]] || fail "a .pacsave was written"
for f in tmpfiles.d/custom-cachyos-system-tuning-zswap.conf systemd/oomd.conf.d/95-custom-cachyos-system-tuning.conf \
  custom-cachyos-system-tuning/ensure-fast-swapfile; do
  [[ ! -e $work/root/usr/lib/$f ]] || fail "the former $f stays"
done
whole=$("${base[@]}" -Qkk custom-disk-swap custom-cachyos-system-tuning 2>&1 | grep -c ' 0 altered files') || true
[[ $whole == 2 ]] || fail "a package misses files"
printf 'test-split-transaction: all checks passed\n'
