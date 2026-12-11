#!/usr/bin/env bash
# Destroy the AKS platform layer and remove its kubeconfig. See docs/session-runbook.md.
# Usage: scripts/aks-down.sh
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
# shellcheck source=scripts/lib/azure-guard.sh
source scripts/lib/azure-guard.sh
# shellcheck source=scripts/lib/kube-guard.sh
source scripts/lib/kube-guard.sh
# shellcheck source=scripts/lib/require-tools.sh
source scripts/lib/require-tools.sh

# UNVERIFIED estimate of the platform running cost in USD per hour (AKS nodes, disks,
# public IP). Check the Azure pricing page and Cost Management.
hourly_cost_usd="0.30"

tf_dir="infra/terraform/platform"
backend_file="infra/terraform/backend.hcl"
kubeconfig="./.kube/aks-config"
started_file="./.kube/aks-started"
resource_group="rg-afinf-platform"

require_tools az terraform awk
require_personal_subscription
kube_guard_kubeconfig "$kubeconfig"

[[ -f "$backend_file" ]] || {
  echo "error: ${backend_file} is missing. Run scripts/bootstrap-state.sh first." >&2
  exit 1
}

# Fall back to the script start if aks-up.sh did not record a start time.
start="$(date +%s)"
if [[ -f "$started_file" ]]; then
  recorded="$(cat "$started_file")"
  if [[ "$recorded" =~ ^[0-9]+$ ]]; then
    start="$recorded"
  fi
fi

terraform -chdir="$tf_dir" init -input=false \
  -backend-config=../backend.hcl -backend-config="key=platform.tfstate"

# terraform asks you to type 'yes' (no -auto-approve).
if ! terraform -chdir="$tf_dir" destroy -input=false; then
  echo "error: destroy failed or was declined. The kubeconfig is kept." >&2
  echo "Run this script again. If it keeps failing, use scripts/azure-kill-switch.sh (see docs/session-runbook.md)." >&2
  exit 1
fi

rm -f "$kubeconfig" "$started_file"
# Remove .kube only if nothing else (for example kind-config) is in it.
rmdir ./.kube 2>/dev/null || true

exists="$(az group exists --name "$resource_group")"
if [[ "$exists" != "false" ]]; then
  echo "error: ${resource_group} still exists. Use scripts/azure-kill-switch.sh (see docs/session-runbook.md)." >&2
  exit 1
fi
echo "${resource_group} gone"

elapsed=$(($(date +%s) - start))
awk -v secs="$elapsed" -v rate="$hourly_cost_usd" 'BEGIN {
  printf "Elapsed: %dm %ds\n", secs / 60, secs % 60
  printf "Estimated cost: about $%.2f (rate $%.2f/hour is UNVERIFIED, check Cost Management)\n", secs / 3600 * rate, rate
}'
