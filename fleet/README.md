# Fleet: GitOps config

The desired state of production. ArgoCD watches this folder on `main` in `minhajul/kube-bastion`.

```
fleet/
├── argocd/                  # One ArgoCD Application per app
│   ├── backend-prod.yaml
│   └── frontend-prod.yaml
├── charts/microservice/     # Generic Helm chart shared by both apps
└── env/prod/                # Per-app values
    ├── backend-values.yaml
    └── frontend-values.yaml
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
