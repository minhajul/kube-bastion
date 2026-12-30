# Tools

What each tool does here, where it runs, and why it was chosen. Exact versions are pinned in the files listed.

## Code and dependencies

| Tool | What it does | Why we use it | Where |
|---|---|---|---|
| [golangci-lint](https://golangci-lint.run) | Finds likely bugs in Go code | Runs many linters in one command | `ci.yml` |
| [CodeQL](https://codeql.github.com) | Follows data through the code to find security bugs | Finds problems that linters miss, and covers Go, TypeScript and the workflows | `codeql.yml` |
| [Gitleaks](https://github.com/gitleaks/gitleaks) | Finds passwords and keys in the Git history | The repo is public, so a leaked key is exposed at once | `make scan-secrets` |
| [OSV-Scanner](https://google.github.io/osv-scanner/) | Checks dependencies against the OSV database | One tool for both Go and npm | `make scan-deps` |
| [govulncheck](https://go.dev/doc/security/vuln/) | Checks whether the Go code can reach a vulnerable function | Much less noise, and covers the Go standard library, which is all the backend uses | `make scan-go` |
| [Dependabot](https://docs.github.com/en/code-security/dependabot) | Opens PRs with updates every week | Pinned versions go stale without it. It covers Go, npm, base images and actions. | `dependabot.yml` |

OSV-Scanner, govulncheck and Grype overlap on purpose. The first two read the source and can point to the line to
change. Only Grype sees the operating system packages in the final image.

## Pipeline

| Tool | What it does | Why we use it | Where |
|---|---|---|---|
| [GitHub Actions](https://docs.github.com/actions) | Runs the checks and releases | Already part of GitHub, and gives workflows the identity that keyless signing needs | `.github/workflows/` |
| [zizmor](https://docs.zizmor.sh) | Finds security mistakes in workflows | A release workflow can publish and sign, so it is a valuable target | `ci.yml` |
| [OpenSSF Scorecard](https://scorecard.dev) | Rates the repo's security habits every week | An outside opinion that notices when a setting slips | `scorecard.yml` |
| [Make](https://www.gnu.org/software/make/) | Gives each task a short name | CI and people run the same commands, so most CI failures can be reproduced locally | `Makefile` |

## Images

| Tool | What it does | Why we use it | Where |
|---|---|---|---|
| [Distroless](https://github.com/GoogleContainerTools/distroless) | Backend base image | No shell or package manager: fewer vulnerabilities, and less for an attacker to use | `apps/backend/Dockerfile` |
| [nginx-unprivileged](https://github.com/nginxinc/docker-nginx-unprivileged) | Frontend base image | nginx without root. The slim version has fewer packages. | `apps/frontend/Dockerfile` |
| [Buildx and QEMU](https://docs.docker.com/build/building/multi-platform/) | Build for amd64 and arm64 | Most cloud servers use amd64; Apple Silicon Macs use arm64 | `release.yml` |
| [Grype](https://github.com/anchore/grype) | Scans images for vulnerabilities, before release and every week | Its report includes EPSS and KEV, which our rule needs, and it reads OpenVEX | `scan-image.sh`, `scan-deployed.yml` |
| [Syft](https://github.com/anchore/syft) | Lists everything in an image (SBOM) | Produces the standard SPDX format, through Anchore's action | `release.yml` |
| [Cosign](https://docs.sigstore.dev/cosign/) | Signs images | Keyless, and Kyverno can verify its signatures | `release.yml` |
| [GitHub attestations](https://docs.github.com/actions/security-for-github-actions/using-artifact-attestations) | Sign the provenance, SBOM and OpenVEX statements | Anyone can check them with `gh attestation verify` | `release.yml` |
| [OpenVEX](https://openvex.dev) | Records why a vulnerability doesn't affect an app | Keeps the reason with the exception. No statements exist yet. | `apps/<app>/openvex.json` |
| [GHCR](https://docs.github.com/packages) | Stores the images | Workflows use their built-in token, so there is no registry password | `release.yml` |

The frontend image also runs `apk upgrade` while building. It picks up Alpine fixes that the base image doesn't have yet.
The cost is that building the same commit twice can give different packages.

## Deployment and cluster

| Tool | What it does | Why we use it | Where |
|---|---|---|---|
| [Helm](https://helm.sh) | Turns one template into the config for each app | Both apps share the same secure settings | `fleet/charts/` |
| [kubeconform](https://github.com/yannh/kubeconform) | Checks the rendered config against the Kubernetes schemas | Catches typos in the PR instead of during the deploy | `make helm-validate` |
| [ArgoCD](https://argo-cd.readthedocs.io) | Keeps the cluster equal to Git | Pulls changes from inside the cluster, so CI needs no access. Its web page shows what is running. | `fleet/argocd/` |
| [Kyverno](https://kyverno.io) | Refuses pods with unsigned images | Verifies Cosign signatures itself, and policies are ordinary YAML | `fleet/policies/` |
| [Pod Security Admission](https://kubernetes.io/docs/concepts/security/pod-security-admission/) | Refuses pods with risky permissions | Built into Kubernetes: one label, nothing to install | `fleet/argocd/*-prod.yaml` |
| [NetworkPolicy](https://kubernetes.io/docs/concepts/services-networking/network-policies/) | Limits which pods can talk to each other | Built into Kubernetes | `fleet/charts/` |

## Apps

| Tool | Why we use it |
|---|---|
| Go, standard library only | Compiles to one file, which suits distroless. No outside packages means no outside vulnerabilities to track. |
| React, TypeScript and Vite | Widely known, with type checking and fast builds |
| Vitest | Shares Vite's config, so there is no second build setup for tests |

## Considered, but not used

| Tool | Why not |
|---|---|
| [OPA Gatekeeper](https://open-policy-agent.github.io/gatekeeper/) | Does the same job as Kyverno. It needs a separate language, Rego, and an extra service to verify signatures. Running both would mean two places to look when a pod is refused. |
| [OpenSSF Allstar](https://github.com/ossf/allstar) | Enforces settings across the many repos of an organization. This is one repo in a personal account, where the ruleset and Scorecard are enough. |

EPSS isn't a tool to install. It is a score, and Grype already includes it.
