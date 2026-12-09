#!/usr/bin/env bash
# Owner-run kill switch: delete resource groups named rg-afinf-platform*.
# Never touches the foundation or state groups. See docs/azure-cost-guardrails.md.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
# shellcheck source=scripts/lib/azure-guard.sh
source scripts/lib/azure-guard.sh

require_personal_subscription

groups=()
while IFS= read -r line; do
  [[ -n "$line" ]] && groups+=("$line")
done < <(az group list --query "[?starts_with(name, 'rg-afinf-platform')].name" -o tsv)

if [[ ${#groups[@]} -eq 0 ]]; then
  echo "No resource groups named rg-afinf-platform* found. Nothing to delete."
  exit 0
fi

for group in "${groups[@]}"; do
  echo "== ${group} =="
  az resource list --resource-group "$group" --query "[].{name:name, type:type}" -o table
done

for group in "${groups[@]}"; do
  case "$group" in
    rg-afinf-platform*) ;;
    *)
      echo "error: refusing unexpected group '${group}'" >&2
      exit 1
      ;;
  esac
  echo
  read -r -p "Type the group name '${group}' to delete it (anything else skips): " answer
  if [[ "$answer" == "$group" ]]; then
    az group delete --name "$group" --yes --no-wait
    echo "Deletion of ${group} started."
  else
    echo "Skipped ${group}."
  fi
done
echo "Check with: az group list -o table"
