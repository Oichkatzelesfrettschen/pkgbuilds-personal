#!/usr/bin/env bash
set -euo pipefail

# Checks the units this package still ships and that none of the retired ones
# returned. package() asserts the installed mask of tmp.mount.
script_directory=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
package_root=${script_directory}

fixture_root=$(mktemp -d)
cleanup() {
  rm -rf -- "${fixture_root}"
}
trap cleanup EXIT

install -d -m755 "${fixture_root}/usr/lib/systemd/system"
install -Dm644 \
  "${package_root}/srv-fasttmp.mount" \
  "${fixture_root}/usr/lib/systemd/system/"

systemd-analyze verify --root="${fixture_root}" srv-fasttmp.mount

# No unit of this package may bind over /tmp or /var/tmp again.
if grep -Elq '^Where=/(var/)?tmp$' "${package_root}"/*.mount; then
  printf 'test-unit-graph: a mount unit still targets /tmp or /var/tmp\n' >&2
  exit 1
fi
for retired in var-tmp.mount tmp.mount \
    custom-fast-temporary-directories-prepare.service; do
  if [[ -e ${package_root}/${retired} ]]; then
    printf 'test-unit-graph: retired unit is still a source: %s\n' "${retired}" >&2
    exit 1
  fi
done

printf 'test-unit-graph: unit validation passed\n'
