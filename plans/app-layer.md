# the app layer

flux runs everything on homestead's cluster from two repos. this one is the platform: flux itself, the shared infrastructure, and a tenant for each app. [homestead-apps](https://github.com/mjamesduggan/homestead-apps) holds the apps, each deployed into its own namespace. plex is the first app, and the one that proves it works. homestead's side of this is in its [plans/app-layer.md](https://github.com/mjamesduggan/homestead/blob/main/plans/app-layer.md).

## where things stand

- **homestead already has:** the rke2 cluster on proxmox, built by cluster api. a storage layer outside the cluster that `down` never touches: an nfs vm whose data disk belongs to a vm that's never started, so the files outlive the cluster and the nfs vm. the proxmox csi plugin's user, role and token are made by hand (homestead's docs/proxmox-setup.md), and it was checked to make, attach and grow volumes. nodes carry the `topology.kubernetes.io/region` and `zone` labels the csi plugin needs.
- **homestead has added** `flux`, `sops` and `age` to its runner, and the age key (private key gitignored there, public key here), on its phase 2 branch.
- **homestead will add:** the app disks (see [decided](#decided)). then tofu bootstraps flux with upstream's [flux-operator-bootstrap](https://github.com/controlplaneio-fluxcd/terraform-kubernetes-flux-operator-bootstrap) module, pointed at this repo's `clusters/homestead` path. it hands in the `sops-age` secret and the box-specific values (as the `flux-runtime-info` configmap).
- **these repos:** phase 1 is built, encrypted proxmox token included. nothing deployed yet.

## the end state

```
homestead-infrastructure/
  .sops.yaml                 # age public key, encrypts *.sops.yml
  clusters/homestead/        # what the FluxInstance syncs: flux-system, then kustomizations for the rest, in order
    flux-system/             # the FluxInstance (multi-tenancy lockdown on) and the flux operator's helmrelease, so flux manages itself
  infrastructure/
    controllers/
      csi-driver-nfs/        # helmrelease + storageclass for the nfs vm
      proxmox-csi/           # helmrelease, sops-encrypted token, storageclass (Retain)
      metallb/               # helmrelease
    configs/                 # metallb's l2 pool, from flux-runtime-info
  tenants/
    apps.yml                 # resourceset: namespace, service account, access and sync for each app
    plex/                    # plex's static pvs

homestead-apps/
  plex/                      # helmrelease (plexinc/pms-docker chart), claims for its pvs, loadbalancer service
```

- the `FluxInstance` syncs `clusters/homestead` with sops decryption on, and patches its sync kustomization with `postBuild.substituteFrom` the `flux-runtime-info` configmap. homestead's tofu creates the same `FluxInstance` once, for the first install. after that this copy is the one that counts, so changing flux means a pr here. keep the two the same.
- `infrastructure/configs` waits for `infrastructure/controllers`, because metallb's pool needs the crds its chart installs. `tenants` waits for both.

## decided

- **two repos, with multi-tenancy lockdown:** the layout from flux's [flux2-multi-tenancy](https://github.com/fluxcd/flux2-multi-tenancy) example, with tenants templated by the flux operator's `ResourceSet` the way its [d2](https://github.com/controlplaneio-fluxcd/d2-fleet) reference does. the platform runs as flux's own controllers. each app runs as a service account with `admin` on its own namespace only, so an app can't touch the platform or another app.
- **metallb over kube-vip's service mode:** kube-vip already holds the control plane's vip, and metallb is independent of it, so changing the load balancer never rolls the control plane.
- **proxmox csi:**
  - run it with `features.provider: capmox`. capmox sets provider ids as `proxmox://<uuid>`, and this mode finds the vm by the node's smbios uuid.
  - its storageclass uses `reclaimPolicy: Retain`. static pvs also get the `csi.proxmox.sinextra.dev/lifecycle: keep` annotation, which only works on a pv. its token has no `Datastore.Allocate`, which is fine since it never deletes volumes.
  - the region is the proxmox cluster's name and the zone is the proxmox node's name. both come from `flux-runtime-info`.
- **nfs:** the export squashes every client to uid 1000, so files pods write and files copied in over ssh have the same owner. run plex as 1000 too.
- **app disks:** homestead's config has a list of app disks, each a name and a size, starting with `plex-config` at 20 GiB. before flux starts, homestead makes each one through proxmox's api as `vm-9999-<name>` on `local-lvm`, empty, if it isn't there already. it never recreates, resizes or deletes them, and `down` leaves them alone. the csi plugin formats a blank disk on first mount. fixed names mean the static pvs here work from the first deploy, and every rebuild binds the same disks.
- **plex's claim token** expires in minutes, so it isn't a secret worth storing. claim the server once by hand on first run. the claim lives in plex's config volume after that.
- **sizes:** everything shares one thin pool on one nvme. csi volumes start at 50 GiB in total (plex config 20). one disk means no redundancy: anything irreplaceable needs a copy off the box.

## to agree with homestead

- the `flux-runtime-info` keys: `nfs_server`, `load_balancer_range` (as `first-last`), `csi_region` and `csi_zone`.
- the app disk list: plex's config disk first, and that homestead makes the disks before flux starts.
- the `FluxInstance` yaml, so homestead's first install and this repo's copy match. its sync points at this repo.

## phases

each phase is one pr in each repo with a VERSION bump, and stops for a look before the next. they pair with homestead's phases 2 and 3.

### phase 1: the repos, with plex (homestead phase 2)

- everything in the end state above, plus pr checks in ci: `kustomize build` every path, render every `ResourceSet`, and validate it all with kubeconform, using upstream's own images, pinned.
- versions pinned (flux and the flux operator exact, charts exact, images by tag + digest), newest at least two weeks old. as of 2026-12-17 that's flux v2.10.1 and flux operator v0.64.0.
- `.sops.yaml` and the encrypted proxmox token ([docs/secrets.md](../docs/secrets.md)), made with homestead's runner and age key.
- **verify:** every path builds and passes kubeconform. nothing deploys yet.

### phase 2: live on the cluster (homestead phase 3)

homestead makes the app disks, then its tofu bootstraps flux, which syncs this repo, and through plex's tenant, homestead-apps.

- **verify:**
  - `flux get all -A` is ready, and flux has taken over its own operator and `FluxInstance`.
  - flux decrypts the proxmox token, and the csi plugin connects to proxmox with it.
  - plex's `Kustomization` runs as `plex/flux`, and that account can't change anything outside the `plex` namespace.
  - plex answers on its load balancer ip and plays media from the nfs vm.
  - the real test: homestead's `down.yml`, check proxmox still has the nfs vm and plex's config disk, `up.yml`, and plex comes back claimed, with its library and watch history.

## later

- admission policies that limit which sources a tenant can pull from, like both upstream references have.
- sops secrets for apps, each with its own key, so one app can't read another's.
