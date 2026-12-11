#!/usr/bin/env bash
# Create the AKS platform layer and fetch credentials. See docs/session-runbook.md.
# Usage: scripts/aks-up.sh
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
# shellcheck source=scripts/lib/azure-guard.sh
source scripts/lib/azure-guard.sh
# shellcheck source=scripts/lib/kube-guard.sh
source scripts/lib/kube-guard.sh
# shellcheck source=scripts/lib/require-tools.sh
source scripts/lib/require-tools.sh

tf_dir="infra/terraform/platform"
backend_file="infra/terraform/backend.hcl"
plan_file="platform.tfplan"
kubeconfig="./.kube/aks-config"
started_file="./.kube/aks-started"
context="afinf-aks"

require_tools az terraform
require_personal_subscription
kube_guard_kubeconfig "$kubeconfig"
kube_guard_context "$context"

[[ -f "$backend_file" ]] || {
  echo "error: ${backend_file} is missing. Run scripts/bootstrap-state.sh first." >&2
  exit 1
}
[[ -f "${tf_dir}/terraform.tfvars" ]] || {
  echo "error: ${tf_dir}/terraform.tfvars is missing. Copy terraform.tfvars.example and fill it in." >&2
  exit 1
}

terraform -chdir="$tf_dir" init -input=false \
  -backend-config=../backend.hcl -backend-config="key=platform.tfstate"
terraform -chdir="$tf_dir" plan -input=false -out="$plan_file"

echo
echo "Review the plan above. Type 'yes' to apply it, anything else aborts."
read -r -p "Apply? " answer
if [[ "$answer" != "yes" ]]; then
  rm -f "${tf_dir}/${plan_file}"
  echo "aborted: nothing was created."
  exit 1
fi

# Remember when billing started, so aks-down.sh can report the session length.
mkdir -p ./.kube
date +%s >"$started_file"

terraform -chdir="$tf_dir" apply -input=false "$plan_file"
rm -f "${tf_dir}/${plan_file}"

cluster_name="$(terraform -chdir="$tf_dir" output -raw cluster_name)"
resource_group="$(terraform -chdir="$tf_dir" output -raw resource_group_name)"

# Never touches ~/.kube/config: the dedicated file is passed with --file, and
# KUBECONFIG points at it too, so nothing can fall back to the default.
export KUBECONFIG="$kubeconfig"
az aks get-credentials \
  --resource-group "$resource_group" \
  --name "$cluster_name" \
  --file "$kubeconfig" \
  --context "$context" \
  --overwrite-existing
chmod 600 "$kubeconfig"

kubectl_safe "$context" get nodes

echo "AKS is up. Next: scripts/argocd-bootstrap.sh aks"
echo "Run scripts/aks-down.sh at the end of the session."
