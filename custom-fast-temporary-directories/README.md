# custom-fast-temporary-directories

From 2.0.0 this package keeps `/tmp` and `/var/tmp` as two directories of the
root filesystem and keeps the fast partition for swap and cache homes. The ext4
filesystem with UUID `f80f3ba8-49f9-46ae-9101-c8638f017a64` still mounts at
`/srv/fasttmp` through `srv-fasttmp.mount`, started at boot by a link in
`local-fs.target.wants`; the swap file of
custom-cachyos-system-tuning and the cache homes of eirikr-fast-cache-homes
live there.

The package name dates from 1.x, when both directories were bind mounts from
that partition. It is kept so that `pacman -Syu` upgrades in place and the
packages that depend on `srv-fasttmp.mount` keep their dependency.

## Layout

| Path | Backing | Lifetime |
|------|---------|----------|
| `/tmp` | directory of the root filesystem | emptied at boot, entries aged after two days |
| `/var/tmp` | directory of the root filesystem | survives reboot, entries aged after two days |
| `/srv/fasttmp` | fast partition | swap file and cache homes; no temporary directory |

The split preserves the two interfaces defined by `file-hierarchy(7)`. Both
directories are `root:root`, mode `1777`.

- `/etc/systemd/system/tmp.mount` is a link to `/dev/null`. The mask stops
  systemd's own `tmp.mount`, which would put a tmpfs on `/tmp` and move a
  multi-gigabyte working set into RAM and swap.
- The package ships no `var-tmp.mount`, so `/var/tmp` is the directory of the
  filesystem that holds `/var`, and the boot no longer depends on a second
  filesystem for `basic.target`'s `RequiresMountsFor=/var/tmp`.
- `/etc/tmpfiles.d/tmp.conf` carries the boot wipe of `/tmp` and the two-day
  aging of both directories. Entries that sat in the root filesystem's own
  `/var/tmp` under the former mount reappear at the first boot and age out by
  the same rule.

## Decision record

Owner, 2026-12-22: "our root nvme shall have tmp. our fast nvme shall have
swap", with bulk data that is not temporary on the SATA disk. The assignment
gives each disk one role.

Measured the same day with `smartctl -a` (evidence class: measurement):

| Disk | Role from 2.0.0 | Percentage used | Written |
|------|-----------------|-----------------|---------|
| Crucial P3 4 TB, QLC, DRAM-less (root) | system, `/tmp`, `/var/tmp` | 33% | 482 TB |
| Samsung 980 PRO 2 TB, TLC | swap, cache homes | 7% | 95.2 TB |
| Crucial MX500 1 TB, TLC, SATA | bulk data | 0% (Percent_Lifetime_Remain raw 0) | 1.49 TB |

Cost of the move: the writes of `/tmp` land on the most worn of the three
disks. In the 46 hours before the measurement the kernel counted 1.58 TB
written to the root disk and 304 GB to the fast disk (`/proc/diskstats`), the
latter shared between swap and the two temporary directories.

Falsifier: the root disk's `Percentage Used` rising by more than one point a
month after the move, or `/tmp` filling the root filesystem, returns the
question to the owner. 1.1.0 restores the bind mounts.

## Upgrade from 1.x

1.x mounted `/tmp` from `/srv/fasttmp/tmp` and `/var/tmp` from
`/srv/fasttmp/var-tmp` through `tmp.mount`, `var-tmp.mount` and a preparation
service. The upgrade replaces `tmp.mount` with the mask and removes the other
two units.

- **Install directly before a planned reboot.** The new layout begins at that
  boot. (hypothesis: systemd leaves the two active bind mounts in place when
  their unit files are masked or removed, as it did for the unit replacement
  of the 1.1.0 rename; the cheapest test is `findmnt /tmp` right after the
  upgrade.) Processes that hold files under the old mounts keep them until
  they exit or the host reboots.
- `/srv/fasttmp/tmp` and `/srv/fasttmp/var-tmp` stay, since a removal rule in
  `tmp.conf` would survive a downgrade to 1.x as an edited backup file and
  delete the live source of `/tmp`. After the reboot, copy entries of
  `var-tmp` that must survive to `/var/tmp`, then remove both directories.
- A `/etc/tmpfiles.d/tmp.conf` that was edited on the host is kept, and the
  2.0.0 file lands beside it as `tmp.conf.pacnew`. Merge the two before the
  reboot; the verifier reads the two cleanup rules from the effective policy.
- `/srv/fasttmp/legacy-shared-root` and the layout marker of the 1.x migration
  stay until an administrator removes them.
- The directories `/tmp` and `/var/tmp` of the root filesystem were hidden
  under the bind mounts. The boot wipe empties the first, and the aging rule
  covers the second.

## Verification

After the reboot, run:

```sh
custom-fast-temporary-directories-verify
findmnt -T /tmp
findmnt -T /var/tmp
systemctl is-enabled tmp.mount
```

The verifier requires that both directories sit on the root mount with
distinct inodes and mode `1777`, that `tmp.mount` reads `masked`, that neither
retired mount is active, that `srv-fasttmp.mount` is active, and that the
effective cleanup policy holds both rules. Between the upgrade and the reboot
it fails on the live bind mounts, by design.

To test reboot persistence, create uniquely named files in both paths, reboot,
and confirm that the `/tmp` file is absent while the `/var/tmp` file remains.

## Recovery

Both directories live on the root filesystem, so a boot that reaches the root
filesystem has them. To return to the bind mounts, install 1.1.0 and reboot;
its preparation service recreates the two directories on `/srv/fasttmp`.
Removing the package without a replacement removes the mask, and systemd's
tmpfs `/tmp` returns at the next boot.
