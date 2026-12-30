---
description: Review pending changes for security vulnerabilities
---
Perform a security review of the pending changes on the current branch.

1. Use the merge base with the remote-tracking default branch (for example,
   `origin/main`), even when working directly on the default branch. If that
   ref is unavailable, use the local default branch if it provides a distinct
   baseline, and report the limitation.
2. Review committed changes since the baseline, staged changes (`git diff
   --cached`), and unstaged changes (`git diff`) separately. Check `git status
   --short` for relevant untracked files. If there is no usable baseline,
   still review the working tree and index.
3. Look for: injection, broken auth/authorization, secret or credential exposure, unsafe deserialization, path traversal, SSRF, and insecure defaults.
4. For each finding, give the file/line, a severity, the security impact, and a concrete fix.

Report only real, actionable issues — no generic boilerplate. Extra focus: $ARGUMENTS
