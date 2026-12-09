#!/usr/bin/env bash
# Azure subscription guard. Source this file, do not run it.
# Every Azure script must call require_personal_subscription as its first action.
# See docs/azure-cost-guardrails.md.

# Print the last 4 characters of an id, never the full id.
_azure_guard_tail() {
  local id="${1:-}"
  if [[ ${#id} -le 4 ]]; then
    echo "****"
  else
    echo "****${id: -4}"
  fi
}

# Abort unless the active az subscription equals AZURE_SUBSCRIPTION_ID.
require_personal_subscription() {
  local expected="${AZURE_SUBSCRIPTION_ID:-}"
  if [[ -z "$expected" ]]; then
    echo "azure-guard: AZURE_SUBSCRIPTION_ID is not set. Export the id of the personal free-trial subscription." >&2
    return 1
  fi
  if ! command -v az >/dev/null 2>&1; then
    echo "azure-guard: 'az' is not installed" >&2
    return 1
  fi
  local active
  if ! active="$(az account show --query id -o tsv 2>/dev/null)" || [[ -z "$active" ]]; then
    echo "azure-guard: cannot read the active subscription. Run 'az login' first." >&2
    return 1
  fi
  if [[ "$active" != "$expected" ]]; then
    echo "azure-guard: wrong subscription. Active ends in $(_azure_guard_tail "$active"), expected one ending in $(_azure_guard_tail "$expected")." >&2
    echo "azure-guard: fix with 'az account set --subscription <id>'." >&2
    return 1
  fi
  echo "azure-guard: subscription $(_azure_guard_tail "$active") OK"
}
