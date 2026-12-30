---
description: Cleanup-only review of changed code (reuse, simplification, efficiency)
---
Review the changed code for cleanup opportunities and apply the fixes. Quality only — do NOT hunt for bugs.

Look for:
- Reuse: existing helpers/utilities that already do what new code does by hand
- Simplification: dead code, needless indirection, clearer control flow
- Efficiency: obviously wasted work

Use the merge base with the comparison target ($ARGUMENTS). If no target is
given, use the remote-tracking default branch (for example, `origin/main`),
even when working directly on the default branch. If that ref is unavailable,
use the local default branch if it provides a distinct baseline, and report
the limitation.

Review committed changes since the baseline, staged changes (`git diff --cached`),
and unstaged changes (`git diff`) separately. Check `git status --short` for
relevant untracked files. If there is no usable baseline, still review the
working tree and index. Apply the improvements and summarize what you changed
and why. Keep every change behavior-preserving.
