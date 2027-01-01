# custom-fast-temporary-directories

From 2.0.0 this package backs `/tmp` and `/var/tmp` with two directories of
the root filesystem and keeps the fast partition for swap. The
ext4 filesystem with UUID `f80f3ba8-49f9-46ae-9101-c8638f017a64` still mounts
at `/srv/fasttmp` through `srv-fasttmp.mount`, started at boot by a link in
`local-fs.target.wants`; the swap file of custom-disk-swap lives there.

The package name dates from 1.x, when both directories were bound from that
partition. It is kept so that `pacman -Syu` upgrades in place and the packages
that depend on `srv-fasttmp.mount` (custom-disk-swap) keep their dependency.

## Layout

| Path | Bind source | Lifetime |
|------|-------------|----------|
| `/tmp` | `/var/lib/custom-fast-temporary-directories/tmp` | emptied at boot, entries aged after two days |
| `/var/tmp` | `/var/lib/custom-fast-temporary-directories/var-tmp` | survives reboot, entries aged after two days |
| `/srv/fasttmp` | fast partition | swap file; no temporary directory |

The split preserves the two interfaces defined by `file-hierarchy(7)`. Both
directories are `root:root`, mode `1777`, and the package ships the two source
directories, so they exist before any unit runs. Their parent is mode `0700`,
so the sources are reachable through the binds alone and no path skips the
bind's flags.

- **Why a bind and not the bare directories.** The root filesystem mounts
  `rw,noatime` (measured with `findmnt -no OPTIONS /`). A bind carries its own
  flags: `nosuid,nodev` for a world-writable directory, and `relatime` so that
  the two-day aging rule sees a file that is read and not rewritten. The
  package omits `noexec` because compilers, package tools and test suites
  execute temporary files.
- **No tmpfs.** `/etc/systemd/system/tmp.mount` overrides systemd's own unit,
  which would put a tmpfs on `/tmp` and move a multi-gigabyte working set
  into RAM and swap.
- **One filesystem at boot.** Neither bind needs the fast partition, so
  `basic.target`'s `RequiresMountsFor=/var/tmp` rests on the root filesystem
  alone.
- `/etc/tmpfiles.d/tmp.conf` carries the boot wipe of `/tmp` and the two-day
  aging of both directories.

## Decision record

Owner, 2026-12-31: `/tmp` and `/var/tmp` stay on the fast partition, so the
workstation keeps 1.1.0 installed. 2.0.0 stays here as the alternative that the
decision below describes.

Owner, 2026-12-22: "our root nvme shall have tmp. our fast nvme shall have
swap", with bulk data that is not temporary on the SATA disk. The assignment
gives each disk one role.

Measured the same day with `smartctl -a` (evidence class: measurement):

| Disk | Role from 2.0.0 | Percentage used | Written |
|------|-----------------|-----------------|---------|
| Crucial P3 4 TB, QLC, DRAM-less (root) | system, `/tmp`, `/var/tmp` | 33% | 482 TB |
| Samsung 980 PRO 2 TB, TLC | swap | 7% | 95.2 TB |
| Crucial MX500 1 TB, TLC, SATA | bulk data | 0% (Percent_Lifetime_Remain raw 0) | 1.49 TB |

Cost of the move: the writes of `/tmp` land on the most worn of the three
disks. In the 46 hours before the measurement the kernel counted 1.58 TB
written to the root disk and 304 GB to the fast disk (`/proc/diskstats`), the
latter shared between swap and the two temporary directories.

Falsifier: the root disk's `Percentage Used` rising by more than one point a
month after the move, or `/tmp` filling the root filesystem, returns the
question to the owner. 1.1.0 restores the bind mounts.

## Upgrade from 1.x

1.x bound `/tmp` from `/srv/fasttmp/tmp` and `/var/tmp` from
`/srv/fasttmp/var-tmp` after a preparation service. 2.0.0 replaces the two
mount units, removes the preparation service and the first-install migration
command, and adds the two source directories.

- **Install directly before a planned reboot.** The new sources take effect at
  that boot. (hypothesis: systemd leaves the two active bind mounts in place
  when their unit files are replaced, as it did for the unit replacement of
  the 1.1.0 rename; the cheapest test is `findmnt /tmp` right after the
  upgrade.) Processes that hold files under the old mounts keep them until
  they exit or the host reboots.
- `/srv/fasttmp/tmp` and `/srv/fasttmp/var-tmp` stay, since a removal rule in
  `tmp.conf` would survive a downgrade to 1.x as an edited backup file and
  delete the live source of `/tmp`. After the reboot, copy entries of
  `var-tmp` that must survive to `/var/tmp`, then remove both directories.
- A `tmp.mount` or `tmp.conf` that was edited on the host is kept, and the
  2.0.0 file lands beside it as `.pacnew`. Merge before the reboot; the
  verifier reads the bind sources and the two cleanup rules as they are in
  force.
- `/srv/fasttmp/legacy-shared-root` and the layout marker of the 1.x migration
  stay until an administrator removes them.

## Verification

After the reboot, run:

```sh
custom-fast-temporary-directories-verify
systemctl status srv-fasttmp.mount tmp.mount var-tmp.mount
findmnt -T /tmp
findmnt -T /var/tmp
```

The verifier requires that both directories are binds from the two source
directories on the root filesystem's UUID, with `nosuid`, `nodev` and
`relatime`, distinct inodes and mode `1777`; that the sources' parent is
closed to other users; that the three units are active;
and that the effective cleanup policy holds both rules. Between the upgrade
and the reboot it fails on the live binds from the fast partition, by design.

To test reboot persistence, create uniquely named files in both paths, reboot,
and confirm that the `/tmp` file is absent while the `/var/tmp` file remains.

## Recovery

Both sources live on the root filesystem, so a boot that reaches the root
filesystem has them. To return to the fast partition, build 1.1.0 from this
repository's history, install it and reboot; its preparation service recreates
the two directories on `/srv/fasttmp`. Removing the package without a
replacement selects systemd's tmpfs `/tmp` and the root filesystem's own
`/var/tmp`.
