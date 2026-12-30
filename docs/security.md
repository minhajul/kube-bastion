# Security

No single tool here is trusted to stop everything. Each layer assumes the one before it might fail.

## What could go wrong, and what stops it

| Threat | What stops it |
|---|---|
| A secret is committed | Gitleaks fails the PR. The secret is already in Git by then, so **revoke it**; deleting the line isn't enough. |
| A dependency has a known vulnerability | OSV-Scanner and govulncheck check the source, Grype checks the finished image |
| A dependency release is malicious | Lockfiles fix exact versions, npm install scripts are off, and Dependabot waits 7 days before suggesting a new release |
| A GitHub Action is hijacked | Every action is pinned to a commit, and each job gets only the permissions it needs |
| Someone changes `main` directly | The ruleset requires a PR and passing checks, with no bypass |
| Someone pushes a fake image to the registry | Kyverno refuses it: our release workflow didn't sign it |
| A tag is moved to another image | Deployments use the digest, which can't be moved |
| Someone changes the cluster by hand | ArgoCD puts it back to what Git says |
| An attacker gets into a running app | No root, no shell in the backend, a read-only filesystem, no Kubernetes token, and very little network access |

## Which vulnerabilities block a release

Blocking on every finding sounds safer, but most findings have no fix or are unlikely to be attacked. People learn to
ignore a check that is always red. So an image is blocked only when you can act on the finding and it matters:

```mermaid
flowchart TD
    f[Vulnerability found] --> v{Explained in<br/>openvex.json?}
    v -- yes --> pass[Doesn't block]
    v -- no --> fix{Is there a fix?}
    fix -- no --> pass
    fix -- yes --> kev{Known to be exploited?<br/>KEV}
    kev -- yes --> block[Blocks]
    kev -- no --> crit{Critical?}
    crit -- yes --> block
    crit -- no --> high{High, and EPSS<br/>10% or more?}
    high -- yes --> block
    high -- no --> pass
```

Each part answers a different question:

- **Severity (CVSS):** how bad would an attack be?
- **[EPSS](https://www.first.org/epss/):** how likely is an attack in the next 30 days?
- **[KEV](https://www.cisa.gov/known-exploited-vulnerabilities-catalog):** is it already being used in real attacks?
- **[OpenVEX](https://openvex.dev):** does it affect *our* app?

The rule is in [`scan-image.sh`](../.github/scripts/scan-image.sh). PRs, releases and the weekly scan use the same
script, so they can't disagree about what is acceptable. It applies to images only: OSV-Scanner and govulncheck fail on
what they find by their own rules.

### After the release

An image that was clean when it shipped can become vulnerable later, without anyone changing it. Every Monday,
[`scan-deployed.yml`](../.github/workflows/scan-deployed.yml) scans the exact images listed in `fleet/env/prod/`. It
doesn't stop running apps. When it finds something that would block a release, the run fails and GitHub notifies the
person who last edited its schedule.

GitHub pauses scheduled workflows in public repos after 60 days without activity. You can turn them back on from the
Actions tab.

### When a finding doesn't apply

When a vulnerability doesn't affect an app, write down why in an OpenVEX file. The
[main README](../README.md#security) has the command. An ignore list would also silence the finding, but wouldn't
explain it. An OpenVEX statement needs a reason, and is attached to the image for anyone else who scans it.

## How an image proves where it came from

Signing usually means protecting a private key forever. This project has no key:

1. GitHub gives the running workflow a short-lived identity: "I am `release.yml` on `main` in
   `minhajul/kube-bastion`".
2. Sigstore checks it and issues a certificate that lasts minutes.
3. Cosign signs the image digest with it, and the signature is recorded in Rekor, a public log.

There is nothing to leak or rotate. In the cluster, the Kyverno policy accepts only that exact identity. An image signed
by another repo, branch or workflow is refused.

Each image also carries signed evidence:

| Evidence | Answers |
|---|---|
| Build provenance | Which commit and workflow built this? |
| SBOM | What is inside it? When a new vulnerability appears, you can search the list instead of the image. |
| OpenVEX, when there is a statement | Which findings don't apply, and why? |

Kyverno checks the signature only. The evidence is there for people and other tools.

### Why Kyverno blocks when it can't check

The policy uses `failurePolicy: Fail`: if Kyverno is down, new pods in `prod` can't start. The alternative is to let
unchecked images in, which would mean an attacker only has to break Kyverno first. Running pods aren't affected.
[fleet/README.md](../fleet/README.md#policies) explains how to recover.

## Limits on a running app

| Setting | Why |
|---|---|
| Runs as a normal user | Escaping the container as root is far more dangerous |
| Read-only filesystem | An attacker can't replace the app or save tools. The frontend can write to `/tmp` and nginx's config folder only. |
| All Linux capabilities dropped, no privilege escalation | Neither app needs special kernel powers |
| Default seccomp profile | Blocks unusual system calls |
| No service account token | The apps never call the Kubernetes API, so there is no reason to hand them a key to it |
| CPU and memory limits | One broken app can't starve the others |
| Restricted Pod Security on the `prod` namespace | Rejects pods that skip these basics, even ones not made from our chart |

### Network

Everything is denied unless a values file allows it:

| App | May receive from | May connect to |
|---|---|---|
| Frontend | Anyone | The backend and cluster DNS |
| Backend | The frontend | Nothing |

If the backend were taken over, it couldn't send data out or reach other services. The cluster's network plugin must
support NetworkPolicy; some ignore it without a warning.

## Known gaps

This is a small project, and these are not covered:

- **One person can do everything.** The owner can write, merge and deploy a change alone. A second maintainer and a
  required review would fix that.
- **`kubectl debug` containers aren't checked** by the signature policy.
- **Only one Kyverno pod checks images.** If it restarts during a deploy, new pods wait for it.
- **ArgoCD was installed by hand,** so its version and settings aren't in Git.
- **No test environment.** A deploy goes straight to `prod`.
- **No HTTPS, monitoring or secret storage.** Add them before exposing this to the internet or giving it real data.
