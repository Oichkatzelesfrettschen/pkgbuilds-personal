#!/bin/sh
# Drives eirikr-fast-cache-homes and its user tmpfiles lines in a temporary
# home: the shipped file matches the table and sits outside user-tmpfiles.d,
# an L line over a real directory leaves it, pairs lists only real
# directories and owned source entries and refuses a tab in a path, check
# fails until each home path links to a sound target, ready refuses a cache
# root or user directory of the wrong owner, mode or type, and prepare skips
# system accounts and refuses a symbolic link in place of a user directory.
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
uid=$(id -u)
tab=$(printf '\t')

# The shipped file is the helper's output for the real root.
FAST_CACHE_ROOT=/srv/fasttmp/cache sh "$helper" tmpfiles >"$t/expected"
grep -v '^#' "$src/eirikr-fast-cache-homes.user-tmpfiles" >"$t/shipped"
cmp -s "$t/expected" "$t/shipped" || fail "user-tmpfiles file differs from the helper table"

unit=$src/eirikr-fast-cache-homes.service
grep -qx 'ExecStart=/usr/bin/systemd-tmpfiles --user --create /usr/share/eirikr-fast-cache-homes/user-tmpfiles.conf' "$unit" ||
    fail "user unit does not apply the private tmpfiles path"
if grep -q '^ExecStart=.*user-tmpfiles\.d' "$unit"; then fail "user unit applies a user-tmpfiles.d file"; fi
grep -qx 'ExecStart=/usr/bin/eirikr-fast-cache-homes prepare %i' "$src/eirikr-fast-cache-homes-prepare@.service" ||
    fail "prepare unit does not run the helper"
[ "$(grep -m 1 '^ExecStart=' "$unit")" = 'ExecStart=/usr/bin/eirikr-fast-cache-homes ready' ] ||
    fail "user unit does not run ready before the tmpfiles step"

mkdir -p "$t/home/.cache/paru" "$t/cache" "$t/old"
chmod 755 "$t/cache"
echo kept >"$t/home/.cache/paru/f"
echo src >"$t/old/pkg.tar.gz"
# The cache root belongs to the caller here and to root on a host.
export HOME="$t/home" FAST_CACHE_ROOT="$t/cache" FAST_CACHE_OLD_SRCDEST="$t/old" FAST_CACHE_ROOT_UID="$uid"

sh "$helper" tmpfiles >"$t/u.conf"
systemd-tmpfiles --user --create "$t/u.conf" || fail "systemd-tmpfiles exit $?"
[ -d "$t/home/.cache/paru" ] && [ ! -L "$t/home/.cache/paru" ] || fail "L replaced a real directory"
[ "$(cat "$t/home/.cache/paru/f")" = kept ] || fail "real directory content changed"
[ "$(readlink "$t/home/.cache/pip")" = "$t/cache/$user/pip" ] || fail "absent pip path not linked"
[ "$(readlink "$t/home/.cargo/registry")" = "$t/cache/$user/cargo-registry" ] || fail "cargo registry not linked"
[ -d "$t/cache/$user/paru" ] || fail "paru target not created"
[ -d "$t/cache/$user/makepkg-sources" ] || fail "makepkg-sources not created"

sh "$helper" pairs >"$t/pairs"
expected_pairs="$t/home/.cache/paru${tab}$t/cache/$user/paru${tab}link
$t/old${tab}$t/cache/$user/makepkg-sources${tab}entries"
[ "$(cat "$t/pairs")" = "$expected_pairs" ] || fail "pairs: $(cat "$t/pairs")"

rc=0
HOME="$t/ho${tab}me" sh "$helper" pairs >"$t/pairs.out" 2>/dev/null || rc=$?
[ "$rc" -eq 2 ] || fail "pairs accepted a tab in HOME (exit $rc)"
[ ! -s "$t/pairs.out" ] || fail "pairs printed rows for a tab in HOME"

if sh "$helper" check 2>"$t/check.err"; then fail "check passed with paru unlinked"; fi
grep -q "not linked: $t/home/.cache/paru" "$t/check.err" || fail "check did not name paru"

# The post-boot move: the target replaces the empty directory, the home path links to it.
rmdir "$t/cache/$user/paru"
mv "$t/home/.cache/paru" "$t/cache/$user/paru"
ln -s "$t/cache/$user/paru" "$t/home/.cache/paru"
sh "$helper" check || fail "check failed after the move"
[ "$(cat "$t/home/.cache/paru/f")" = kept ] || fail "content lost through the link"
[ -z "$(sh "$helper" pairs | grep link || true)" ] || fail "pairs still lists a linked cache"

# Each damaged target below is repaired before the next case.
pip=$t/cache/$user/pip
expect_check_fails() {
    if sh "$helper" check 2>"$t/check.err"; then fail "check passed with $1"; fi
    grep -q "$2" "$t/check.err" || fail "check message for $1: $(cat "$t/check.err")"
}
rmdir "$pip"
expect_check_fails "a dangling link" "target is not a real directory: $pip"
echo x >"$pip"
expect_check_fails "a link to a regular file" "target is not a real directory: $pip"
rm -f "$pip"
mkdir "$t/other"
ln -s "$t/other" "$pip"
expect_check_fails "a target that is a symbolic link" "target is not a real directory: $pip"
rm -f "$pip"
mkdir "$pip"
chmod 755 "$t/cache/$user"
expect_check_fails "a 0755 user directory" "bad cache directory: $t/cache/$user"
chmod 700 "$t/cache/$user"
sh "$helper" check || fail "check failed after the repairs"

ln -sfn "$t/elsewhere" "$t/home/.cache/pip"
expect_check_fails "pip linked elsewhere" "not linked: $t/home/.cache/pip"

# ready, and pairs and check through it: the cache root is a real 0755
# directory of its owner and the user directory a real 0700 directory.
sh "$helper" ready || fail "ready failed on a prepared root"
expect_ready_fails() {
    if sh "$helper" ready 2>"$t/ready.err"; then fail "ready passed with $1"; fi
    grep -q "$2" "$t/ready.err" || fail "ready message for $1: $(cat "$t/ready.err")"
}
chmod 1777 "$t/cache"
expect_ready_fails "a world-writable cache root" "bad cache root: $t/cache"
if sh "$helper" pairs >"$t/pairs.out" 2>/dev/null; then fail "pairs passed with a world-writable cache root"; fi
[ ! -s "$t/pairs.out" ] || fail "pairs printed rows with a world-writable cache root"
expect_check_fails "a world-writable cache root" "bad cache root: $t/cache"
chmod 755 "$t/cache"
if FAST_CACHE_ROOT_UID=$((uid + 1)) sh "$helper" ready 2>"$t/ready.err"; then
    fail "ready passed with a cache root of another owner"
fi
grep -q "bad cache root: $t/cache" "$t/ready.err" || fail "ready message for another owner: $(cat "$t/ready.err")"
chmod 777 "$t/cache/$user"
expect_ready_fails "a world-writable user directory" "bad cache directory: $t/cache/$user"
chmod 700 "$t/cache/$user"
mv "$t/cache/$user" "$t/cache/$user.real"
ln -s "$t/cache/$user.real" "$t/cache/$user"
expect_ready_fails "a user directory that is a symbolic link" "bad cache directory: $t/cache/$user"
rm -f "$t/cache/$user"
mv "$t/cache/$user.real" "$t/cache/$user"
sh "$helper" ready || fail "ready failed after the repairs"

if sh "$helper" bogus 2>/dev/null; then fail "unknown command accepted"; fi

# prepare: system accounts skip, and a user path that is a symbolic link is
# refused untouched. The cache root is owned by the caller, so no root is
# needed.
printf 'UID_MIN 1000\n' >"$t/login.defs"
export FAST_CACHE_LOGIN_DEFS="$t/login.defs"
for system_uid in 999 65534; do
    out=$(sh "$helper" prepare "$system_uid") || fail "prepare failed for uid $system_uid"
    case $out in skip*) ;; *) fail "prepare printed no skip for uid $system_uid: $out" ;; esac
done
printf 'UID_MIN 0\n' >"$t/login.defs"
[ "$uid" -ne 65534 ] || fail "test cannot run as uid 65534"
mkdir -m 0755 "$t/prep"
ln -s "$t/other" "$t/prep/$user"
if FAST_CACHE_ROOT="$t/prep" sh "$helper" prepare "$uid" 2>"$t/prep.err"; then fail "prepare accepted a symbolic link"; fi
grep -q "$t/prep/$user is a symbolic link" "$t/prep.err" || fail "prepare message: $(cat "$t/prep.err")"
[ -L "$t/prep/$user" ] && [ "$(readlink "$t/prep/$user")" = "$t/other" ] || fail "prepare changed the symbolic link"
rm -f "$t/prep/$user"
FAST_CACHE_ROOT="$t/prep" sh "$helper" prepare "$uid" || fail "prepare failed on a clean root"
[ -d "$t/prep/$user" ] && [ ! -L "$t/prep/$user" ] || fail "prepare made no directory"
[ "$(stat -c %a "$t/prep/$user")" = 700 ] || fail "prepare directory is not 0700"
FAST_CACHE_ROOT="$t/prep" sh "$helper" prepare "$uid" || fail "prepare is not repeatable"
# An absent root is made by mkdir as a 0755 directory of the caller; a link at
# the root path is refused, and its target keeps its owner and mode.
FAST_CACHE_ROOT="$t/fresh" sh "$helper" prepare "$uid" || fail "prepare failed on an absent root"
[ "$(stat -c %a "$t/fresh")" = 755 ] && [ -d "$t/fresh/$user" ] || fail "prepare made no 0755 root and user directory"
mkdir -m 0700 "$t/victim"
ln -s "$t/victim" "$t/linked-root"
if FAST_CACHE_ROOT="$t/linked-root" sh "$helper" prepare "$uid" 2>"$t/prep.err"; then fail "prepare accepted a linked root"; fi
grep -q "$t/linked-root is not a real directory" "$t/prep.err" || fail "prepare message: $(cat "$t/prep.err")"
[ "$(stat -c %a "$t/victim")" = 700 ] && [ -z "$(ls -A "$t/victim")" ] || fail "prepare changed the target of a linked root"
echo "test-cache-homes: PASS"
