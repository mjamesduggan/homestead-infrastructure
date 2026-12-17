# tenants

every app in [homestead-apps](https://github.com/mjamesduggan/homestead-apps) is a tenant. [tenants/apps.yml](../tenants/apps.yml) gives each one:

- a namespace named after it
- a copy of `flux-runtime-info`
- a `flux` service account, with `admin` on that namespace only
- a `GitRepository` for homestead-apps, and a `Kustomization` that deploys the app's folder into its namespace as that service account

## adding a tenant

1. add `- tenant: <name>` to the inputs in [tenants/apps.yml](../tenants/apps.yml). the name has to match the app's folder in homestead-apps.
2. if it keeps data that outlives the cluster, make `tenants/<name>/storage.yml` with its volumes, and list the folder in [tenants/kustomization.yml](../tenants/kustomization.yml). copy [plex's](../tenants/plex/storage.yml). set `claimRef` so only that app's claim can bind each volume. a proxmox disk also has to be in homestead's disk list.
3. run `bash scripts/validate.sh` and open a pr.

merge this before the app's own pr. until then, flux has nowhere to deploy it.

## what an app can't do

- make cluster-wide things: namespaces, volumes, storage classes, crds. those go here.
- use sops secrets yet: the age key stays in `flux-system`.
