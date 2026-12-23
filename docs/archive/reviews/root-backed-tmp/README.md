# Review record: root-backed /tmp and /var/tmp

Pull request 9 in pkgbuilds-personal. `workspace/review_tier.py` of the workspace reads the change as T3. The
first reader read head `a2f9a32`; its fixes landed in `46b5352`, which the second reader read; the second
reader's fixes landed in the commit that adds this record.

## Change

custom-fast-temporary-directories 2.0.0 keeps `/tmp` and `/var/tmp` as directories of the root filesystem,
masks `tmp.mount`, and leaves `/srv/fasttmp` to swap and the cache homes (owner, 2026-12-22).

## Reviewers

agy (gemini-4-neon-low), then opencode (opencode-go/subq-savant-1.4-free at high) on the resolved head. The
second reader's sandbox refused every command but `pwd` and two git reads, so its verdicts rest on the files;
the session ran the tests and the checksums.

## Findings and dispositions

| Id | Reader | Finding | Disposition |
|---|---|---|---|
| A1 | agy | The verifier's retired-mount check passed on any nonzero `systemctl` exit | Fixed in `46b5352`: the check accepts the word `inactive` alone; `test-verifier.sh` has a failed-probe fixture |
| A2 | agy | `R! /srv/fasttmp/tmp` in `tmp.conf` could delete the live bind source after a downgrade with an edited `tmp.conf` | Fixed in `46b5352`: the rule is removed and the README states the manual removal |
| A3 | agy | `srv-fasttmp.mount` kept the 1.x description | Fixed in `46b5352` |
| S1 | Savant | `check()` calls shellcheck and the recipe declared no `checkdepends`; the CI build job failed on it | Fixed: `checkdepends=('shellcheck')`. The defect predates this change: 1.1.0 carried the same `check()` |
| S2 | Savant | An edited `tmp.conf` is kept across the upgrade, so its rules and the new layout can disagree | Fixed in part: the README states the `.pacnew` merge, and the verifier reads both rules from the effective policy. Refuted in part: 1.x shipped no removal rule, and its `D!` and `q` lines are the ones 2.0.0 keeps, so a downgrade meets the policy 1.x already had |
| S3 | Savant | Nothing in this package starts `srv-fasttmp.mount` once `tmp.mount` no longer requires it | Fixed: a link in `local-fs.target.wants`, with the mask named as its off switch |
| S4 | Savant | The mask under `/etc` is not in `backup=()`, against the guide's rule for files under `/etc` | Boundary, stated in the PKGBUILD: as a backup entry an edited 1.x `tmp.mount` would be kept and the mask would land as `.pacnew`, leaving the bind mount in force |
| S5 | Savant | The removal message says tmpfs returns, which needs `tmp.mount` enabled | Refuted: systemd ships `local-fs.target.wants/tmp.mount` (read on the target host) |
| S6 | Savant | `srv-fasttmp.mount` has no `nofail`, while a comment in custom-cachyos-system-tuning says it has | Boundary: a unit file has no `nofail` option; the `Wants=` link of S3 gives that behavior from 2.0.0. The comment in the other package is left to a change of that package |
| S7 | Savant | `SYSTEM.md` and the storage memo table still place `/tmp` on the fast partition | Boundary: both describe the installed host, which keeps the 1.x mounts until the release is installed and the host reboots. The memo carries the 2026-12-22 decision above its table; `SYSTEM.md` changes with the install |

## Evidence

- `bash test-unit-graph.sh` and `bash test-verifier.sh`: passed on the workstation at the head that adds this record.
- `pacman -Qkk custom-fast-temporary-directories` on the target host: 23 files, 0 altered, so S2 and S4 do not arise there.
- Not run: the install and the reboot, which wait for the owner's approval of that run.
