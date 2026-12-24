# Build journal

One entry per work session, newest at the top. Add one with `scripts/new-journal-entry.ps1 -Step "2" -Title "remote state"`.

Each entry answers four questions:
- **Did:** what you built or changed
- **Proof:** screenshot or clip file names
- **Learned:** one thing you understand now that you didn't before
- **Next:** the next action

---

## 2026-12-24 · Steps 1–2: repo skeleton and remote state
Did: Created the repo and pushed the skeleton: folders, docs templates, workflows and scripts. Created the Terraform state storage in East US after West Europe refused me. Hardened the bootstrap scripts so they stop on the first failed `az` command. `terraform init` now uses the remote backend, and `dev.tfstate` shows up in the `tfstate` container. Wrote ADR 0001.
Proof: _add screenshots: blob list showing dev.tfstate, successful terraform init_
Learned: PowerShell doesn't stop when `az` fails unless you check `$LASTEXITCODE` yourself, so a script can print "ready" after failing on step one. Also, regions aren't always available. Azure can refuse a region for a whole subscription.
Next: Step 3. Run `bootstrap-oidc.ps1`, then the `whoami` workflow to prove GitHub can sign in to Azure without a stored secret.
