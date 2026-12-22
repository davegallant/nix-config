# Forgejo

For repos hosted on Forgejo (`forgejo.davegallant.ca`), use `fj` to check CI, pull
requests, issues, and releases. Do not use `curl` with git credentials or the
keychain, and never use `FORGEJO_WRITE_TOKEN` outside `fj`.

Read commands, which Claude can run without a permission prompt:

    fj runs dave/opnsense-iac          # recent runs: id, status, ref, title
    fj jobs dave/opnsense-iac <run-id> # jobs in a run
    fj log dave/opnsense-iac <job-id> | tail -200
    fj log dave/opnsense-iac <job-id> error   # only lines containing "error"
    fj prs dave/opnsense-iac [open|closed|all]
    fj pr dave/opnsense-iac <number>          # details and CI status
    fj pr dave/opnsense-iac <number> diff
    fj issues dave/opnsense-iac [open|closed|all]
    fj releases dave/opnsense-iac
    fj api 'repos/dave/opnsense-iac/issues/<number>/comments'  # other GET endpoints

Write commands. Run one only when the user asked for that specific action, and run
it as its own command so the prompt shows exactly what will be sent:

    fj dispatch dave/opnsense-iac <workflow.yml> <ref> [key=value...]
    fj pr-create dave/opnsense-iac <head> <base> '<title>' '<body>'
    fj comment dave/opnsense-iac <number> '<body>'   # issue or pull request

A dispatch can change live infrastructure: read the workflow file first and tell the
user what it will do. Never re-run or cancel runs, or merge pull requests.

Use the `id` column from `runs`, not the `#` run number. If it says `FORGEJO_TOKEN`
or `FORGEJO_WRITE_TOKEN` is not set, ask the user to add it to
`~/.config/fish/private.fish`.
