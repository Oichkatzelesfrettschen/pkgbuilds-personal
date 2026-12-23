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

# VERIFY_LAYOUT=root is the layout after the reboot; any other value is the 1.x
# layout that stays live between the upgrade and the reboot.
cat >"${stub_directory}/findmnt" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  *UUID*) printf '%s\n' f80f3ba8-49f9-46ae-9101-c8638f017a64 ;;
  *TARGET*'/var/tmp')
    if [[ ${VERIFY_LAYOUT:-bind} == root ]]; then printf '/\n'; else printf '/var/tmp\n'; fi ;;
  *TARGET*'/tmp')
    if [[ ${VERIFY_LAYOUT:-bind} == root ]]; then printf '/\n'; else printf '/tmp\n'; fi ;;
  *) exit 1 ;;
esac
EOF
cat >"${stub_directory}/stat" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  *'%a %U:%G'*'/var/tmp') printf '%s\n' '1777 root:root' ;;
  *'%a %U:%G'*'/tmp') printf '%s\n' '1777 root:root' ;;
  *'%D:%i'*'/var/tmp') printf '%s\n' '1:11' ;;
  *'%D:%i'*'/tmp') printf '%s\n' '1:10' ;;
  *) exit 1 ;;
esac
EOF
cat >"${stub_directory}/systemctl" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  'is-enabled tmp.mount')
    printf '%s\n' "${VERIFY_TMP_MOUNT_STATE:-masked}"
    exit 1 ;;
  'is-active --quiet srv-fasttmp.mount') exit 0 ;;
  'is-active tmp.mount'|'is-active var-tmp.mount')
    if [[ ${VERIFY_SYSTEMCTL_BROKEN:-0} == 1 ]]; then exit 1; fi
    if [[ ${VERIFY_LAYOUT:-bind} == root ]]; then
      printf 'inactive\n'; exit 3
    fi
    printf 'active\n'; exit 0 ;;
  *) exit 1 ;;
esac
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

# Known-bad: the 1.x bind mounts are still live, as between upgrade and reboot.
failure_output=${fixture_root}/failure-output
if VERIFY_LAYOUT=bind run_verifier >"${failure_output}" 2>&1; then
  printf 'test-verifier: live bind layout incorrectly passed\n' >&2
  exit 1
fi
grep -Fq 'FAIL: /tmp mount point: expected /, got /tmp' "${failure_output}"
grep -Fq 'FAIL: /var/tmp mount point: expected /, got /var/tmp' "${failure_output}"
grep -Fq 'FAIL: retired mount tmp.mount: expected inactive, got active' "${failure_output}"
grep -Fq 'FAIL: retired mount var-tmp.mount: expected inactive, got active' "${failure_output}"
grep -Fq 'verify: 4 checks failed' "${failure_output}"

# Known-bad: root-backed directories with tmp.mount left unmasked, which lets
# systemd's tmpfs unit cover /tmp at the next boot.
unmasked_output=${fixture_root}/unmasked-output
if VERIFY_LAYOUT=root VERIFY_TMP_MOUNT_STATE=static run_verifier \
     >"${unmasked_output}" 2>&1; then
  printf 'test-verifier: unmasked tmp.mount incorrectly passed\n' >&2
  exit 1
fi
grep -Fq 'FAIL: tmp.mount enablement: expected masked, got static' "${unmasked_output}"
grep -Fq 'verify: 1 checks failed' "${unmasked_output}"

# Known-bad: the state probe of the retired mounts cannot run and prints
# nothing, which must not read as inactive.
broken_output=${fixture_root}/broken-output
if VERIFY_LAYOUT=root VERIFY_SYSTEMCTL_BROKEN=1 run_verifier \
     >"${broken_output}" 2>&1; then
  printf 'test-verifier: failed state probe incorrectly passed\n' >&2
  exit 1
fi
grep -Fq 'FAIL: retired mount tmp.mount: expected inactive, got ' "${broken_output}"
grep -Fq 'verify: 2 checks failed' "${broken_output}"

# Known-good: root-backed directories and a masked tmp.mount.
VERIFY_LAYOUT=root run_verifier >"${fixture_root}/success-output"
grep -Fq 'verify: all checks passed' "${fixture_root}/success-output"

printf 'test-verifier: known-good, live-bind, unmasked and failed-probe fixtures passed\n'
