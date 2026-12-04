# Forgejo CI

To check CI for a repo hosted on Forgejo (`forgejo.davegallant.ca`), use
`fj`. It only reads, and Claude can run it without a permission
prompt. Do not use `curl` with git credentials or the keychain.

    fj runs dave/opnsense-iac          # recent runs: id, status, ref, title
    fj jobs dave/opnsense-iac <run-id> # jobs in a run
    fj log dave/opnsense-iac <job-id> | tail -200
    fj log dave/opnsense-iac <job-id> error   # only lines containing "error"
    fj api 'repos/dave/opnsense-iac/actions/jobs/<job-id>'  # other GET endpoints

Use the `id` column from `runs`, not the `#` run number. If it says `FORGEJO_TOKEN
is not set`, ask the user to add the token to `~/.config/fish/private.fish`.
Never re-run, cancel, or dispatch workflows.
