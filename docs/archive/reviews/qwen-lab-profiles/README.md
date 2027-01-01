# Review record: qwen-lab profiles at the setup glob

Pull request 13. The change is at the highest review tier by its size (over 300 lines, most of them the 17 profiles).

## Readers

| Pass | Reader | Head | Verdict |
|---|---|---|---|
| Takeover check | the acting session | `f12326d` | fix first |
| First | agy, `gemini-4-neon-high` | `bdb01c1` | proceed, three low findings |
| Second | opencode, `deepseek-v4.1-flash` | `2c5880f` | proceed, no finding |
| Second | Andorra Code, `qwen4-35b` | `2c5880f` | proceed, four findings |
| Second | vibe, Mistral 5 Flash | `2c5880f` | no report: stopped at its time limit |
| In its place | opencode, `nemotron-3.5-lightning-free` | `177fd63` | fix first, one finding, refuted |
| Download gate, first design | agy, `gemini-4-neon-high` | `726aba6` | fix first, five findings |
| Download gate, second design | opencode, `deepseek-v4.1-flash` | `a2f3f2b` | fix first, three findings |
| Hosted | Codex | `5a34304` | two findings |

## Findings and dispositions

| Id | Finding | Disposition |
|---|---|---|
| S1 | 14 profiles moved from 127.0.0.1 to `localhost`, while the benchmark and quality clients connect to 127.0.0.1 and `localhost` can resolve to ::1 first | Fixed in `08eb6ba` |
| N1 | An unmatched glob could equal a one-element list with a nested name under `--nocheck` | Boundary: the list is 17 flat names, and `check()` refuses a nested one. Andorra F3 repeats it |
| N2 | A model that is no string raised `AttributeError` | Fixed in `2c5880f` |
| N3 | Overrides passed to `run_launch` are not expanded for `~/` | Boundary: unchanged from the installed version |
| N4 | The README said that every server profile binds 127.0.0.1; the three vLLM profiles name no host | Fixed in `2c5880f` |
| A1 | `args` that is no table raised `AttributeError` | Fixed in `177fd63` |
| A2 | Only `model` and `mmproj` with a leading `~/` are expanded | Boundary: the README names these two |
| A4 | The panel differs from the installed one, so the README's identity claim could not be checked | Refuted: the README names the archive of PKGBUILDS at `e448600`, and the sha256 of its `index.html` equals the one here. The installed 1.5.0-1 is older; the newer panel waits while a model loads |
| A5 | Three descriptions differ, in the profiles C-128k, D and S-63 | Refuted: a comparison of the parsed files with the installed 1.5.0-1 finds two, F and P |
| L1 | Setup finds no profile, since they lie in `profiles/profiles/` | Refuted: that is the installed 1.5.0-1, the fault this change repairs. The archive built from `177fd63` lists 17 profiles directly under `profiles/` |
| G1 to G3 | A listed model ran with the network on, so its options, the profile's environment and preset files could fetch others | Fixed in `a2f3f2b`: every run is offline, and `qwen-lab-fetch` alone downloads |
| G4, G5 | Local options were refused by their name, and the README misstated the presets | Fixed in `a2f3f2b`: that list of options is gone |
| G6 | An environment name of a profile entered `launch.sh` unquoted, so it could run a command | Fixed: the loader refuses a name no shell variable can have. Version 1.5.0 has the fault too |
| G7 | `S3://` in capitals passed | Fixed |
| G8 | A cache named by the profile or by `XDG_CACHE_HOME` was not seen | Fixed |
| C1 | A relative model path was looked up from the server's directory, while a run starts in the lab directory | Fixed |
| C2 | The profiles hold the loopback address, and the publication rule names addresses without an exception | Boundary: 127.0.0.1 names no host, and `main` already publishes it |

## Validation

`makepkg --nodeps --cleanbuild` on a separate Arch-based host builds the package with 17 profiles directly under `profiles/`. The
loader accepts the 17 profiles and refuses nine bad names and two malformed profiles, and two more with a malformed environment. `check()` runs the tests of the download gate. Under `strace`,
llama-server with its offline switch opened no connection for `-hf`, `-mu` and `-hfd`, and did for `-dr`. Hosted CI: not run, the account starts
no job.
