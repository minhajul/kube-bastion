# Fleet: GitOps config

The desired state of production. ArgoCD watches this folder on `main` in `minhajul/kube-bastion`.

```
fleet/
├── argocd/                  # ArgoCD Applications
│   ├── backend-prod.yaml
│   ├── frontend-prod.yaml
│   ├── kyverno.yaml         # Kyverno, from its Helm chart
│   └── policies.yaml        # Everything in policies/
├── charts/microservice/     # Generic Helm chart shared by both apps
├── env/prod/                # Per-app values
│   ├── backend-values.yaml
│   └── frontend-values.yaml
└── policies/                # Kyverno policies
    └── verify-images.yaml
```

## How a deployment happens

1. The Release workflow publishes the images and opens a PR with their new tags and digests in `env/prod/`.
2. After the merge, ArgoCD renders the chart and syncs the cluster.
3. Manual `kubectl` changes are reverted by `selfHeal: true`.

Preview what ArgoCD will apply, from the repo root:

```bash
make helm-template APP=backend
```

## Chart defaults

Pods run as non-root with a read-only filesystem and no capabilities. All traffic is denied unless an app's values
allow it:

- `networkPolicy.ingressFrom`: apps that may call this one
- `networkPolicy.egressTo`: apps this one may call
- `writablePaths`: directories that need to be writable

A new or changed file in `argocd/` only takes effect after `make argocd-apply`. Everything else syncs by itself.

## Policies

`verify-images` checks that every image in `prod` was signed by the release workflow on `main`. It runs in **Audit**
mode: failures are reported, and nothing is blocked. See the results:

```bash
kubectl get policyreport -n prod
```

To start blocking, set `validationActions: [Deny]` and `failurePolicy: Fail` once the reports are clean. After that, new
pods in `prod` can't start while Kyverno or the image registry is unavailable.
