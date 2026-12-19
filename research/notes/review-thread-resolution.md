# Who resolves a review agent's threads

Checked on 2026-12-19 for one rule of the project 2 design (`docs/superpowers/specs/2026-12-18-reviewer-trust-design.md`, "Disputes", step 3): the review resolves its own threads once a finding is settled.

**Source tags.** [P-rel] = primary page, wording relayed by the fetch tool. [T] = tested in `NoYume/agent-forge-scratch`.

## What other review agents do

- Copilot code review resolves its own comments: "When you push a commit that addresses a Copilot code review comment, Copilot now resolves that comment during its rereview." And: "Feedback that is still outstanding stays open, so nothing gets lost." [P-rel, github.blog/changelog/2026-09-11-auto-resolution-and-analysis-updates-in-copilot-code-review]
- CodeRabbit resolves its own threads: "On a new push, CodeRabbit can check its open threads and resolve those whose findings the changes address." A developer can also resolve them, or type `@coderabbitai resolve`. [P-rel, docs.coderabbit.ai/pr-reviews/request-changes-workflow]
- CodeAnt has an auto-resolve setting that resolves its threads when a new commit fixes what they raised. [search snippet, codeant.ai/ai-code-review/self-resolving-review-threads]
- Anthropic's Code Review "resolves its own earlier comment threads". The page gives no timing. [P-rel, code.claude.com/docs/en/code-review]
- Bito leaves it to the user, and leans on the branch rule: "If your repository uses branch protection rules that require all review conversations to be resolved before merging, Bito's flagged comments will automatically block the pull request until addressed." The user types `/resolve`. [P-rel, docs.bito.ai/ai-code-review-agent/request-changes-comments]

Four of five have the reviewer resolve its own threads. None of the pages says which token or permission does it.

## What GitHub allows

- The app, with Checks, Pull requests and Issues write and Contents read, is refused: `FORBIDDEN`, "Resource not accessible by integration". [T, run 50448479904]
- A workflow's own token with `pull-requests: write` alone is refused with the same error. [T, run 50457180732]
- A workflow's own token with `pull-requests: write` and `contents: write` resolves the thread, and GitHub shows it as resolved by `github-actions[bot]`. [T, run 50457180732]
- GitHub's GraphQL reference describes `resolveReviewThread` as "Marks a review thread as resolved." and names no permission. [P-rel, docs.github.com/en/graphql/reference/pulls]

## What this supports

- Supported: the reviewer, not the author, resolves the reviewer's threads.
- Tested, with no source: doing it with the workflow's token in the job that writes the verdict.
- Not tested: a run started by Dependabot, whose workflow token may be read-only.
