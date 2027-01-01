# Review record: tool caches on the fast cache root

Pull request 8 in pkgbuilds-personal. The local reviewers read head `295801d`; the fixes landed in `6948146`,
`4af926f`, `2857b5a`, `20bb9fd`, `f2bf1a2`, `e239369` and `093aeff`, and in the pull-request body. Those
commits, `prepare` and `ready` included, postdate the head the three local reviewers read; the Advisor's review
covered them.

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
| F1 | codex serious, hydrogen high, neon 1 | The mode-1777 cache root let one user create another user's cache directory first and receive that user's caches | Fixed in `6948146`: no world-writable directory under the root; `eirikr-fast-cache-homes-prepare@UID.service`, pulled in before each user manager, makes a root-owned 0755 root and a 0700 directory of the user, and refuses a link or another owner's directory. Fixed further in `e239369`: acceptance measured `/srv/fasttmp` itself at mode 1777, so a user could still make the root first; the user unit now runs `ready`, which requires both directories as root made them, before any link is written; `093aeff` runs the same check in `pairs` and `check` |
| F2 | codex serious, hydrogen high, neon 2 | A file in `user-tmpfiles.d` is applied by the user manager's `systemd-tmpfiles-setup.service` without the unit's mount and system-account conditions | Fixed in `6948146`: the file moved to `/usr/share/eirikr-fast-cache-homes/user-tmpfiles.conf`, applied only by the unit, which runs before `basic.target` |
| F3 | codex serious, hydrogen medium, neon 3 | `source-cache.conf` chose the fast directory by existence alone | Fixed in `4af926f`: a real, writable per-user directory on a mounted `/srv/fasttmp`; `093aeff` also requires a root-owned 0755 cache root and a source directory owned by the user |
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

- `sh eirikr-fast-cache-homes/test-cache-homes.sh DIR` and `bash --posix eirikr-fast-cache-homes/test-cache-homes.sh DIR` on
  Ubuntu 26.04 with systemd 259, from the tree of `093aeff`: PASS under both.
- `source-cache.conf` with its paths moved into a scratch directory and the mount test replaced by `true`: a sound
  layout selects the fast directory; a world-writable root, a linked root, a linked source directory and an unwritable
  one each select `/var/cache/makepkg/sources`.
- `systemd-analyze verify` (systemd 259) of the prepare unit as instance `@1000` and of the user unit: the one diagnostic
  about these units is the helper's absence from `/usr/bin` on the verifying host; the other lines are that host's own
  ordering cycles.
- The worker added `Before=shutdown.target` beside `Conflicts=shutdown.target`, as systemd's own tmpfiles setup unit does.

## Advisor

The Advisor reviewed last, on `8104132`, with the dispositions above:

- Blocking: `ready` guarded only the user unit, while `source-cache.conf` and `pairs` also trusted a cache root that
  another user could make first. Fixed in `093aeff`.
- Blocking: the `ready` tests had run only under dash, and one case prefixed an assignment to a function call, which
  POSIX leaves to the shell. Fixed in `093aeff`; the test passes under dash and `bash --posix`, and the Arch CI build
  runs it under bash as `sh`.
- Non-blocking: the `systemd-analyze` wording and the note that the rework postdates the reviewed head, both fixed in
  this record.

A user who makes `/srv/fasttmp/cache` before the prepare unit runs blocks every user's links, moves and fast source
directory until root removes it; the pull-request body lists it as residual risk.

## Hosted round

Codex reviewed `a8e790d` and opened two threads, both answered and resolved:

- P1: `prepare` tested for the cache root and then ran `install -d`, which follows a symbolic link raced into the
  world-writable `/srv/fasttmp` in between and chowns and chmods its target as root. Fixed in `b102f19`: `mkdir` fails
  on any existing entry and never follows the final component; the test adds an absent root and a linked root whose
  target keeps its mode.
- P2: the CI build installed only makedepends and checkdepends, while `check()` imports runtime libraries declared in
  `depends` (tomlkit and pydantic for source-analysis-mcp). Fixed in `2af92a7`.

## Retirement, 2026-12-31

The owner keeps the tool caches and `SRCDEST` on the main disk, so the recipe `eirikr-fast-cache-homes` is removed and
`eirikr-makepkg-source-cache` 1.2.0 names one fixed folder. The last version of the recipe is `b102f19` and its
successors in the history of this repository.

A host that still has the package keeps its links after `pacman -R`. Before `/srv/fasttmp/cache` is removed there, for
each NAME of paru, ccache and pip: if `~/.cache/NAME` is a link, remove the link and move
`/srv/fasttmp/cache/USER/NAME` to its place; if a tool made a real folder there, compare the two and keep what is
wanted of the fast copy first. The same holds for `~/.cargo/registry` and `cargo-registry`. Then move the entries of
`makepkg-sources` to `/var/cache/makepkg/sources` with `mv -n`, which leaves an entry of the same name in place;
compare what stays behind before the old folder goes. An install of 1.0.0, or of an early 1.1.0 build without
`backup=()`, leaves the new configuration as `.pacnew`, to be merged by hand.

| Finding | Reader | Disposition |
|---|---|---|
| Text in the storage memo still named the cache homes as current | agy Helium, Neon | Fixed: withdrawal notes in both decision sections and above the table |
| A comment placed `/tmp` on the fast partition, against 2.0.0 | agy Helium | Fixed: the clause is gone |
| `/var/tmp` does not bind from `/tmp` and survives a reboot | agy Neon | Fixed in `source-cache.conf`; a falsifier stands beside the value |
| The decision record of custom-fast-temporary-directories lacks the ruling of 2026-12-31 | agy Neon | Fixed |
| Early builds without `backup=()` upgrade to a `.pacnew` | agy Neon | Boundary: the one host reads the file as an unmodified backup file; the step is named above |
| Removing the recipe drops its rollback text and leaves links behind | agy Neon | Fixed: the steps above |
| Mode 1777 of the shared folder lets another local user take a name first | agy Neon | Boundary: unchanged by this diff; the workstation has one login user |
| The steps skip a cache whose link a tool replaced by a folder, and a plain `mv` overwrites a newer download | opencode DeepSeek, vibe Mistral | Fixed: both cases are named in the steps |
| The memo recommends `/srv/data` for compiler caches below the ruling | opencode DeepSeek | Fixed: the recommendation is marked as superseded |
| A dated row of the disk table was rewritten | opencode DeepSeek | Fixed: the row of 2026-12-22 reads as before |
| Packages depend on the package, not on the mount unit | opencode DeepSeek | Fixed in the README |
| `mv -n` leaves a twin behind that the removal then deletes | agy Helium, second pass | Fixed: the step says to compare first |
| The change is T3 and had no T3 readers; `srcinfo-check.sh` had not run; no record | Advisor | Done: Neon high, DeepSeek and Mistral read it, the CI commands ran locally, this table |
| - | Andorra on `990f260` | no report: a second run held its sign-in lock; opencode Hy4 flash filled the seat on `5825cb1`, no new finding, proceed |
| - | hosted Codex on `8d10c03` | no finding |
