# custom-disk-swap

Swap policy of the workstation described in
`custom-cachyos-system-tuning/SYSTEM.md`, and nothing else:
where swap lives, how the compressed tier in front of it is set, and when
`systemd-oomd` steps in. Its partner `custom-fast-temporary-directories` holds
`/tmp` and `/var/tmp`. Both were tied together only by a mount that no package
relation named; this package names it.

| Item | Value | File |
|---|---|---|
| Compressed tier | zswap, zstd, 25% of RAM; zram off | `custom-disk-swap-zswap.conf` (tmpfiles.d), `/etc/systemd/zram-generator.conf` |
| First disk tier | 64 GiB on the Samsung 980 PRO, priority 50 | `srv-fasttmp-swapfile.swap` |
| Spill tier | 16 GiB on the Crucial MX500, priority 10 | `srv-data-swapfile.swap` |
| One compressed tier | the `xswap-generator` of cachyos-settings is masked | `/etc/systemd/system-generators/xswap-generator` |
| Reclaim balance | `vm.swappiness` 150, `vm.page-cluster` 0 | `/etc/sysctl.d/99-swap-reclaim.conf` |
| Backstop | `systemd-oomd` at 90% swap used, over the whole cgroup tree | `95-custom-disk-swap.conf`, `-.slice.d/10-managed-oom-swap.conf` |

Each file carries the reason for its value and the observation that would refute
it. The measurements are in `docs/SWAP_POLICY_RESEARCH.md` and
`docs/STORAGE-MEMO.md` of `custom-cachyos-system-tuning`, where the policy lived
through version 1.13.0. The budgets of single workloads (`bounded-build.slice`,
`bounded-workload.slice`) stay there, since they bound memory as well as swap.

## The xswap mask

`cachyos-settings` 1:1.5.0 ships a boot generator that adds an `xswap` tier at
priority 100 once the kernel has `/sys/kernel/mm/xswap`, whatever
`zram-generator.conf` says. That would put a second compressed tier in front of
zswap. Kernel 7.4.0-cachyos lacks it, so the mask changes nothing there. When a
kernel brings it, compare the two tiers and then keep one.

## What it needs from others

- `srv-fasttmp.mount` from `custom-fast-temporary-directories` (1.x and 2.x both
  ship it), hence the dependency.
- `/srv/data` from `/etc/fstab`.

When either mount is absent, the condition `ConditionPathIsMountPoint` skips that
tier: no swap file is created on the root filesystem, and the boot goes on. The
oomd limit is a share of the swap that is there: 72 GiB with both tiers, 57.6 GiB
without the spill tier, 14.4 GiB with the spill tier alone, which is below the
40 GiB that `bounded-build.slice` allows one build. A cgroup becomes a victim above
5% of that swap: 4 GiB with both tiers, 0.8 GiB with the spill tier alone.

## Moving from custom-cachyos-system-tuning 1.13.0

Install both packages in one transaction:

```sh
pacman -U custom-disk-swap-*.pkg.tar.zst custom-cachyos-system-tuning-1.14.0-*.pkg.tar.zst
```

The versioned conflict refuses either half alone; at its question answer no, since
yes removes `custom-cachyos-system-tuning` with all its other settings. A file under `/etc` that was
edited by hand is kept, with the package's text beside it as `.pacnew`. Active swap stays on, and both
swap files keep their size and contents. A changed size reaches an existing file
only through the procedure in `STORAGE-MEMO.md`.

## Check

```sh
sh test-swap-units.sh .
bash test-split-transaction.sh TMP-1.x.pkg TUNING-1.13.0.pkg TUNING-1.14.0.pkg DISK-SWAP.pkg
swapon --show
cat /sys/module/zswap/parameters/{enabled,compressor,max_pool_percent}
```
