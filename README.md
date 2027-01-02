# GitOps

What runs in the Kubernetes cluster of my [DevOps platform](https://github.com/ValentinHoracek/DevOps), as files in git.

[Argo CD](https://argo-cd.readthedocs.io/) runs in the cluster and keeps it equal to the `main` branch of this repo:
a change merged to `main` goes live by itself within about 3 minutes, and a change made by hand in the cluster is put
back. So **a merge to `main` is a deployment**: `main` changes only through a pull request with passing checks.

The platform itself (server, k3s, Argo CD, Cloudflare) is built by the DevOps repo; this repo only says what runs on it.

## What an app may do

Set in the DevOps repo (reviewed there), not here, so a change in this repo cannot widen it:
- **Projects:** every `Application` names an Argo CD project: `apps` (the status page), `monitoring`, `logging`. A
  project allows one namespace, its chart repositories and a list of kinds; Argo CD refuses anything else.
- **Namespaces, RBAC and Secrets** come from Ansible (DevOps repo). This repo holds none of them: no `Namespace`
  objects (`CreateNamespace=false`), no Roles or bindings (charts run with `rbac.create: false`), no Secrets, and
  nothing private (no email, no token), because this repo is public.
- A new app in a new namespace, or a new kind of object, therefore needs a DevOps PR first.

## Layout

| Path | What it holds |
|---|---|
| `argocd/apps/` | One Argo CD `Application` per app. The root app `platform` (created by the DevOps repo) reads this folder, so adding a file here adds an app ("app of apps"). |
| `apps/<name>/` | The Kubernetes manifests of one app, built with Kustomize (`kustomization.yaml`). |
| `monitoring/`, `logging/` | Values for upstream Helm charts (the Argo CD app names the chart and version), plus our own objects (NetworkPolicies, alert rules). |
| `scripts/` | Helper scripts for the checks: `check-image-pins.sh`, `render-charts.sh`. |
| `rendered/` | Not in git: the charts rendered by `scripts/render-charts.sh` (one file per object), for the checks. |

## Change the "platform is up" page

Edit `apps/status-page/index.html` on `dev` and open a pull request to `main`. Kustomize turns the file into a
ConfigMap whose name includes a hash of its content, so after the merge Argo CD rolls out a new pod with the new page
within about 3 minutes (`https://status.valentinhoracek.com`, while the platform is up).

## Checks (required for merging to `main`)

| Check | What it proves |
|---|---|
| Workflow lint | The workflows are valid (actionlint) and every container image is pinned by digest (`scripts/check-image-pins.sh`). |
| Manifests | Each app, built the way Argo CD builds it (Kustomize, or Helm 4.3.3 like Argo CD v3.6.7 for the charts), matches the Kubernetes schemas (kubeconform, strict); alert rules pass `promtool check rules`. |
| Checkov | No insecure settings in the manifests, the rendered charts and the workflows. A finding is fixed in the values or skipped in `.checkov.yaml` with its check ID and the reason. |

Render the charts locally (Docker, from the repo root): `bash scripts/render-charts.sh`, then look in `rendered/`.

Renovate keeps the images, chart versions and actions up to date (one run a week).
