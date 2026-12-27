# GitOps Playground

End-to-end GitOps demo with three Go microservices, Helm, and ArgoCD.

## Repository layout

Each top-level directory is its own GitHub repo, included here as a **git submodule** pinned to a specific commit:

| Local path         | GitHub repo                | What it holds                        |
|--------------------|----------------------------|--------------------------------------|
| `auth-service/`    | `minhajul/auth-service`    | Go source, Dockerfile, CI            |
| `order-service/`   | `minhajul/order-service`   | Go source, Dockerfile, CI            |
| `payment-service/` | `minhajul/payment-service` | Go source, Dockerfile, CI            |
| `fleet/`           | `minhajul/fleet`           | Helm chart, prod values, ArgoCD apps |

> All `minhajul/*` references are owner-specific — search/replace when forking.

## Getting the code

```bash
git clone --recurse-submodules git@github.com:minhajul/kube-bastion.git
# already cloned without submodules?
make init
```

Submodules start on a detached HEAD, so run `git checkout main` inside one before changing it, then push to its own repo. Then run `make update` here
and commit the new pins. ArgoCD watches `minhajul/fleet` directly, so pins in this repo never trigger a deploy.

## Prerequisites

- Go 1.24+
- Docker (only needed for local builds; CI handles remote builds)
- Helm 3.x
- kubectl + ArgoCD CLI (for the GitOps half)
- A Kubernetes cluster (minikube, kind, or any remote cluster)

## Local development

Build and run a service locally:

```bash
cd auth-service
go run .
# in another shell
curl http://localhost:8080/health
curl http://localhost:8080/api/v1/info
```

Or use the Makefile from the project root:

```bash
make run SERVICE=auth-service
make smoke SERVICE=auth-service   # hits both endpoints on a service already running locally
```

Run tests across all three services:

```bash
make test-all
```

Build container images for all services (tags each as `latest`):

```bash
make build-all
```

## CI/CD flow

Each service repo has its own `.github/workflows/ci.yml` with two jobs:

1. **`build-and-deliver`** — test → lint → docker build → push to GHCR
2. **`update-fleet`** — clones `minhajul/fleet`, uses `yq` to update
   `env/prod/<service>-values.yaml` with the new image tag, then **opens a PR**
   against `main` in fleet (branch `ci/<svc>-prod-<sha>`).

After you **merge the PR in fleet**, **ArgoCD** picks up the change and reconciles the cluster — that's the GitOps loop.
Direct pushes to `main` in fleet are not used; every image bump is reviewed before deploy.

### Required GitHub secrets

| Secret name | Where                                                  | Value                                                                                                                 |
|-------------|--------------------------------------------------------|-----------------------------------------------------------------------------------------------------------------------|
| `FLEET_PAT` | Each of the three service repos (Settings → Secrets)   | A Personal Access Token with `repo` + `workflow` scopes. The default `GITHUB_TOKEN` cannot write to a different repo. |

## Deploying to Kubernetes

### 1. Install ArgoCD

```bash
kubectl create namespace argocd
kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
```

### 2. Apply the three ArgoCD Applications

```bash
kubectl apply -f fleet/argocd/auth-service-prod.yaml
kubectl apply -f fleet/argocd/order-service-prod.yaml
kubectl apply -f fleet/argocd/payment-service-prod.yaml
```

Or in one shot via the Makefile: `make argocd-apply`.

ArgoCD will:

- Create the `prod` namespace (`CreateNamespace=true`).
- Render the generic `charts/microservice` chart against the prod values file.
- Apply resources named `auth-prod-microservice`, `order-prod-microservice`,
  `payment-prod-microservice`.
- Auto-sync on git changes; revert manual `kubectl` drift thanks to `selfHeal`.

### 3. Verify

```bash
argocd app list
kubectl get deploy -n prod
kubectl get svc -n prod
kubectl port-forward -n prod svc/auth-prod-microservice 8080:80
curl localhost:8080/health
```

## Promoting a new image

CI is the primary path: every push to `main` in a service repo opens a PR against `minhajul/fleet` with the new image
tag pre-filled. You review and merge it; ArgoCD then deploys.

For hotfixes outside the CI path, you can edit fleet directly:

```bash
cd fleet
yq -i '.image.tag = "v0.2.0"' env/prod/auth-values.yaml
git checkout -b hotfix/auth-v0.2.0
git commit -am "promote auth to v0.2.0"
git push
# then open a PR targeting main on github.com/minhajul/fleet
```

ArgoCD syncs the merged commit to the cluster within ~3 minutes (or instantly if you trigger it manually via
`argocd app sync auth-service-prod`).

## Render the chart locally (without a cluster)

Useful to preview what ArgoCD will apply:

```bash
helm template auth-prod fleet/charts/microservice \
  -f fleet/env/prod/auth-values.yaml
```

Or via the Makefile: `make helm-template SERVICE=auth-service`.

Add `--debug` if a template is failing — it shows the rendered output and the error side-by-side.

## Tear down

```bash
kubectl delete -f fleet/argocd/             # remove ArgoCD apps
kubectl delete namespace prod              # delete workloads
```

## What to read next

- `fleet/README.md` — detailed GitOps layout
- `fleet/charts/microservice/Chart.yaml` — chart metadata
- Each service's `main.go` — the http server template (graceful shutdown, Go 1.22 routing)
- Each service's `Dockerfile` — distroless multi-stage build
