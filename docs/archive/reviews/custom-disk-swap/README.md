# Review record: custom-disk-swap 1.0.0 and custom-cachyos-system-tuning 1.14.0

Three local readers read commit b99c399 on 2026-12-31: Andorra Code (fix first), Iceman (fix first), Nemotron Lightning (proceed). Each finding was
checked against the files.

| Finding | Reader | Disposition |
|---|---|---|
| The unit test passes when a service makes its file on another path | Andorra, Iceman | fixed: the `ExecStart`, `Requires` and `After` lines and the default path are checked; 13 of 13 planted faults fail the test |
| The package move has no test in the repository | Andorra, Iceman | fixed: `test-split-transaction.sh`; passes with `custom-fast-temporary-directories` 1.1.0 and 2.0.0 |
| `SYSTEM.md` names the old owner in three rows | Andorra, Iceman | fixed |
| `SYSTEM.md` gives 64 GiB in a table captured at 48 GiB | Andorra | fixed: both values with the date of the change |
| The migration section reads as if it described this move | Iceman | fixed: a section of its own for 1.14.0 |
| `systemd-oomd` keeps the removed limit until the next boot | Iceman | fixed: `post_remove` restarts a running daemon |
| The oomd limit shrinks with an absent tier | Andorra | documented in the README with the three figures |
| `README.md` points at a missing `docs/SYSTEM.md` | Andorra, Neon | fixed here and in the root `README.md`; a first refutation of it was wrong. `AGENTS.md` names the same path and waits for the owner |
| The new comment on zswap slots changes a rationale | Iceman | kept: 15.7 GiB at 4.2 to 4.8 holds 66 to 75 GiB, and the slots are 80 GiB since 2026-11-29 |
| The upgrade needs handling for `99-swap-reclaim.conf` as well | Iceman | refuted by the transaction test: its bytes are unchanged, so pacman writes no `.pacnew`, and an edited file survives |

## Neon high on commit 96a62ea (fix first)

| Finding | Disposition |
|---|---|
| A second or empty assignment, or a key in another section, passes the unit test | fixed: each key is read from its section and must stand there once; 21 of 21 planted faults fail |
| The transaction test never runs the scriptlet's function, nor edits the zram file | fixed: both, with checks for the three former paths and `.pacsave` |
| The transaction test skips dependencies | documented in its header; the dependency on the mount is a line of the `PKGBUILD` |
| Answering yes to the conflict question removes the tuning package | documented in the README |
| Stale owners and shares of 64 GiB in `SYSTEM.md` | fixed |
| A symbolic link as `.pacnew` would be adopted | fixed |
| `ensure-swapfile` started by hand has no mount check | kept: its two callers check, and the script is no command for users |
| `cachyos-settings` 1:1.5.0 adds an `xswap` tier on a kernel that offers it | confirmed from `xswap-generator`; masked |
| A missing 980 PRO delays the boot by up to 90 s | outside this change: the mount belongs to `custom-fast-temporary-directories` |
| The oomd victim floor falls to 0.8 GiB with the spill tier alone | documented with the limit in the README |

## Mistral 5 Flash on the merge e778989 (proceed)

| Finding | Disposition |
|---|---|
| The oomd swap limit may act on swap alone | refuted by oomd.conf(5): both fractions have to exceed it |
| The user generator of `cachyos-settings` may have no effect | refuted: `oomctl` lists its slices. It overrides the 70% of `bounded-workload.slice` with 80%; fixed by a drop-in in 1.14.1 |
| File refaults are 14 times the anonymous ones since boot | open: the falsifier of swappiness 150 needs a build window; 94% of swap-ins come from RAM, so its second half fails |
| The clamp of `min_free_kbytes` is not checked against the kernel source | open |

Hosted CI did not start: the account was locked for billing. Its steps ran locally on the final commit: scrub check, shellcheck at error severity,
`.SRCINFO` checks and both builds with their tests. The owner ruled to merge without it (2026-12-31). The hosted Codex round was not requested.

Not run: the installation on the host, and a boot with it.
