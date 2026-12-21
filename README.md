# GitOps

What runs in the Kubernetes cluster of my [DevOps platform](https://github.com/ValentinHoracek/DevOps), as files in git.

[Argo CD](https://argo-cd.readthedocs.io/) runs in the cluster and keeps it equal to the `main` branch of this repo:
a change merged to `main` goes live by itself within about 3 minutes, and a change made by hand in the cluster is put
back. So **a merge to `main` is a deployment**: `main` changes only through a pull request with passing checks.

The platform itself (server, k3s, Argo CD, Cloudflare) is built by the DevOps repo; this repo only says what runs on it.

## Layout

| Path | What it holds |
|---|---|
| `argocd/apps/` | One Argo CD `Application` per app. The root app `platform` (created by the DevOps repo) reads this folder, so adding a file here adds an app ("app of apps"). |
| `apps/<name>/` | The Kubernetes manifests of one app, built with Kustomize (`kustomization.yaml`). |
| `scripts/` | Helper scripts for the checks. |

## Change the "platform is up" page

Edit `apps/status-page/index.html` on `dev` and open a pull request to `main`. Kustomize turns the file into a
ConfigMap whose name includes a hash of its content, so after the merge Argo CD rolls out a new pod with the new page
within about 3 minutes (`https://status.valentinhoracek.com`, while the platform is up).

## Checks (required for merging to `main`)

| Check | What it proves |
|---|---|
| Workflow lint | The workflows are valid (actionlint) and every container image is pinned by digest (`scripts/check-image-pins.sh`). |
| Manifests | Each app, built with Kustomize the way Argo CD builds it, matches the Kubernetes schemas (kubeconform, strict). |
| Checkov | No insecure settings in the manifests and workflows. |

Renovate keeps the images and actions up to date (one run a week).
