# AKS session runbook

One AKS session = `scripts/aks-up.sh`, work, `scripts/aks-down.sh`. The platform
layer (AKS, VNet, identities) exists only during a session and should last under
about 2 hours. The foundation layer and the state storage stay.

Both scripts run from anywhere (they change to the repo root), check the
subscription with the guard (`docs/azure-cost-guardrails.md`), and only use
`./.kube/aks-config` with context `afinf-aks`. `~/.kube/config` is never read or
written.

## First time only (in this order)

1. **State bootstrap:** `scripts/bootstrap-state.sh` (see `docs/terraform-state.md`).
   Writes `infra/terraform/backend.hcl`.
2. **Foundation:** in `infra/terraform/foundation`, copy `terraform.tfvars.example`
   to `terraform.tfvars`, fill it in, then
   `terraform init -backend-config=../backend.hcl -backend-config="key=foundation.tfstate"`,
   `terraform plan`, `terraform apply`. Note the `acr_id` output.
3. **Platform:** in `infra/terraform/platform`, copy `terraform.tfvars.example` to
   `terraform.tfvars` and fill it in (`acr_id` from step 2, your current public IP,
   `kubernetes_version` from `az aks get-versions`). Then use `scripts/aks-up.sh`.

## Before

- [ ] Budget alerts are set and the spending limit is on (`docs/azure-cost-guardrails.md`).
- [ ] `export AZURE_SUBSCRIPTION_ID=<personal free-trial id>` and `az login` done.
- [ ] Your public IP is still the one in `terraform.tfvars` (`api_server_authorized_ip_ranges`).
- [ ] You have about 2 hours.
- [ ] `scripts/aks-up.sh`: read the plan, type `yes` to apply. Anything else aborts
  and creates nothing.

## During

- [ ] `scripts/argocd-bootstrap.sh aks`, then work through `kubectl_safe afinf-aks ...`
  (source `scripts/lib/kube-guard.sh`) or `kubectl --kubeconfig ./.kube/aks-config --context afinf-aks ...`.
- [ ] Keep an eye on the clock. Do not leave the cluster overnight.

## After

- [ ] `scripts/aks-down.sh`: type `yes` at the Terraform prompt.
- [ ] It must end with `rg-afinf-platform gone`, elapsed time and the estimated cost
  (the hourly rate in the script is unverified).
- [ ] `az group list -o table`: no `rg-afinf-platform*` left. Only foundation and state groups remain.
- [ ] `kubectl config get-contexts` (default config) is unchanged.
- [ ] Check the remaining credit in the portal.

## If a destroy fails

1. Read the Terraform error. Common causes: a lock on the state (see
   `docs/terraform-state.md`, "Recover from a stuck lock"), or a resource still
   being deleted. Run `scripts/aks-down.sh` again.
2. If it still fails, or `aks-down.sh` says `rg-afinf-platform` still exists, use the
   kill switch: `scripts/azure-kill-switch.sh`. It lists what it will delete and asks
   you to type each group name.
3. After a kill switch run the Terraform state no longer matches reality. Before the
   next `aks-up.sh`, check `terraform state list` in `infra/terraform/platform`
   and remove stale entries with `terraform state rm`, or the next plan will try to
   refresh resources that are gone.
4. Confirm with `az group exists --name rg-afinf-platform` (expects `false`), then
   delete `./.kube/aks-config` and `./.kube/aks-started` by hand if they remain.
