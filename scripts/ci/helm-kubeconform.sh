#!/usr/bin/env bash
# Render every chart in ci/helm-targets.txt and validate it with kubeconform.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."

targets="ci/helm-targets.txt"
if [[ ! -f "$targets" ]]; then
  echo "nothing to check: $targets does not exist"
  exit 0
fi

# shellcheck source=scripts/lib/require-tools.sh
source scripts/lib/require-tools.sh
require_tools helm kubeconform

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
# Never use the caller's kubeconfig or Helm repository settings.
export KUBECONFIG=/dev/null
export HELM_REPOSITORY_CONFIG="$work/repositories.yaml"
export HELM_REPOSITORY_CACHE="$work/cache"

checked=0
# File descriptor 3 keeps commands in the loop from reading the target list.
while read -r repo url chart version values extra <&3 || [[ -n "${repo:-}" ]]; do
  [[ -n "${repo:-}" && "$repo" != \#* ]] || continue
  if [[ -z "$values" || -n "$extra" ]]; then
    echo "ERROR: $targets: expected 5 fields in line starting with '$repo'" >&2
    exit 1
  fi
  # The fifth field is a comma-separated list; later files override earlier ones.
  case "$values" in
    ,* | *, | *,,*)
      echo "ERROR: $targets: empty entry in values list '$values'" >&2
      exit 1
      ;;
  esac
  IFS=, read -r -a files <<<"$values"
  values_args=()
  for file in "${files[@]}"; do
    if [[ ! -f "$file" ]]; then
      echo "ERROR: values file not found: $file" >&2
      exit 1
    fi
    values_args+=(-f "$file")
  done
  echo "== $repo/$chart $version ($values)"
  helm repo add --force-update "$repo" "$url"
  # CRD definitions have no schema in kubeconform's default set (argo-cd ships them).
  helm template "$chart" "$repo/$chart" --version "$version" "${values_args[@]}" |
    kubeconform -strict -summary -skip CustomResourceDefinition
  checked=$((checked + 1))
done 3<"$targets"

if [[ "$checked" -eq 0 ]]; then
  echo "nothing to check: $targets has no entries"
fi
