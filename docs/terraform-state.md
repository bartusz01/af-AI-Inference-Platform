# Terraform remote state

Terraform state lives in Azure Blob Storage, in its own resource group
`rg-afinf-tfstate`. That group is never destroyed per session, and the kill
switch only deletes `rg-afinf-platform*`.

## Bootstrap (owner runs once)

```bash
export AZURE_SUBSCRIPTION_ID=<personal free-trial subscription id>
scripts/bootstrap-state.sh
```

The script sources the subscription guard first. It creates the resource group,
a `Standard_LRS` storage account (`stafinftf` plus a random suffix, TLS 1.2,
no public blob access, shared keys disabled), blob versioning, 7-day blob and
container soft delete, the `tfstate` container, and the role
`Storage Blob Data Contributor` for you. Everything is tagged `project=afinf`.
It then writes `infra/terraform/backend.hcl` (git-ignored). Running it again
reuses what exists.

## State keys per layer

Each layer has its own state file, so a layer can be applied or destroyed on its
own:

| Layer | Key |
|---|---|
| `foundation` | `foundation.tfstate` |
| `platform` | `platform.tfstate` |

The layers come in issues 04 and 05. Select the key at init:

```bash
terraform init -backend-config=../backend.hcl -backend-config="key=platform.tfstate"
```

## Why remote state

Local state is lost with the laptop, cannot be locked, and invites committing
`*.tfstate` (which can hold secrets). Remote state is shared, versioned (undo a
bad apply by restoring an older blob version), and soft delete protects against
accidental deletion.

## Why no keys

The account has `allowSharedKeyAccess=false`. Terraform uses
`use_azuread_auth = true`, so access goes through your Entra ID login and the
`Storage Blob Data Contributor` role. There is no key to leak, rotate or paste
into a config, and access is auditable per identity.

## How locking works

The azurerm backend takes a blob lease on the state blob during `plan`/`apply`.
A second run sees the lease and fails with "state blob is already locked". The
lease is released when the run ends.

## Recover from a stuck lock

A crashed or killed run can leave the lease behind. First make sure nobody is
actually running Terraform. Then either:

```bash
terraform force-unlock <LOCK_ID>      # the ID is printed in the error message
```

or break the lease directly:

```bash
az storage blob lease break --account-name <account> --container-name tfstate \
  --blob-name <layer>.tfstate --auth-mode login
```

If the state itself is damaged, restore an earlier blob version in the portal
or with `az storage blob` using the version id.

## What I would add for a real client

- A separate subscription for state, with its own access control.
- A private endpoint on the storage account, with public network access off.
- CI with OIDC (workload identity federation) instead of a person's login.
- State encryption with a customer-managed key (CMK) in Key Vault.
