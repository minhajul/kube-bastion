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

The [main README](../README.md#deployment) explains how a change gets here. ArgoCD reverts manual `kubectl` changes.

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

`verify-images` blocks any image in `prod` that wasn't signed by the release workflow on `main`. It doesn't cover
`kubectl debug` containers. See the results for running pods:

```bash
kubectl get policyreport -n prod
```

If Kyverno crashes or the image registry is down, new pods in `prod` can't start; running pods aren't affected. If
Kyverno can't be brought back, remove its webhooks to unblock deploys. It recreates them when it starts again:

```bash
kubectl delete validatingwebhookconfiguration,mutatingwebhookconfiguration -l webhook.kyverno.io/managed-by=kyverno
```

Images aren't checked while the webhooks are gone. Scaling Kyverno to zero also removes them.
