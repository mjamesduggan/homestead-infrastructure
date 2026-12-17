#!/usr/bin/env bash
# builds every kustomization and resourceset and checks the output against its schemas. only needs docker.
set -euo pipefail
cd "$(dirname "$0")/.."

KUSTOMIZE_IMAGE=registry.k8s.io/kustomize/kustomize:v5.8.3@sha256:429eda4a1c76a7de458d0c4ca3ded9b5d764899ff6bdaeccc1d98b1b6ee873e4
KUBECONFORM_IMAGE=ghcr.io/yannh/kubeconform:v0.8.0@sha256:faffaf43f95aa6425306e1ab8d6fcad72acb9049158f38e574c085ea1ec0f64e
# same version as the flux operator in clusters/homestead/flux-system
FLUX_OPERATOR_CLI_IMAGE=ghcr.io/controlplaneio-fluxcd/flux-operator-cli:v0.64.0@sha256:6c5eaa7f5a493e333cf513483d279909403b27fe21d8ddee3f05b3424ed1f92f
# the cluster's version (rke2_version in homestead)
KUBERNETES_VERSION=1.34.13
CRD_SCHEMAS=https://raw.githubusercontent.com/datreeio/CRDs-catalog/a156431e79b70bc42c4a280a90abc1d5f1045e69

# git bash needs windows paths for volumes, and has to leave the container's paths alone
export MSYS_NO_PATHCONV=1
repo=$(pwd -W 2>/dev/null || pwd)

kubeconform() {
  docker run --rm -i "$KUBECONFORM_IMAGE" -strict -summary \
    -kubernetes-version "$KUBERNETES_VERSION" \
    -schema-location default \
    -schema-location "$CRD_SCHEMAS/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json"
}

while IFS= read -r file; do
  dir=$(dirname "$file")
  echo "== $dir"
  docker run --rm -v "$repo:/repo:ro" "$KUSTOMIZE_IMAGE" build "/repo/$dir" | kubeconform
done < <(git ls-files --cached --others --exclude-standard '*kustomization.yml')

# kubeconform can't see inside a resourceset, so render what it makes and check that too
while IFS= read -r file; do
  echo "== $file (rendered)"
  docker run --rm -v "$repo:/repo:ro" "$FLUX_OPERATOR_CLI_IMAGE" build resourceset -f "/repo/$file" | kubeconform
done < <(git ls-files --cached --others --exclude-standard '*.yml' | xargs grep -l '^kind: ResourceSet$')
