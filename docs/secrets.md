# secrets

secrets are encrypted with [sops](https://getsops.io/) and an age key. the public key lives here, in `.sops.yaml`. the private key stays in homestead, which hands it to flux.

run `sops` from homestead's runner, with the private key available to it.

## first-time setup

the proxmox csi plugin can't start without its token, and everything after it waits. so do this before the first deploy.

1. add `.sops.yaml` to the repo root, with your public key:

   ```yaml
   creation_rules:
     - path_regex: \.sops\.yml$
       encrypted_regex: ^(data|stringData)$
       age: <your age public key>
   ```

2. create the secret. `sops edit` opens an editor and encrypts when you save, so the token never lands in the repo in plain text:

   ```bash
   sops edit infrastructure/controllers/proxmox-csi/values.sops.yml
   ```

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
             # true if proxmox still has its self-signed certificate
             insecure: true
             token_id: kubernetes-csi@pve!csi
             token_secret: <the token>
             # same as csi_region
             region: <proxmox cluster name>
   ```

3. add `values.sops.yml` to [its kustomization.yml](../infrastructure/controllers/proxmox-csi/kustomization.yml).

## adding another secret

name it `<something>.sops.yml`, create it with `sops edit`, and list it in the `kustomization.yml` next to it.
