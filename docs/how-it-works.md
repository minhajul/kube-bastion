# How it works

This follows a change from your editor to the running cluster, and explains why each step exists.

## The big picture

```mermaid
flowchart TD
    dev[You open a PR] --> ci{CI checks pass?}
    ci -- no --> dev
    ci -- yes --> main[Merge to main]
    main -- apps/ changed --> release[Release workflow<br/>check, build, scan, sign]
    release --> ghcr[(Signed images<br/>in GHCR)]
    release --> pr[Deploy PR<br/>new tag and digest in fleet/]
    pr -- you approve and merge --> fleet[fleet/ on main]
    fleet -- ArgoCD pulls --> argo[ArgoCD updates the cluster]
    argo --> kyverno{Kyverno: signed by<br/>our release workflow?}
    kyverno -- yes --> run[Pods start in prod]
    kyverno -- no --> block[Blocked]
    ghcr -. signature .-> kyverno
```

Three ideas shape everything else:

1. **Git is the source of truth.** What runs in production is written in `fleet/`. To change production, change Git.
2. **CI never touches the cluster.** It only opens a PR. ArgoCD, inside the cluster, pulls the change. CI therefore
   needs no cluster password that could be stolen.
3. **Each step checks the one before it.** The cluster doesn't trust an image because it is in our registry. It checks
   who signed it.

## The two apps

```mermaid
flowchart LR
    client[Browser] --> fs[Service<br/>frontend:80]
    fs --> nginx[nginx :8080<br/>serves the React files]
    nginx -- /api/ --> bs[Service<br/>backend:80]
    bs --> go[Go API :8080]
```

The browser only talks to the frontend. nginx serves the React files and passes `/api/` requests to the backend. The
browser sees one address, so the apps need no CORS settings, and the backend is never exposed directly.

Some details that look odd until you know the reason:

| Detail | Why |
|---|---|
| nginx gets the backend's address from a variable, with a `resolver` | nginx normally looks a name up once, at startup. This way it keeps following the name if its address changes, and can start before the backend exists. |
| `BACKEND_URL` is a full name, `backend.prod.svc.cluster.local` | nginx's resolver ignores the search domains that make the short name `backend` work elsewhere. |
| The backend finishes open requests before it stops | Kubernetes stops old pods on every deploy. Exiting at once would cut off users. |

There is no Ingress, so nothing outside the cluster can reach the apps by default. To open the site:

```bash
kubectl port-forward -n prod svc/frontend 8080:80   # http://localhost:8080
```

## Step 1: a pull request

`main` is protected by a GitHub ruleset. Nobody can push to it directly, force-push it or delete it, and there is no
bypass, even for the owner. A PR can merge only when these six checks pass:

| Check | What it does |
|---|---|
| `backend` | Vets, tests and lints the Go code |
| `frontend` | Type-checks and tests the React code |
| `Secrets and dependencies` | Looks for leaked secrets in the full Git history, and for vulnerable dependencies |
| `Workflows and chart` | Looks for security mistakes in the GitHub workflows, and validates the Helm output |
| `Image (backend)`, `Image (frontend)` | Build each image and scan it |

CodeQL also runs when `apps/` or a workflow changes. It isn't a required check: a required check that doesn't run would
leave other PRs waiting forever.

The ruleset asks for a PR but no approving review, because the project has one maintainer, and GitHub doesn't let you
approve your own PR. With a second maintainer, require one approval.

## Step 2: the release

Merging a change under `apps/` starts the Release workflow. You can also start it by hand from the Actions tab. Changes
to `fleet/` don't start it. If they did, each deploy would trigger another release.

It runs in this order:

1. **Repeat all the CI checks.** A PR is tested on its own branch, which can be behind `main`. This tests the code that
   will ship.
2. **Build and push** each image for amd64 and arm64, tagged with the first seven characters of the commit.
3. **Scan both platforms.** They contain different binaries and packages, so one result doesn't cover the other.
4. **Sign** the image with Cosign.
5. **Attach evidence:** where it was built (provenance), what is inside it (SBOM), and any OpenVEX statements.
6. **Open the deploy PR.**

The image is pushed before it is scanned, because the scan needs the final multi-platform image. That is safe: an image
that fails the scan is never signed, and the cluster doesn't run unsigned images.

If either app fails, there is no deploy PR.

## Step 3: the deploy PR

The release opens a PR from the branch `ci/update-images`. It changes only the image tag and digest in
`fleet/env/prod/`. A newer release updates the open PR instead of adding another.

**Why a PR and not an automatic deploy?** It gives you a point to stop, a record of who deployed what and when, and an
easy way back.

**Why click "Approve workflows to run"?** GitHub holds back the checks on PRs that a workflow opened, so that workflows
can't start each other in a loop. The usual way around it is a personal access token, but that is one more long-lived
secret to protect. One click is the better trade here.

**Why both a tag and a digest?** The tag tells people which commit is running. The digest identifies the exact image
contents. A tag can be moved to another image; a digest can't.

## Step 4: ArgoCD deploys

ArgoCD checks `main` every few minutes. After the deploy PR merges, it renders the Helm chart with the new values and
applies the result. Four Applications in `fleet/argocd/` tell it what to manage:

| Application | Deploys |
|---|---|
| `backend-prod`, `frontend-prod` | One app each, from the shared chart and its own values file |
| `kyverno` | Kyverno, from its official Helm chart |
| `policies` | Our Kyverno policies |

Two settings keep the cluster equal to Git:

- `selfHeal` reverts manual changes, so a quick `kubectl edit` can't become a permanent, undocumented difference.
- `prune` deletes resources that were removed from Git.

ArgoCD doesn't manage the files in `fleet/argocd/` themselves. Run `make argocd-apply` after changing one.

**Why one shared chart?** Both apps need the same security settings. Keeping them in one place means a fix reaches both,
and a new app is secure by default.

## Step 5: Kubernetes starts the new pods

Before a pod is created in `prod`, two checks run:

1. **Pod Security Admission**, built into Kubernetes, rejects pods that ask for risky permissions.
2. **Kyverno** rejects images that our release workflow on `main` didn't sign.

Then the pods are replaced without downtime:

- Each app has two replicas. Kubernetes starts a new pod and waits until it is ready before stopping an old one.
- A pod that is stopping keeps serving for five more seconds. Kubernetes stops the pod and removes it from the Service at
  the same time, so without the pause some requests would reach a pod that has already gone.

If a new pod never becomes ready or is blocked, the old pods keep serving.

## Going back to an older version

Open the merged deploy PR on GitHub, click **Revert**, and merge the PR it creates. ArgoCD then deploys the previous
images. They are still in the registry and still signed, so nothing is rebuilt.

Don't use `kubectl rollout undo`. ArgoCD would revert it.

## When something stops

| What you see | Likely reason | What to do |
|---|---|---|
| The deploy PR's checks never start | GitHub is waiting for you | Click **Approve workflows to run** |
| An image check fails on a PR that didn't change that app | A new vulnerability was published since the last build | Update the package or base image. If it doesn't affect the app, [record why](../README.md#security). |
| The weekly scan of deployed images fails | A vulnerability was published after the release | Update the package or base image and release again. If the fix is an Alpine package in the frontend, running the Release workflow by hand is enough. |
| The deploy PR merged, but nothing changed | ArgoCD hasn't checked Git yet | Wait about three minutes, then look at the app in ArgoCD |
| A change under `fleet/argocd/` has no effect | ArgoCD doesn't manage those files | Run `make argocd-apply` |
| New pods don't appear in `prod` | Kyverno or Pod Security refused them | Run `kubectl get events -n prod` |
| No pods can start in `prod`, and Kyverno is down | The policy blocks what it can't check | See [fleet/README.md](../fleet/README.md#policies) |
