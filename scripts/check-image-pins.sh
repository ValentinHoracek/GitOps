#!/bin/bash
# Fails when a container image in the workflows, scripts or Kubernetes manifests is pinned by tag only, not by digest.
# Checks lines with "docker run" (the image must be on the same line), "uses: docker://" and "image:".
# A line passes only when it contains "@sha256:" with a full 64-character digest. This repo has no variables
# for images: every image is written out as name:tag@sha256:<digest>, and Renovate updates tag and digest together.
# Usage: check-image-pins.sh [path...]     (default: .github scripts apps argocd)
set -euo pipefail
paths=("$@")
if [ ${#paths[@]} -eq 0 ]; then paths=(.github scripts apps argocd); fi

existing=()
for p in "${paths[@]}"; do
  if [ -e "$p" ]; then existing+=("$p"); else echo "Skipping $p (does not exist yet)."; fi
done
if [ ${#existing[@]} -eq 0 ]; then echo "No paths to check."; exit 0; fi

found="$(grep -rnE --include='*.yml' --include='*.yaml' --include='*.sh' \
  'docker run|uses: *docker://|^[[:space:]]*(- )?image:' "${existing[@]}" \
  | grep -v "$(basename "$0")" || true)"

bad="$(printf '%s\n' "$found" | grep -vE '@sha256:[a-f0-9]{64}' | grep -v '^$' || true)"

if [ -n "$bad" ]; then
  while IFS= read -r line; do
    file="${line%%:*}"
    rest="${line#*:}"
    echo "::error file=${file},line=${rest%%:*}::Container image without digest (use name:tag@sha256:<digest>)"
    echo "$line"
  done <<< "$bad"
  exit 1
fi
echo "All container images are pinned by digest ($(printf '%s\n' "$found" | grep -vc '^$') checked)."
