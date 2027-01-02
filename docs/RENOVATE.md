# Renovate on your own forks

Renovate keeps the pins in the clavis repositories current: base images by
digest, tool versions and their checksums, GitHub Actions, and the commit of
the platform policy each lane checks against. It runs as a GitHub Actions
workflow in each repository and opens a pull request per update. Each pull
request passes the same `policy-ok` gate and CI as a change written by hand;
nothing merges on its own.

The workshop modules run without Renovate. Set it up when you want your own
copies of the repositories to receive update pull requests.

Renovate runs only on the connected side. An air-gapped cluster gets the
same updates as merged commits inside the next signed transfer bundle.

## Step 1: Fork the four repositories

```bash
for r in clavis clavis-gitops clavis-java clavis-python; do
  gh repo fork "patterncatalyst/$r" --clone=false
done
```

GitHub turns Actions off in a new fork. Open the **Actions** tab of each fork
and enable workflows; scheduled workflows in a fork stay off until you do.

## Step 2: Create a fine-grained token

Open <https://github.com/settings/personal-access-tokens/new> and fill in:

| Field | Value |
|---|---|
| Token name | `renovate-clavis` |
| Resource owner | Your account |
| Expiration | 90 days |
| Repository access | Only select repositories: your four forks |

Under **Repository permissions**:

| Permission | Access | Used for |
|---|---|---|
| Contents | Read and write | Pushing update branches |
| Pull requests | Read and write | Opening and updating pull requests |
| Issues | Read and write | The Dependency Dashboard issue |
| Commit statuses | Read and write | Renovate's status on its pull requests |
| Workflows | Read and write | Updating files under `.github/workflows/` (action pins, the policy commit) |
| Dependabot alerts | Read-only | Raising security-fix pull requests |

GitHub adds Metadata (read-only) itself. Leave every other permission at
**No access**. If your forks live in an organization, also grant the
organization permission **Members: Read-only**.

Select **Generate token** and copy the value. GitHub shows it once; keep it in
your password manager so you can rotate it.

## Step 3: Store the token in each fork

Run these in a terminal window. `gh` prompts for the value with the input
hidden, so the token stays out of your shell history:

```bash
gh secret set RENOVATE_TOKEN -R <you>/clavis
gh secret set RENOVATE_TOKEN -R <you>/clavis-gitops
gh secret set RENOVATE_TOKEN -R <you>/clavis-java
gh secret set RENOVATE_TOKEN -R <you>/clavis-python
```

Each command prints:

```text
✓ Set Actions secret RENOVATE_TOKEN for <you>/clavis
```

If a command prints nothing, it ran without a terminal (from an editor task or
an AI assistant's shell, for example) and read the value from empty input.
Run it again in a terminal window.

Check that all four are set; GitHub shows the name and the time, never the
value:

```bash
for r in clavis clavis-gitops clavis-java clavis-python; do
  gh secret list -R "<you>/$r"
done
```

## Check whether the token has expired

GitHub emails you a week before a token expires. To check a token yourself,
run this in a terminal and paste the token at the prompt. The token goes to
`curl` on standard input, so it does not appear in the process list or your
shell history:

```bash
printf 'Token: '; read -rs T; echo
printf 'Authorization: Bearer %s\n' "$T" |
  curl -sS -o /dev/null -D - -H @- https://api.github.com/user |
  grep -i -e '^HTTP/' -e '^github-authentication-token-expiration:'
unset T
```

A working token prints the status and the expiry date:

```text
HTTP/2 200
github-authentication-token-expiration: 2027-04-02 19:20:00 UTC
```

`HTTP/2 401` means the token has expired, been deleted, or was pasted wrong.
Create a new token (step 2), store it again (step 3), and delete the old one.

This checks the copy in your password manager. The copy stored as
`RENOVATE_TOKEN` can only be read inside GitHub Actions, so the Renovate
workflow tests it at the start of every run and fails with a clear message
when it is empty, expired or deleted.

## Keeping the token safe

- The token reaches only the four repositories you selected, and only with
  the permissions above. Never commit it or paste it into an issue, a chat
  or an AI assistant.
- Rotate it before it expires: generate a new token, run step 3 again, then
  delete the old one under **Settings > Developer settings > Personal access
  tokens > Fine-grained tokens**.
- If it leaks, delete it there first, then create a new one.
- A GitHub App is the stronger option for a team: its tokens are short-lived
  and it does not act as your user. Renovate's
  [GitHub platform documentation](https://docs.renovatebot.com/modules/platform/github/)
  covers both.
