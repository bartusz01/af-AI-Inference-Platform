#!/usr/bin/env bash
# Owner-run: upload a local model file to the foundation "models" container and print its sha256.
# Usage: AZURE_SUBSCRIPTION_ID=<id> scripts/upload-weights.sh <local-file> <storage-account-name>
# The storage account name is the foundation output weights_storage_account_name.
# Needs your own login to hold "Storage Blob Data Contributor" (foundation grants it). No keys are used.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
# shellcheck source=scripts/lib/azure-guard.sh
source scripts/lib/azure-guard.sh
# shellcheck source=scripts/lib/require-tools.sh
source scripts/lib/require-tools.sh

if [[ $# -ne 2 ]]; then
  echo "usage: $0 <local-file> <storage-account-name>" >&2
  exit 2
fi
local_file="$1"
account="$2"
container="models"

require_tools az shasum
require_personal_subscription

[[ -f "$local_file" ]] || {
  echo "error: ${local_file} is not a file." >&2
  exit 1
}

blob_name="$(basename "$local_file")"
if [[ "$blob_name" != *.gguf ]]; then
  echo "error: expected a .gguf file, got ${blob_name}." >&2
  exit 1
fi

# Computed locally, before the upload: this is the value for MODEL_SHA256.
sha="$(shasum -a 256 "$local_file" | awk '{print $1}')"
echo "sha256 (local): ${sha}"

echo "About to upload ${blob_name} to container '${container}' of storage account '${account}'."
read -r -p "Type 'yes' to upload: " answer
if [[ "$answer" != "yes" ]]; then
  echo "aborted: nothing was uploaded."
  exit 1
fi

az storage blob upload \
  --auth-mode login \
  --account-name "$account" \
  --container-name "$container" \
  --name "$blob_name" \
  --file "$local_file" \
  --overwrite false

echo "Uploaded ${blob_name}."
echo "Put this value in MODEL_SHA256 (infra/gitops/apps/model-weights/base/configmap.yaml): ${sha}"
