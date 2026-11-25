# Getting the code & contributing

## 1. Clone (everyone)

Cloning only reads from GitHub, so it works over normal HTTPS — even behind a
corporate proxy (Zscaler, etc.):

```powershell
git clone https://github.com/harihara-v/SSIS_to_AWS.git
cd SSIS_to_AWS
```

Then follow [`WORKFLOW.md`](./WORKFLOW.md) to set up and run the two-stage
migration (toolkit → AI engine).

> You do **not** need an SSH key or a token just to clone and run the project.

## 2. Pull the latest changes

```powershell
git pull
```

## 3. Pushing changes back (only if you need to contribute)

Two prerequisites:

1. **Write access** — ask the repo owner to add you under
   **GitHub → repo → Settings → Collaborators**. (Or fork the repo and open a
   pull request.)
2. **SSH, if you're behind a corporate proxy.** Many corporate networks
   (Zscaler and similar) block git *push* over HTTPS — it returns
   `HTTP 403 Forbidden` from the proxy even though cloning works. The fix is to
   push over SSH (port 22), which the proxy usually allows.

### One-time SSH setup

```powershell
# 1. Create a key (press Enter at every prompt to accept defaults / no passphrase)
ssh-keygen -t ed25519 -C "your-github-username"

# 2. Print your PUBLIC key and copy the whole line
Get-Content "$env:USERPROFILE\.ssh\id_ed25519.pub"
```

- Add that public key at <https://github.com/settings/ssh/new>
  (fill in a Title, paste the key, Save).
- Only ever share the `.pub` file. Never share `id_ed25519` (the private key).

```powershell
# 3. Point this clone at the SSH remote
git remote set-url origin git@github.com:harihara-v/SSIS_to_AWS.git

# 4. Verify SSH auth — should say "Hi <username>! You've successfully authenticated"
ssh -T git@github.com

# 5. Push
git push
```

### Troubleshooting a push that fails with `HTTP 403` + `Server: Zscaler`

That 403 is coming from the corporate proxy, not from GitHub — confirm by
running the push once with `git push --verbose` and looking for a
`Server: Zscaler/...` header on the response. The fix is the SSH setup above.
If `ssh -T git@github.com` also hangs or times out, the proxy is blocking port
22 too; ask IT to allowlist GitHub, or upload via the browser
(**repo → Add file → Upload files**).
