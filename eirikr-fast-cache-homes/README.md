# eirikr-fast-cache-homes

Keeps the build and package caches of the workstation's user on the Samsung 980
PRO fast partition (`/srv/fasttmp`, provided by
custom-fast-temporary-directories) instead of the QLC root, through one
symbolic link per cache under the home directory.

| Cache | Home path | Target |
|---|---|---|
| paru clones and AUR index | `~/.cache/paru` | `/srv/fasttmp/cache/USER/paru` |
| ccache | `~/.cache/ccache` | `/srv/fasttmp/cache/USER/ccache` |
| pip | `~/.cache/pip` | `/srv/fasttmp/cache/USER/pip` |
| cargo registry | `~/.cargo/registry` | `/srv/fasttmp/cache/USER/cargo-registry` |
| makepkg SRCDEST | set by eirikr-makepkg-source-cache 1.1.0 | `/srv/fasttmp/cache/makepkg-sources` |

## Justification

The storage decision of 2026-11-25 and 2026-11-29
(custom-cachyos-system-tuning `docs/STORAGE-MEMO.md`, "Decision") moves these
caches to a persistent `/srv/fasttmp/cache`. The root is a QLC, DRAM-less
drive whose SMART Percentage Used read 33% on 2026-11-29 and which wrote about
567 GB in one day of the SYSTEM.md M6 sample; the 980 reads 7%. `/tmp` binds from the same partition but is
wiped at boot, so the caches live beside it, not in it.

A link per cache replaces a per-tool setting (paru `CloneDir`,
`CCACHE_DIR`, `PIP_CACHE_DIR`, `CARGO_HOME`): cargo has no setting that
moves only its registry, and an environment variable reaches only the
programs started from a shell or session that sets it, while a link holds for
every caller.

The uv cache stays on the home filesystem. Measured on 2026-12-03, 361,507 of
its files (5.06 GiB) had a link count above 1, because uv hardlinks cache
files into each virtual environment. With the cache on another filesystem,
every later install copies those files onto the home filesystem in full, which
raises the root's writes instead of lowering them.

## Mechanism

- `/usr/lib/tmpfiles.d/eirikr-fast-cache-homes.conf` creates the sticky root
  `/srv/fasttmp/cache` and the shared `makepkg-sources` directory.
- `/usr/share/user-tmpfiles.d/eirikr-fast-cache-homes.conf` holds, for each
  cache, a `d` line for the target and a plain `L` line for the home path. A
  plain `L` leaves an existing real directory in place and exits 0, so
  installing the package moves nothing.
- The user unit `eirikr-fast-cache-homes.service`, enabled for every user,
  applies that file at login when `/srv/fasttmp` is mounted, then runs
  `eirikr-fast-cache-homes check`, which fails the unit while any cache is
  still a real directory or links elsewhere.
- `eirikr-fast-cache-homes pairs` prints `SRC<TAB>DST<TAB>MODE` for each cache
  still held as a real directory (`link`) and for the old SRCDEST while it
  holds entries of this user (`entries`). A post-boot move, run while no
  program holds the caches open, copies each `link` source to its target,
  replaces the source with the link and moves each `entries` entry.

## Rollback

For one cache: `trash-put ~/.cache/NAME && mv /srv/fasttmp/cache/USER/NAME
~/.cache/NAME`. Removing the package leaves the links and the targets; the
same two commands per cache restore the old layout.

## Falsifiers

- `systemctl --user status eirikr-fast-cache-homes` reads failed after the
  move: a tool replaced its link with a real directory.
- `/sys/block/nvme0n1/stat` shows the 980 saturated during builds, or build
  wall time with the caches here exceeds the same build on the root by more
  than 5%.

## Check

`check()` runs `test-cache-homes.sh` against a temporary home: the shipped
user-tmpfiles file equals the helper's table, an `L` line over a real
directory leaves it, `pairs` lists only real directories and owned source
entries, and `check` fails until each home path links to its target.
