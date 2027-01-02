#!/bin/bash
# Renders every Argo CD Application that uses a Helm chart, the way Argo CD renders it, into rendered/<app>/, one
# file per object (<kind>-<namespace>-<name>.yaml), for kubeconform and Checkov. One file per object because Checkov
# skips a file over 5 MB without failing (the CRDs of kube-prometheus-stack alone are bigger), and a finding then
# names the object's file. Argo CD itself renders in the cluster; this only shows the same output in the PR.
#   chart:     the source with "chart" (repoURL, chart, targetRevision); an OCI repo (no https://) is oci://
#   values:    helm.valueFiles ("$values/<path>" = this repo, through the source with "ref: values"),
#              then helm.valuesObject
#   release:   helm.releaseName, else the Application name; namespace: spec.destination.namespace
# Same Helm as Argo CD v3.6.7 (hack/tool-versions.sh: 4.3.3), the cluster's Kubernetes version, and the API versions
# the cluster has once the monitoring CRDs exist (charts switch parts on with .Capabilities.APIVersions).
# Usage: render-charts.sh    (from the repo root; prints "No chart apps." when there are none)
set -euo pipefail
KUBE_VERSION=1.37.3 # k3s in the DevOps repo (versions.json)
API_VERSIONS=(monitoring.coreos.com/v1)

rm -rf rendered
mkdir -p rendered
count=0
for file in argocd/apps/*.yaml; do
  app="$(docker run --rm -i mikefarah/yq:4.55.1@sha256:fa87b3ad7c976c0bed64906caf15d7038da29b47d70259a613aa7694de6dc71b -o=json '.' < "$file")"
  chart="$(jq -c '[(.spec.sources // [.spec.source])[] | select(.chart)] | first // empty' <<< "$app")"
  [ -n "$chart" ] || continue

  name="$(jq -r '.metadata.name' <<< "$app")"
  release="$(jq -r --arg n "$name" '.helm.releaseName // $n' <<< "$chart")"
  namespace="$(jq -r '.spec.destination.namespace' <<< "$app")"
  repo="$(jq -r '.repoURL' <<< "$chart")"
  ref="$(jq -r '.chart' <<< "$chart")"
  version="$(jq -r '.targetRevision' <<< "$chart")"

  args=(template "$release" --namespace "$namespace" --version "$version" --kube-version "$KUBE_VERSION" --include-crds)
  for api in "${API_VERSIONS[@]}"; do args+=(--api-versions "$api"); done
  if [[ "$repo" == http* ]]; then args+=("$ref" --repo "$repo"); else args+=("oci://${repo%/}/${ref}"); fi

  while IFS= read -r values; do
    [ -n "$values" ] || continue
    path="${values#\$values/}"
    [ -f "$path" ] || { echo "::error file=${file}::values file ${values} not found (${path})"; exit 1; }
    args+=(-f "/repo/${path}")
  done < <(jq -r '.helm.valueFiles // [] | .[]' <<< "$chart")
  if jq -e '.helm.valuesObject' <<< "$chart" > /dev/null; then
    jq '.helm.valuesObject' <<< "$chart" > "rendered/.${name}.values.json"
    args+=(-f "/repo/rendered/.${name}.values.json")
  fi

  echo "== ${name}: ${ref} ${version} -> rendered/${name}/"
  docker run --rm -v "$PWD":/repo:ro -w /repo alpine/helm:4.3.3@sha256:7a67b35df96f2ebc295072d4748a82853224c8ea70eed5aaddc107482d0589ba "${args[@]}" > "rendered/.${name}.yaml"
  mkdir -p "rendered/${name}"
  docker run --rm -i --user "$(id -u):$(id -g)" -v "$PWD/rendered/${name}":/out -w /out mikefarah/yq:4.55.1@sha256:fa87b3ad7c976c0bed64906caf15d7038da29b47d70259a613aa7694de6dc71b \
    --no-doc -s '([.kind, .metadata.namespace // "cluster", .metadata.name] | join("-") | downcase | sub("[^a-z0-9.-]"; "_")) + ".yaml"' \
    'select(.kind != null)' < "rendered/.${name}.yaml"
  # Two objects with the same file name would overwrite each other: the counts must match
  objects="$(docker run --rm -i mikefarah/yq:4.55.1@sha256:fa87b3ad7c976c0bed64906caf15d7038da29b47d70259a613aa7694de6dc71b \
    --no-doc 'select(.kind != null) | .kind' < "rendered/.${name}.yaml" | wc -l)"
  files="$(find "rendered/${name}" -type f | wc -l)"
  if [ "$objects" -ne "$files" ]; then echo "::error::${name}: ${objects} objects but ${files} files"; exit 1; fi
  echo "   ${objects} objects"
  rm -f "rendered/.${name}.yaml" "rendered/.${name}.values.json"
  count=$((count + 1))
done
if [ "$count" -eq 0 ]; then echo "No chart apps."; fi
