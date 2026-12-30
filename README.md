# Kube Bastion

A small Kubernetes application built around enterprise security practices: a Go backend, a React frontend, and
the GitOps config that ArgoCD deploys.

To learn how it all works and why, start with [docs/](docs/README.md).

## Layout

| Path             | What it holds                                                               |
|------------------|-----------------------------------------------------------------------------|
| `apps/backend/`  | Go API                                                                      |
| `apps/frontend/` | React + TypeScript (Vite), served by nginx, which proxies `/api` to backend |
| `fleet/`         | GitOps config: Helm chart, prod values, ArgoCD apps                         |
| `docs/`          | How it works, the security design, and the tools                            |

## Getting started

You need Go 1.27+ and Node 26. Docker is needed for images, and Helm for rendering the chart.

```bash
git clone git@github.com:minhajul/kube-bastion.git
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
`/healthz`.

## Security

| Stage            | What runs                                                                                          |
|------------------|----------------------------------------------------------------------------------------------------|
| Every PR         | Tests, linters, CodeQL, Gitleaks, OSV-Scanner, govulncheck, zizmor, Grype image scan               |
| Release          | Cosign keyless signature, build provenance and SBOM attestations                                   |
| In the cluster   | Restricted pod security, read-only filesystem, no service account token, default-deny NetworkPolicy |
| In the cluster   | Kyverno blocks images in `prod` that the release workflow didn't sign                              |
| Weekly           | OpenSSF Scorecard, CodeQL, Dependabot updates                                                      |

An image fails the scan when a vulnerability has a fix and is known to be exploited (KEV), Critical, or High with an
EPSS score of 10% or more. The rule is in `.github/scripts/scan-image.sh`.

If a finding doesn't affect an app, record why in an [OpenVEX](https://openvex.dev) file. The scans then skip it, and
the next release attaches the file to the image as a signed statement:

```bash
go run github.com/openvex/vexctl@v0.4.4 create --author "<you>" --file apps/frontend/openvex.json \
  --product pkg:oci/frontend --subcomponents "pkg:apk/alpine/<package>@<version>" \
  --vuln CVE-<id> --status not_affected --justification vulnerable_code_not_in_execute_path
```

Include the package version, so the exception ends when the package is updated. To add another statement to the file,
use `vexctl add --in-place`.

Verify a published image:

```bash
gh attestation verify oci://ghcr.io/minhajul/kube-bastion/backend:<tag> --repo minhajul/kube-bastion
```

## Deployment

1. A change to `apps/` lands on `main`. The Release workflow repeats the checks, then publishes both images.
2. It opens a PR that sets the new tags and digests in `fleet/env/prod/`. Click **Approve workflows to run** on it to
   start its checks; GitHub holds them back on PRs opened by a workflow.
3. Merging that PR deploys: ArgoCD watches `fleet/` on `main`. See [fleet/README.md](fleet/README.md).

One-time setup:

- In the repo's Actions settings, turn on **Allow GitHub Actions to create and approve pull requests**.
- After the first release, make both GHCR packages public so the cluster can pull them.
- Merge the first image PR, then run `make argocd-apply` against a cluster that has ArgoCD.

To remove everything from the cluster, run `make cluster-destroy`. It doesn't ask for confirmation.

Both commands use the `orbstack` kubectl context. Add `CONTEXT=<name>` to use another cluster.
