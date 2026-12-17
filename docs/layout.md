# how it's laid out

- [clusters/homestead/](../clusters/homestead/): where flux starts. it holds flux's own config and points at everything else.
- [infrastructure/controllers/](../infrastructure/controllers/): the storage drivers and metallb.
- [infrastructure/configs/](../infrastructure/configs/): settings that need a controller running first, like metallb's address pool.
- [tenants/](../tenants/): a namespace for each app, the access its deploys get, and anything cluster-wide it needs, like its volumes. see [tenants](tenants.md).

they deploy in that order, and each step waits for the one before to be healthy.

## multi-tenancy

flux runs with [multi-tenancy lockdown](https://fluxcd.io/flux/installation/configuration/multitenancy/) on:

- everything here runs as flux's own controllers, so it can change anything in the cluster. platform `Kustomization`s and `HelmRelease`s live in `flux-system` and say which service account they use (`kustomize-controller`, `helm-controller` or `flux-operator`). a release installs into another namespace with `targetNamespace`.
- each app's deploys run as the `flux` service account in the app's own namespace, which can only touch that namespace.
- nothing can point at an object in another namespace.

## values from homestead

this repo is public, so anything specific to the box is a `${placeholder}`. homestead puts the real values in the `flux-runtime-info` configmap and flux fills them in. each app namespace gets its own copy.

| key | what it is |
|---|---|
| `nfs_server` | the nfs vm's address |
| `load_balancer_range` | addresses metallb can hand out, as `first-last` |
| `csi_region` | the proxmox cluster's name |
| `csi_zone` | the proxmox node's name, exact case |

a missing key turns into an empty string, not an error, so check these first if something looks off.

## storage

| storage class | good for |
|---|---|
| `nfs` | shared files, like media |
| `proxmox` | app data, especially databases |

both keep the data when a claim is deleted. for data that has to survive a cluster rebuild, use a static volume like [plex's](../tenants/plex/storage.yml).

## bumping versions

- **flux:** `version` in [flux-instance.yml](../clusters/homestead/flux-system/flux-instance.yml). the operator has to know that version, so bump the operator first. match both in homestead.
- **the flux operator:** `tag` in [flux-operator.yml](../clusters/homestead/flux-system/flux-operator.yml), and the cli image in [validate.sh](../scripts/validate.sh) to match.
- **proxmox csi:** `tag` in its `release.yml`.
- **other charts:** `version` in their `release.yml`.
- **kubernetes, for the checks:** `KUBERNETES_VERSION` in [validate.sh](../scripts/validate.sh), to match the cluster.
