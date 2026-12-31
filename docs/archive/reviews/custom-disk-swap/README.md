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
| `README.md` points at a missing `docs/SYSTEM.md` | Andorra | refuted: the file is at the root of the repository |
| The new comment on zswap slots changes a rationale | Iceman | kept: 15.7 GiB at 4.2 to 4.8 holds 66 to 75 GiB, and the slots are 80 GiB since 2026-11-29 |
| The upgrade needs handling for `99-swap-reclaim.conf` as well | Iceman | refuted by the transaction test: its bytes are unchanged, so pacman writes no `.pacnew`, and an edited file survives |

Not run: the installation on the host, and a boot with it.
