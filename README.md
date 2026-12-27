# Kube Bastion

A small Kubernetes application built around enterprise security practices: a Go backend, a React frontend, and a
separate GitOps repo deployed by ArgoCD.

## Layout

| Path             | What it holds                                                               |
|------------------|-----------------------------------------------------------------------------|
| `apps/backend/`  | Go API                                                                      |
| `apps/frontend/` | React + TypeScript (Vite), served by nginx, which proxies `/api` to backend |
| `fleet/`         | Git submodule of `minhajul/fleet`: Helm chart, prod values, ArgoCD apps     |

Both apps live in this repo. `fleet` is separate because ArgoCD watches it, so production only changes through a commit
there.

## Getting started

You need Go 1.27+ and Node 24+. Docker is needed for images, and Helm for rendering the chart.

```bash
git clone --recurse-submodules git@github.com:minhajul/kube-bastion.git
cd kube-bastion
make init
make run-backend    # http://localhost:8080
make run-frontend   # in another shell: http://localhost:5173
```

| Command             | What it does                    |
|---------------------|---------------------------------|
| `make test-all -j2` | Test both apps in parallel      |
| `make lint`         | Lint the backend                |
| `make build-all`    | Build both images as `:latest`  |
| `make help`         | List every target               |

## Backend API

| Route              | Purpose                  |
|--------------------|--------------------------|
| `GET /health`      | Health check             |
| `GET /api/v1/info` | Service name and version |

## Container images

Both images listen on 8080, run as a non-root user, and use base images pinned by digest.

The frontend reads `BACKEND_URL` (default `http://backend:8080`) when it starts, and serves its own health check at
`/healthz`. With a read-only root filesystem, it needs writable volumes at `/tmp` and `/etc/nginx/conf.d`.

## Deployment status

`fleet` still describes the previous auth, order and payment services, so `make argocd-apply` would deploy those. It
needs values files and ArgoCD Applications for `backend` and `frontend` first. This repo has no CI workflow yet.

> `make clean` also deletes the `prod` and `argocd` namespaces from the current `kubectl` context.
