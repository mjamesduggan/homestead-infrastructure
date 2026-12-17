#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

KUSTOMIZE_IMAGE=registry.k8s.io/kustomize/kustomize:v5.8.3@sha256:429eda4a1c76a7de458d0c4ca3ded9b5d764899ff6bdaeccc1d98b1b6ee873e4
KUBECONFORM_IMAGE=ghcr.io/yannh/kubeconform:v0.8.0@sha256:faffaf43f95aa6425306e1ab8d6fcad72acb9049158f38e574c085ea1ec0f64e
# same version as sops in homestead's runner
SOPS_IMAGE=ghcr.io/getsops/sops:v3.13.3@sha256:857f5a151ac0b2bfc55c1e4e5581d66fb8e268e4d106b38e74191f3bac9d58ea
# same version as the flux operator in clusters/homestead/flux-system
FLUX_OPERATOR_CLI_IMAGE=ghcr.io/controlplaneio-fluxcd/flux-operator-cli:v0.64.0@sha256:6c5eaa7f5a493e333cf513483d279909403b27fe21d8ddee3f05b3424ed1f92f
# the cluster's version (rke2_version in homestead)
KUBERNETES_VERSION=1.34.13
CRD_SCHEMAS=https://raw.githubusercontent.com/datreeio/CRDs-catalog/a156431e79b70bc42c4a280a90abc1d5f1045e69

# git bash needs windows paths for volumes, and has to leave the container's paths alone
export MSYS_NO_PATHCONV=1
repo=$(pwd -W 2>/dev/null || pwd)

# secrets are skipped: -strict rejects the sops metadata on encrypted ones
kubeconform() {
  docker run --rm -i "$KUBECONFORM_IMAGE" -strict -summary -skip Secret \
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

# this repo is public, so every secret has to be a *.sops.yml file, and sops has to say it's encrypted
while IFS= read -r file; do
  echo "== $file (encrypted)"
  case "$file" in
    *.sops.yml) ;;
    *) echo "$file has a Secret but isn't a *.sops.yml file"; exit 1 ;;
  esac
  docker run --rm -v "$repo:/repo:ro" "$SOPS_IMAGE" filestatus "/repo/$file" | grep -q '"encrypted":true' || { echo "$file isn't encrypted"; exit 1; }
done < <(git ls-files --cached --others --exclude-standard '*.yml' | xargs grep -l '^kind: Secret$')
