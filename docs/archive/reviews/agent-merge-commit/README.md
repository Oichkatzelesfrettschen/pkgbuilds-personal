# Review record: agents land pull requests with a merge commit

Pull request 7 in pkgbuilds-personal. Every reviewer read head `5851e605b`.

## Change

`AGENTS.md` ("Landing") names the agent session as the party that merges, with a merge commit, once CI is green and
the hosted Codex round is answered. Squash and rebase merges stay unused. The owner ruled so on 2026-12-03.

The pull request also adds `.coderabbit.yaml`, a copy of the gororoba-quantum file with the section name changed to
"Landing". It turns off every automatic CodeRabbit review, summary, status and chat reply, following the owner's
standing rule that CodeRabbit runs only on request; CodeRabbit had posted automatic summaries on earlier pull requests
here. The Advisor reviews this commit in its closing call.

## Reviewers

- Local reviewers and red-teamers: none, by the owner's selection for this pull request.
- Advisor, last: no finding on the wording. It asked for two premise checks before the hosted round:
  - The hosted Codex reviewer answers in this repository. Measured: chatgpt-codex-connector reviewed pull request 5 after an `@Codex review` comment.
  - The repository allows merge commits: `gh api repos/Oichkatzelesfrettschen/pkgbuilds-personal --jq .allow_merge_commit`
    reads `true` (2026-12-03).

## Verdict

Both premises hold, and the pull request goes to the hosted Codex round with this record as its final commit.
