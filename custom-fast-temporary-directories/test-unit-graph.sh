#!/usr/bin/env bash
set -euo pipefail

# Checks the unit files this package ships: their syntax and dependency graph,
# the root-filesystem sources of the two binds, and the options each carries.
script_directory=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
package_root=${script_directory}

fixture_root=$(mktemp -d)
cleanup() {
  rm -rf -- "${fixture_root}"
}
trap cleanup EXIT

install -d -m755 \
  "${fixture_root}/etc/systemd/system" \
  "${fixture_root}/usr/lib/systemd/system"
install -Dm644 \
  "${package_root}/tmp.mount" \
  "${fixture_root}/etc/systemd/system/"
install -Dm644 \
  "${package_root}/srv-fasttmp.mount" \
  "${package_root}/var-tmp.mount" \
  "${fixture_root}/usr/lib/systemd/system/"

# --man=no: the Documentation= lines name a man page, and a build container
# carries no man.
systemd-analyze verify --man=no --root="${fixture_root}" \
  srv-fasttmp.mount \
  tmp.mount \
  var-tmp.mount

grep -Fxq 'What=/var/lib/custom-fast-temporary-directories/tmp' \
  "${package_root}/tmp.mount"
grep -Fxq 'What=/var/lib/custom-fast-temporary-directories/var-tmp' \
  "${package_root}/var-tmp.mount"
for unit in tmp.mount var-tmp.mount; do
  grep -Fxq 'Options=bind,nosuid,nodev,relatime' "${package_root}/${unit}"
  # A bind whose source needs the fast partition would bring back the 1.x
  # dependency of basic.target on a second filesystem.
  if grep -Eq 'fasttmp|prepare' "${package_root}/${unit}"; then
    printf 'test-unit-graph: %s still refers to the fast partition\n' "${unit}" >&2
    exit 1
  fi
done

printf 'test-unit-graph: systemd dependency validation passed\n'
