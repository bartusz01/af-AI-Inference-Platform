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
