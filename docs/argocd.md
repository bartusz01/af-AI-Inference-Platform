# Argo CD

Installed once per cluster by a script, from the `argo-cd` chart **9.4.0** (Argo CD **v3.3.0**, Redis
**8.2.3-alpine**). All three versions are **unverified**: check them before the first run.

## Install

Create the cluster first, then run from the repo root:

```bash
./scripts/argocd-bootstrap.sh kind   # or: aks
```

The script is safe to run again. It does not print any password.

## Reach the UI

Argo CD is never exposed. The Service is `ClusterIP`; use a port-forward (for AKS, use
`./.kube/aks-config` and `afinf-aks`):

```bash
kubectl --kubeconfig ./.kube/kind-config --context kind-afinf -n argocd port-forward svc/argocd-server 8080:443
```

Open <https://localhost:8080> and accept the self-signed certificate. The user is `admin`.

## Initial admin password

Read it yourself, in your own terminal. Do not paste it into issues, PRs, chats or agent sessions.

```bash
kubectl --kubeconfig ./.kube/kind-config --context kind-afinf -n argocd \
  get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo
```

Change it in the UI (User Info > Update Password), then delete the `argocd-initial-admin-secret` Secret.

## Repository access

The repo is public, so Argo CD reads it anonymously and needs **no credential**. If it ever becomes private,
create a **read-only** deploy key for this repo only, and create the Secret by hand (never commit the key or a
manifest containing it). The Secret lives in `argocd`, has the label
`argocd.argoproj.io/secret-type=repository`, and the keys `type` (`git`), `url` (the SSH URL) and `sshPrivateKey`.
SSH uses port 22, which `networkpolicy.yaml` blocks: use GitHub's SSH over 443
(`ssh://git@ssh.github.com:443/<owner>/<repo>.git`) or add that egress.

## Network policy

Default-deny, then DNS, traffic inside `argocd`, and two allows that are broader than ideal:

| Policy | Allows | Why it is broad |
|---|---|---|
| `allow-kube-api` | controller, server, applicationset, redis-secret-init: TCP 443/6443 to any IPv4 | The API address differs per cluster and the AKS one must not be committed |
| `allow-repo-server-github` | repo server: TCP 443 to any public IPv4 | NetworkPolicy cannot match `github.com` and its addresses change |

Policies only work if the cluster enforces them (Calico on kind; AKS needs a network policy engine enabled).

## RBAC

No RBAC is added here. The chart defaults are broader than this project needs:

- The application controller ClusterRole allows every verb on every resource and non-resource URL
  (cluster-admin in effect).
- The server ClusterRole can get, delete and patch any resource.
- The `default` AppProject allows any repo, destination and resource. Issue 10 can use a narrower project.

**Accepted risk: the application controller's cluster-admin access is accepted for this project.** Why:

- Argo CD installs everything in the cluster from this repo, including cluster-scoped objects (namespaces, CRDs,
  ClusterRoles). A narrower role would have to change with each new component, and a controller that may create
  RBAC objects needs very broad rights anyway.
- The clusters are dedicated to this project (kind on the Mac, a short-lived AKS cluster) and hold no other
  workloads or production data.
- Argo CD is not exposed: `ClusterIP` only, reached by port-forward.

The consequence: whoever controls the controller, or the Git content it deploys, controls the cluster. Revisit this
before using the setup for a shared or long-lived cluster. Narrowing the roles is a possible follow-up.

## Other limits

- ApplicationSet has 0 replicas; Dex, notifications, the web terminal and UI extensions are off.
- Memory limits of the long-running pods add up to 1024 MiB (controller 512, repo server 256, server 192,
  Redis 64).
- Images are pinned by tag, not digest.
- CI renders `values-common.yaml` merged with each environment's file (kind, aks), and skips CRD schemas.

## Uninstall

Delete Applications first (otherwise their finalizers can block). Then:

```bash
helm --kubeconfig ./.kube/kind-config --kube-context kind-afinf -n argocd uninstall argocd
kubectl --kubeconfig ./.kube/kind-config --context kind-afinf delete namespace argocd
```

The chart keeps its CRDs. Removing them also removes every Argo CD object:

```bash
kubectl --kubeconfig ./.kube/kind-config --context kind-afinf delete crd \
  applications.argoproj.io applicationsets.argoproj.io appprojects.argoproj.io
```
