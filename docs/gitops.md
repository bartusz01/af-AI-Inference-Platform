# GitOps (app-of-apps)

One root Argo CD Application points at this repo and creates every other Application. Argo CD itself is
installed by `scripts/argocd-bootstrap.sh` (see `argocd.md`).

## Layout

```text
infra/gitops/
  common/repo-source/   Component: sets repoURL + targetRevision (main) on every Application. Change them HERE only.
  root/base/            AppProject "platform" and the root Application
  root/{kind,aks}/      overlays: only the path the root app watches
  clusters/base/        child Applications (one file each) + kustomization listing them
  clusters/{kind,aks}/  what each cluster gets (same base; small patches go here)
  apps/<name>/          the manifests each child Application deploys
```

`AppProject platform` allows only this repo as source, only the namespaces `argocd`, `keda`, `monitoring`,
`inference` as destinations, and one cluster-scoped kind: `Namespace`. Later components that need more
(KEDA CRDs, ClusterRoles) must add them to `root/base/appproject.yaml` in their own PR.
(The AppProject's own `sourceRepos` repeats the repo URL; change it there too if the repo moves.)

Sync waves (annotation `argocd.argoproj.io/sync-wave` on each child Application): 0 namespaces, 1 KEDA,
2 Prometheus, 3 workloads. Child apps sync automatically with prune and self-heal; the root app does not.

`platform-namespaces` creates `keda`, `monitoring`, `inference` with Pod Security `restricted`
(enforce, audit, warn), a default-deny ingress+egress NetworkPolicy and an allow-DNS egress policy. Every
later service adds only its own explicit allows.

## First install (root app is synced manually once)

Run from the repo root, with Argo CD installed. Use the `kind` or `aks` overlay (for AKS use
`./.kube/aks-config` and `afinf-aks`):

```bash
kubectl --kubeconfig ./.kube/kind-config --context kind-afinf apply -k infra/gitops/root/kind
```

Then in the Argo UI (see `argocd.md`) open the `root` app and press Sync, or `argocd app sync root`.
The root app then shows the children, which sync themselves. Re-apply the command only if you change
`infra/gitops/root/`.

## Add an app

1. Create `infra/gitops/apps/<name>/` with the manifests (or a Helm/Kustomize source).
2. Add `infra/gitops/clusters/base/<name>.yaml`: copy `platform-namespaces.yaml`, set the name, `path` and
   sync-wave, and leave out `repoURL`/`targetRevision`.
3. List the file in `infra/gitops/clusters/base/kustomization.yaml`.
4. Allow any new destination namespace, source repo or cluster-scoped kind in `root/base/appproject.yaml`.
5. Add the explicit NetworkPolicy allows the service needs (the namespaces are default-deny).

A cluster-only app goes in `clusters/<cluster>/` instead and is listed in that kustomization.

## Roll back

Argo CD deploys what is on `main`. To undo a change, revert it in Git and merge the revert:

```bash
git revert <commit>   # then open a PR and merge it
```

Self-heal and prune apply the reverted state. Do not edit live objects: self-heal reverts them.

## See drift

- UI: an app that differs from Git shows **OutOfSync**; open it and use **App Diff**.
- CLI: `argocd app diff <name>` or `kubectl -n argocd get applications`.
- Child apps self-heal manual changes within minutes. The root app (manual sync) stays OutOfSync until you
  sync it.

## Check

```bash
kubectl kustomize infra/gitops/clusters/kind | kubeconform -strict -ignore-missing-schemas
kubectl get ns --show-labels
```
