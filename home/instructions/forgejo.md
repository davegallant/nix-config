# Forgejo CI

To check CI for a repo hosted on Forgejo (`forgejo.davegallant.ca`), use
`forgejo-ci`. It only reads, and Claude can run it without a permission
prompt. Do not use `curl` with git credentials or the keychain.

    forgejo-ci runs dave/opnsense-iac          # recent runs: id, status, ref, title
    forgejo-ci jobs dave/opnsense-iac <run-id> # jobs in a run
    forgejo-ci log dave/opnsense-iac <job-id> | tail -200
    forgejo-ci log dave/opnsense-iac <job-id> error   # only lines containing "error"
    forgejo-ci api 'repos/dave/opnsense-iac/actions/jobs/<job-id>'  # other GET endpoints

Use the `id` column from `runs`, not the `#` run number. If it says `FORGEJO_TOKEN
is not set`, ask the user to add the token to `~/.config/fish/private.fish`.
Never re-run, cancel, or dispatch workflows.
