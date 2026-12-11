#!/usr/bin/env bash
# Kubeconfig isolation (PROJECT.md hard rule 3). Source this file, do not run it.
# Minimal version created by issue 08; issue 07 may extend it.
# Callers must run from the repository root.

# Abort unless the path is one of the project kubeconfigs and is not a symlink.
kube_guard_kubeconfig() {
  local kubeconfig="${1:-}"
  case "$kubeconfig" in
    ./.kube/kind-config | ./.kube/aks-config) ;;
    *)
      echo "kube-guard: refusing kubeconfig '${kubeconfig}'" >&2
      return 1
      ;;
  esac
  # A symlink could point at the default kubeconfig.
  if [[ -L ./.kube || -L "$kubeconfig" ]]; then
    echo "kube-guard: refusing symlinked kubeconfig '${kubeconfig}'" >&2
    return 1
  fi
}

# Abort unless the context is on the allow-list.
kube_guard_context() {
  local context="${1:-}"
  case "$context" in
    kind-afinf | afinf-aks) ;;
    *)
      echo "kube-guard: refusing context '${context}'" >&2
      return 1
      ;;
  esac
}

# Run kubectl with an allowed kubeconfig and context.
# Usage: guarded_kubectl <kubeconfig> <context> <kubectl arguments...>
guarded_kubectl() {
  local kubeconfig="${1:-}"
  local context="${2:-}"
  kube_guard_kubeconfig "$kubeconfig" || return 1
  kube_guard_context "$context" || return 1
  shift 2
  # Reject flags that would override the checked kubeconfig/context. Arguments
  # after a bare "--" belong to a remote command (kubectl exec), not kubectl.
  local arg previous=""
  # -s may be grouped behind boolean short flags (-As URL, -AsURL).
  # This is deliberately strict: attached values such as -fservice.yaml are also
  # refused, so pass them as separate arguments (-f service.yaml).
  local grouped_server='^-[AhiqtwRfp]*s'
  # Flags known to take no value, so a following "--" is a real terminator.
  # -w is not listed: in "kubectl proxy" it is --www and takes a value.
  local boolean_flags='^(-[AhiqtR]+|--stdin|--tty)$'
  for arg in "$@"; do
    # kubectl reads "--" as a value if the flag before it expects one, and then
    # keeps parsing the flags that follow.
    if [[ "$arg" == "--" ]]; then
      if [[ "$previous" == -* && "$previous" != *=* && ! "$previous" =~ $boolean_flags ]]; then
        echo "kube-guard: refusing '--' after flag '${previous}'" >&2
        return 1
      fi
      break
    fi
    case "$arg" in
      --context | --context=* | --kubeconfig | --kubeconfig=* | \
        --cluster | --cluster=* | --server | --server=*)
        echo "kube-guard: refusing flag '${arg}' in kubectl arguments" >&2
        return 1
        ;;
    esac
    if [[ "$arg" =~ $grouped_server ]]; then
      echo "kube-guard: refusing flag '${arg}' in kubectl arguments" >&2
      return 1
    fi
    previous="$arg"
  done
  kubectl --kubeconfig "$kubeconfig" --context "$context" "$@"
}

# Map an allowed context to its kubeconfig; fails for any other context.
_kube_guard_config_for() {
  case "${1:-}" in
    kind-afinf) echo "./.kube/kind-config" ;;
    afinf-aks) echo "./.kube/aks-config" ;;
    *)
      echo "kube-guard: refusing context '${1:-}'" >&2
      return 1
      ;;
  esac
}

# kubectl with the project kubeconfig and an allowed context, always passed explicitly.
# Usage: kubectl_safe <kind-afinf|afinf-aks> <kubectl arguments...>
kubectl_safe() {
  local context="${1:-}"
  local kubeconfig
  kubeconfig="$(_kube_guard_config_for "$context")" || return 1
  shift
  guarded_kubectl "$kubeconfig" "$context" "$@"
}

# helm with the project kubeconfig and an allowed context, always passed explicitly.
# HELM_* variables could redirect helm elsewhere, so they are unset in a subshell.
# Usage: helm_safe <kind-afinf|afinf-aks> <helm arguments...>
helm_safe() {
  local context="${1:-}"
  local kubeconfig
  kubeconfig="$(_kube_guard_config_for "$context")" || return 1
  kube_guard_kubeconfig "$kubeconfig" || return 1
  shift
  local arg
  for arg in "$@"; do
    case "$arg" in
      --kubeconfig | --kubeconfig=* | --kube-context | --kube-context=* | \
        --kube-apiserver | --kube-apiserver=* | --kube-token | --kube-token=*)
        echo "kube-guard: refusing flag '${arg}' in helm arguments" >&2
        return 1
        ;;
    esac
  done
  (
    unset HELM_KUBEAPISERVER HELM_KUBECONTEXT HELM_KUBETOKEN HELM_KUBEASGROUPS \
      HELM_KUBEASUSER HELM_KUBECAFILE HELM_KUBEINSECURE_SKIP_TLS_VERIFY \
      HELM_KUBETLS_SERVER_NAME HELM_NAMESPACE
    helm --kubeconfig "$kubeconfig" --kube-context "$context" "$@"
  )
}
