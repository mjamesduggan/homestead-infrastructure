# secrets

this repo is public, so secrets go in encrypted with [sops](https://getsops.io/) and an age key. the private key and the tools live in homestead: making the key, running sops and editing a secret are in [homestead's docs/secrets.md](https://github.com/mjamesduggan/homestead/blob/main/docs/secrets.md). this page is what this repo owns.

## the rules

[.sops.yaml](../.sops.yaml) encrypts any `*.sops.yml` file, and only its `data` and `stringData`, with the age public key, so metadata stays readable in diffs.

## adding a secret

- name it `<something>.sops.yml`, next to whatever uses it, and create it with `sops edit`
- list it in the `kustomization.yml` next to it
- the kustomization that applies it needs `decryption` with the `sops-age` secret, like `infrastructure-controllers` has
- check it's encrypted before committing: values are `ENC[...]`, with a `sops:` block at the bottom. `scripts/validate.sh` fails on any Secret that isn't a `*.sops.yml` or isn't encrypted.

## the secrets

### proxmox csi

`infrastructure/controllers/proxmox-csi/values.sops.yml`: the proxmox connection for the csi plugin. it has to exist before the first deploy: the plugin can't start without it, and everything after it waits. the HelmRelease reads it with `valuesFrom`, and helm merges it with the inline values (`features.provider: capmox` is already there, so don't repeat it). before encryption:

```yaml
apiVersion: v1
kind: Secret
metadata:
  name: proxmox-csi-values
  namespace: flux-system
stringData:
  values.yaml: |
    config:
      clusters:
        - url: https://<proxmox address>:8006/api2/json
          # true while proxmox has its self-signed certificate
          insecure: true
          token_id: kubernetes-csi@pve!csi
          token_secret: <the csi token>
          # the pvecm cluster name, same as csi_region
          region: <proxmox cluster name>
```

`token_id` and `token_secret` are the csi user's token, made by hand in homestead's docs/proxmox-setup.md.
