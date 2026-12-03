#!/usr/bin/env bash
# Install or upgrade Argo CD. Safe to run again. See docs/argocd.md.
# Usage: scripts/argocd-bootstrap.sh <kind|aks>
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
# shellcheck source=scripts/lib/kube-guard.sh
source scripts/lib/kube-guard.sh

# Keep the version in step with ci/helm-targets.txt.
chart_version="9.4.0"
chart_repo="https://argoproj.github.io/argo-helm"
namespace="argocd"
dir="infra/gitops/bootstrap/argocd"

target="${1:-}"
case "$target" in
  kind)
    kubeconfig="./.kube/kind-config"
    context="kind-afinf"
    ;;
  aks)
    kubeconfig="./.kube/aks-config"
    context="afinf-aks"
    ;;
  *)
    echo "usage: $0 <kind|aks>" >&2
    exit 2
    ;;
esac

for tool in kubectl helm; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "error: '${tool}' is not installed" >&2
    exit 1
  fi
done

kube_guard_kubeconfig "$kubeconfig"
kube_guard_context "$context"
if [[ ! -f "$kubeconfig" ]]; then
  echo "error: ${kubeconfig} does not exist: create the cluster first" >&2
  exit 1
fi
# Nothing in this script may fall back to the default kubeconfig.
export KUBECONFIG="$kubeconfig"

kube() {
  guarded_kubectl "$kubeconfig" "$context" "$@"
}

kube create namespace "$namespace" --dry-run=client -o yaml | kube apply -f -
kube label namespace "$namespace" --overwrite \
  pod-security.kubernetes.io/enforce=restricted \
  pod-security.kubernetes.io/warn=restricted

# Policies first, so no pod ever runs without them.
kube apply -f "${dir}/networkpolicy.yaml"

# Every helm call goes through here. HELM_* variables could redirect helm to another
# cluster, identity or namespace, so they are unset (in a subshell) before each call.
guarded_helm() {
  (
    unset HELM_KUBEAPISERVER HELM_KUBECONTEXT HELM_KUBETOKEN HELM_KUBEASGROUPS \
      HELM_KUBEASUSER HELM_KUBECAFILE HELM_KUBEINSECURE_SKIP_TLS_VERIFY \
      HELM_KUBETLS_SERVER_NAME HELM_NAMESPACE
    helm --kubeconfig "$kubeconfig" --kube-context "$context" "$@"
  )
}

# All arguments here are fixed, so none can override the checked kubeconfig or context.
guarded_helm \
  upgrade --install argocd argo-cd \
  --repo "$chart_repo" \
  --version "$chart_version" \
  --namespace "$namespace" \
  --values "${dir}/values-common.yaml" \
  --values "${dir}/values-${target}.yaml" \
  --timeout 10m

kube -n "$namespace" rollout status statefulset/argocd-application-controller --timeout=300s
for deployment in argocd-redis argocd-repo-server argocd-server; do
  kube -n "$namespace" rollout status "deployment/${deployment}" --timeout=300s
done

echo "Argo CD is ready. See docs/argocd.md for access."
