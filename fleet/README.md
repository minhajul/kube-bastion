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

1. An image is published and its tag is updated in `env/prod/<app>-values.yaml` through a PR.
2. After the merge, ArgoCD renders the chart and syncs the cluster.
3. Manual `kubectl` changes are reverted by `selfHeal: true`.

Preview what ArgoCD will apply, from the repo root:

```bash
make helm-template APP=backend
```
