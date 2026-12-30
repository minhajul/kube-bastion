# Documentation

Kube Bastion is two small apps with a strict path to production. The apps are simple on purpose; the path is the point.

In short: every change is checked in a PR, images are scanned and signed, a second PR approves the deploy, ArgoCD
applies it, and the cluster refuses any image that didn't come through this path.

| Read | To learn |
|---|---|
| [How it works](how-it-works.md) | The journey from a PR to a running pod, why each step exists, how to go back, and what to do when it stops |
| [Security](security.md) | The threats and what stops them, which vulnerabilities block a release, how signing works, and the known gaps |
| [Tools](tools.md) | Every tool, why it was chosen, and what was left out |

For setup and commands, see the [main README](../README.md). For the deployment config, see
[fleet/README.md](../fleet/README.md).

## Words used in these docs

| Word | Meaning |
|---|---|
| Admission | The moment Kubernetes decides whether to accept a new resource |
| Attestation | A signed statement about an image, such as how it was built |
| CVE | The public ID of one known vulnerability |
| Digest | A fingerprint of an image's exact contents (`sha256:…`) |
| GitOps | Keeping the desired state in Git, with a tool that makes the cluster match it |
| Provenance | A record of where and how an image was built |
| SBOM | Software bill of materials: the list of everything inside an image |
