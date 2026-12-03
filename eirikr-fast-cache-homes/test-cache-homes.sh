#!/bin/sh
# Drives eirikr-fast-cache-homes and its user-tmpfiles lines in a temporary
# home: the shipped file matches the table, an L line over a real directory
# leaves it and exits 0, pairs lists only real directories and owned source
# entries, and check fails until each home path links to its target.
# usage: sh test-cache-homes.sh SRCDIR
# The temporary home lives under SRCDIR, which makepkg removes with the build.
set -eu

src=$1
helper=$src/eirikr-fast-cache-homes
t=$(mktemp -d "$src/check.XXXXXX")
fail() {
    printf 'test-cache-homes: FAIL %s\n' "$*" >&2
    exit 1
}
user=$(id -un)

# The shipped file is the helper's output for the real root.
FAST_CACHE_ROOT=/srv/fasttmp/cache sh "$helper" tmpfiles >"$t/expected"
grep -v '^#' "$src/eirikr-fast-cache-homes.user-tmpfiles" >"$t/shipped"
cmp -s "$t/expected" "$t/shipped" || fail "user-tmpfiles file differs from the helper table"

mkdir -p "$t/home/.cache/paru" "$t/cache" "$t/old"
echo kept >"$t/home/.cache/paru/f"
echo src >"$t/old/pkg.tar.gz"
export HOME="$t/home" FAST_CACHE_ROOT="$t/cache" FAST_CACHE_OLD_SRCDEST="$t/old"

sh "$helper" tmpfiles >"$t/u.conf"
systemd-tmpfiles --user --create "$t/u.conf" || fail "systemd-tmpfiles exit $?"
[ -d "$t/home/.cache/paru" ] && [ ! -L "$t/home/.cache/paru" ] || fail "L replaced a real directory"
[ "$(cat "$t/home/.cache/paru/f")" = kept ] || fail "real directory content changed"
[ "$(readlink "$t/home/.cache/pip")" = "$t/cache/$user/pip" ] || fail "absent pip path not linked"
[ "$(readlink "$t/home/.cargo/registry")" = "$t/cache/$user/cargo-registry" ] || fail "cargo registry not linked"
[ -d "$t/cache/$user/paru" ] || fail "paru target not created"

sh "$helper" pairs >"$t/pairs"
tab=$(printf '\t')
expected_pairs="$t/home/.cache/paru${tab}$t/cache/$user/paru${tab}link
$t/old${tab}$t/cache/makepkg-sources${tab}entries"
[ "$(cat "$t/pairs")" = "$expected_pairs" ] || fail "pairs: $(cat "$t/pairs")"

if sh "$helper" check 2>"$t/check.err"; then fail "check passed with paru unlinked"; fi
grep -q "not linked: $t/home/.cache/paru" "$t/check.err" || fail "check did not name paru"

# The post-boot move: the target replaces the empty directory, the home path links to it.
rmdir "$t/cache/$user/paru"
mv "$t/home/.cache/paru" "$t/cache/$user/paru"
ln -s "$t/cache/$user/paru" "$t/home/.cache/paru"
sh "$helper" check || fail "check failed after the move"
[ "$(cat "$t/home/.cache/paru/f")" = kept ] || fail "content lost through the link"
[ -z "$(sh "$helper" pairs | grep link || true)" ] || fail "pairs still lists a linked cache"

# A link to anything else fails check.
ln -sfn "$t/elsewhere" "$t/home/.cache/pip"
if sh "$helper" check 2>/dev/null; then fail "check passed with pip linked elsewhere"; fi

if sh "$helper" bogus 2>/dev/null; then fail "unknown command accepted"; fi
echo "test-cache-homes: PASS"
