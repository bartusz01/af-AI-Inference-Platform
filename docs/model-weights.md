# Model weights: storage and loading

Model: `Qwen2.5-1.5B-Instruct`, GGUF `Q4_K_M` (file `qwen2.5-1.5b-instruct-q4_k_m.gguf`, about 1 GB).
Do not swap it for another model without checking the licence (the 3B variant is not Apache-2.0).

## Why weights are copied to a disk

- **Cold-start speed.** The model server reads the file from a local disk (PVC), not over the network.
- **No network dependency while serving.** Pods start and restart with no access to Hugging Face or Blob.
- **Pinned and verified once.** The Job checks the sha256 before the file is accepted.

Flow:

- kind: Hugging Face -> Job -> PVC (`standard` / local-path storage class).
- AKS: Blob `models` container (system of record, foundation layer) -> Job with workload identity -> PVC on an Azure Disk (`managed-csi`).

The weights are never committed to git.

## 1. Download and check the licence

Do this in an empty directory outside the repo.

```bash
mkdir -p "$HOME/model-download" && cd "$HOME/model-download"
curl --fail --location --proto '=https' -O \
  https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/qwen2.5-1.5b-instruct-q4_k_m.gguf
```

Open the model card (https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF) and confirm the licence is Apache-2.0 and the model is not gated.

## 2. Compute the sha256

```bash
shasum -a 256 qwen2.5-1.5b-instruct-q4_k_m.gguf
```

Use the same file for the upload: the hash is the identity of the weights.

## 3. Put the sha256 in the repo

Replace `REPLACE_ME` for `MODEL_SHA256` in `infra/gitops/apps/model-weights/base/configmap.yaml` (lowercase, 64 characters) and merge. While it is `REPLACE_ME`, or if the downloaded file does not match, the Job fails and deletes the partial file.

## 4. kind

Sync the `model-weights` app (Argo CD does it automatically). Then:

```bash
kubectl --kubeconfig ./.kube/kind-config --context kind-afinf -n inference get job model-weights-download -w
kubectl --kubeconfig ./.kube/kind-config --context kind-afinf -n inference logs job/model-weights-download
```

To look at the PVC, run a short debug pod that mounts `model-store` (needs the `workload=inference` selector and toleration, and restricted-compatible security context) and `ls -l /models`. With a wrong sha256 the Job fails and no `.gguf` file appears.

The Job's pod template is immutable. After a fix, delete the finished Job and let Argo CD recreate it. Finished Jobs are removed after 24 h (`ttlSecondsAfterFinished`) and Argo CD recreates them, which is harmless: the script exits early if the correct file is already on the PVC.

## 5. AKS

1. Foundation applied; platform applied with `weights_storage_account_id` set in `terraform.tfvars` (see `terraform.tfvars.example`). This creates `uai-afinf-weights`, its federated credential for `system:serviceaccount:inference:model-weights`, and `Storage Blob Data Reader` on the weights account.
2. Upload (once; the foundation layer persists):

   ```bash
   export AZURE_SUBSCRIPTION_ID=<personal-subscription-id>
   scripts/upload-weights.sh ./qwen2.5-1.5b-instruct-q4_k_m.gguf "$(terraform -chdir=infra/terraform/foundation output -raw weights_storage_account_name)"
   ```

   The script prints the sha256 computed locally. Your own login needs `Storage Blob Data Contributor` (the foundation layer grants it to the applying user). Data-plane role assignments can take a few minutes to apply.
3. In `infra/gitops/apps/model-weights/overlays/aks/` fill the placeholders: the client id (`terraform -chdir=infra/terraform/platform output -raw weights_identity_client_id`) in `serviceaccount-patch.yaml`, and the storage account host in `kustomization.yaml` (`BLOB_URL`) and `networkpolicy.yaml`. Those values are ids and names, not secrets, but hard rule 8 says no real resource names with suffixes in the public repo. Decide with the PR review how to supply them (for example a local, uncommitted patch). This is open until the first AKS session.
4. Watch the Job as for kind, using `./.kube/aks-config` and context `afinf-aks`.

## Notes and unverified items

- Job image `docker.io/curlimages/curl:8.11.1` is pinned from memory and has no digest. Check the tag exists and add a digest.
- The AKS egress policy is a `CiliumNetworkPolicy` with FQDN rules, because AKS here uses the Cilium data plane. kind uses Calico, which cannot filter by hostname, so the kind policy allows TCP 443 to public addresses for the Job pod only.
- The AKS download uses the Entra token endpoint through `curl`, with the token from the workload identity webhook. The Blob REST call needs `x-ms-version`; the version string is unverified.
