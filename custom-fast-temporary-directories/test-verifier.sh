#!/usr/bin/env bash
set -euo pipefail

script_directory=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
fixture_root=$(mktemp -d)
cleanup() {
  rm -rf -- "${fixture_root}"
}
trap cleanup EXIT

stub_directory=${fixture_root}/bin
mkdir -p -- "${stub_directory}"

# VERIFY_LAYOUT: root is the 2.x layout after the reboot, fast the 1.x bind
# mounts that stay live between the upgrade and the reboot, tmpfs systemd's own
# tmp.mount. VERIFY_OPTIONS overrides the mount options of both directories.
cat >"${stub_directory}/findmnt" <<'EOF'
#!/usr/bin/env bash
fast=f80f3ba8-49f9-46ae-9101-c8638f017a64
root=11111111-2222-3333-4444-555555555555
layout=${VERIFY_LAYOUT:-root}
case "$*" in
  '-no UUID -T /srv/fasttmp') printf '%s\n' "${fast}" ;;
  '-no UUID /') printf '%s\n' "${root}" ;;
  '-no UUID -T /tmp')
    case ${layout} in root) printf '%s\n' "${root}" ;; fast) printf '%s\n' "${fast}" ;; *) printf '\n' ;; esac ;;
  '-no UUID -T /var/tmp')
    if [[ ${layout} == fast ]]; then printf '%s\n' "${fast}"; else printf '%s\n' "${root}"; fi ;;
  '-no TARGET -T /tmp') printf '/tmp\n' ;;
  '-no TARGET -T /var/tmp') printf '/var/tmp\n' ;;
  '-no FSROOT -T /tmp')
    case ${layout} in
      root) printf '/var/lib/custom-fast-temporary-directories/tmp\n' ;;
      fast) printf '/tmp\n' ;;
      *) printf '/\n' ;;
    esac ;;
  '-no FSROOT -T /var/tmp')
    if [[ ${layout} == fast ]]; then printf '/var-tmp\n'
    else printf '/var/lib/custom-fast-temporary-directories/var-tmp\n'; fi ;;
  '-no OPTIONS -T /tmp'|'-no OPTIONS -T /var/tmp')
    printf '%s\n' "${VERIFY_OPTIONS:-rw,nosuid,nodev,relatime}" ;;
  *) exit 1 ;;
esac
EOF
cat >"${stub_directory}/stat" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  *'%a %U:%G'*'/var/lib/custom-fast-temporary-directories')
    printf '%s\n' "${VERIFY_SOURCE_PARENT:-700 root:root}" ;;
  *'%a %U:%G'*'/var/tmp') printf '%s\n' '1777 root:root' ;;
  *'%a %U:%G'*'/tmp') printf '%s\n' '1777 root:root' ;;
  *'%D:%i'*'/var/tmp') printf '%s\n' '1:11' ;;
  *'%D:%i'*'/tmp') printf '%s\n' '1:10' ;;
  *) exit 1 ;;
esac
EOF
cat >"${stub_directory}/systemctl" <<'EOF'
#!/usr/bin/env bash
if [[ ${VERIFY_INACTIVE_UNIT:-} != '' && $* == *"${VERIFY_INACTIVE_UNIT}"* ]]; then
  exit 3
fi
exit 0
EOF
cat >"${stub_directory}/systemd-tmpfiles" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' \
  'D! /tmp 1777 root root -' \
  'q  /var/tmp 1777 root root 2d'
EOF
chmod 0755 "${stub_directory}"/*

run_verifier() {
  PATH="${stub_directory}:${PATH}" \
    bash "${script_directory}/custom-fast-temporary-directories-verify"
}

# expect_failure NAME COUNT LINE...: the verifier fails with COUNT checks and
# prints every LINE.
expect_failure() {
  local name=$1
  local count=$2
  shift 2
  local output=${fixture_root}/${name}-output

  if run_verifier >"${output}" 2>&1; then
    printf 'test-verifier: %s fixture incorrectly passed\n' "${name}" >&2
    exit 1
  fi
  local line
  for line in "$@"; do
    if ! grep -Fq -- "${line}" "${output}"; then
      printf 'test-verifier: %s fixture lacks: %s\n' "${name}" "${line}" >&2
      cat "${output}" >&2
      exit 1
    fi
  done
  grep -Fxq "verify: ${count} checks failed" "${output}" || {
    printf 'test-verifier: %s fixture has another failure count\n' "${name}" >&2
    cat "${output}" >&2
    exit 1
  }
}

# Known-bad: the 1.x bind mounts from the fast partition are still live.
VERIFY_LAYOUT=fast expect_failure fast 4 \
  'FAIL: /tmp UUID: expected 11111111-2222-3333-4444-555555555555, got f80f3ba8-49f9-46ae-9101-c8638f017a64' \
  'FAIL: /tmp filesystem root: expected /var/lib/custom-fast-temporary-directories/tmp, got /tmp' \
  'FAIL: /var/tmp UUID' \
  'FAIL: /var/tmp filesystem root'

# Known-bad: systemd's tmpfs covers /tmp.
VERIFY_LAYOUT=tmpfs expect_failure tmpfs 2 \
  'FAIL: /tmp UUID: expected 11111111-2222-3333-4444-555555555555, got ' \
  'FAIL: /tmp filesystem root: expected /var/lib/custom-fast-temporary-directories/tmp, got /'

# Known-bad: the binds carry the root filesystem's own options.
VERIFY_OPTIONS=rw,noatime expect_failure options 6 \
  'FAIL: /tmp lacks nosuid: rw,noatime' \
  'FAIL: /tmp lacks nodev: rw,noatime' \
  'FAIL: /tmp lacks relatime: rw,noatime' \
  'FAIL: /var/tmp lacks nosuid: rw,noatime'

# Known-bad: one unit is inactive while the mount table reads as expected.
VERIFY_INACTIVE_UNIT=var-tmp.mount expect_failure unit 1 \
  'FAIL: unit is inactive: var-tmp.mount'

# Known-bad: the source directories are reachable beside the binds.
VERIFY_SOURCE_PARENT='755 root:root' expect_failure parent 1 \
  'FAIL: bind source parent mode and owner: expected 700 root:root, got 755 root:root'

# Known-good: both binds from the root filesystem with the three options.
run_verifier >"${fixture_root}/success-output"
grep -Fq 'verify: all checks passed' "${fixture_root}/success-output"

printf 'test-verifier: known-good and five known-bad fixtures passed\n'
