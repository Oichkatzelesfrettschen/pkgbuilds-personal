# Review record: tool caches on the fast cache root

Pull request 8 in pkgbuilds-personal. The local reviewers read head `295801d`; the fixes landed in `6948146`,
`4af926f`, `2857b5a`, `20bb9fd`, `f2bf1a2` and `e239369`, and in the pull-request body.

## Change

`eirikr-fast-cache-homes` links the paru, ccache, pip and cargo-registry caches under the home to
`/srv/fasttmp/cache/USER/`, and `eirikr-makepkg-source-cache` points `SRCDEST` at `/srv/fasttmp/cache/USER/makepkg-sources`
when that directory is usable. The uv cache stays on the root filesystem by the owner's decision (2026-12-04 UTC).

## Reviewers

Chosen by the owner for this pull request: codex (gpt-daybreak-blue) and agy (gemini-4-hydrogen-high) as reviewers,
agy (gemini-4-neon-high) as red team, and the Advisor last.

## Findings and dispositions

| Id | Reviewers | Finding | Disposition |
|---|---|---|---|
| F1 | codex serious, hydrogen high, neon 1 | The mode-1777 cache root let one user create another user's cache directory first and receive that user's caches | Fixed in `6948146`: no world-writable directory under the root; `eirikr-fast-cache-homes-prepare@UID.service`, pulled in before each user manager, makes a root-owned 0755 root and a 0700 directory of the user, and refuses a link or another owner's directory. Fixed further in `e239369`: acceptance measured `/srv/fasttmp` itself at mode 1777, so a user could still make the root first; the user unit now runs `ready`, which requires both directories as root made them, before any link is written |
| F2 | codex serious, hydrogen high, neon 2 | A file in `user-tmpfiles.d` is applied by the user manager's `systemd-tmpfiles-setup.service` without the unit's mount and system-account conditions | Fixed in `6948146`: the file moved to `/usr/share/eirikr-fast-cache-homes/user-tmpfiles.conf`, applied only by the unit, which runs before `basic.target` |
| F3 | codex serious, hydrogen medium, neon 3 | `source-cache.conf` chose the fast directory by existence alone | Fixed in `4af926f`: a real, writable per-user directory on a mounted `/srv/fasttmp` |
| F4 | hydrogen medium, neon 4 | `check` accepted a dangling link, a link to a file and another owner's target | Fixed in `6948146`: a real target directory of the user on the cache root's filesystem, under a real 0700 user directory. Boundary: a link whose target differs only by a trailing newline compares equal after command substitution; only the home's owner can write that link |
| F5 | neon 5 | `pairs` printed a tab or newline into its rows, followed a linked old `SRCDEST` and hid `find` errors | Fixed in `6948146`: exit 2 on a tab or newline, `! -L` on the old `SRCDEST`, a `find` error fails the command. Boundary: a regular file at a cache path stays for the owner, and `check` fails the unit until then |
| F6 | codex, neon 6 | The unit raced `default.target` services, and a vendor `.wants` link cannot be disabled | Fixed in `6948146`: `DefaultDependencies=no`, `Before=basic.target`, the link under `basic.target.wants`, and a comment naming `systemctl --global mask` |
| F7 | neon 7 | CI skipped extensionless scripts, installed no dependencies, kept supplementary groups, could collide with a recipe named `pkg`, and used a mutable image tag | Fixed in `2857b5a`; its root-owned source directory failed the tmpfiles check with exit 73 (run 47242924073), fixed in `f2bf1a2` |
| F8 | hydrogen medium, neon 8 | `/etc/makepkg.conf.d/source-cache.conf` was missing from `backup=()` | Fixed in `4af926f` |
| F9 | hydrogen low, neon 8 | Comments that restated code, the cargo rollback command, the uv line of the storage memo, and the body's dates and validation | Fixed in `6948146`, `20bb9fd` and the body |
| F10 | codex | A failed mount left a second cache tree on the root filesystem | Fixed in `6948146`: both units require `/srv/fasttmp` as a mount point and no system tmpfiles line remains |
| F11 | codex, neon (hypotheses) | `ccache -C`, `paru -Sc` or `rm -rf` through a link may remove the link and orphan its target | Not measured; residual risk in the body |
| F12 | neon (hypothesis) | The caches have no size bound but ccache's and share the fast partition with `/tmp` and `/var/tmp` | Residual risk in the body |
| F13 | codex | The post-boot move can race writers | Boundary: the move runs outside this repository, before any session starts |

## Acceptance of the rework

- `sh eirikr-fast-cache-homes/test-cache-homes.sh DIR` on Ubuntu 26.04 with systemd 259 at `e239369`: PASS.
- `systemd-analyze verify` (systemd 259) of the prepare unit as instance `@1000` and of the user unit: the one diagnostic
  is the helper's absence from `/usr/bin` on the verifying host.
- The worker added `Before=shutdown.target` beside `Conflicts=shutdown.target`, as systemd's own tmpfiles setup unit does.

## Advisor

Pending: the Advisor reviews last, with the dispositions above.
