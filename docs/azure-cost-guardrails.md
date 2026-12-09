# Azure cost guardrails

The goal is to never spend real money. Two protections: a script guard and the portal settings below.

## Script guard

`scripts/lib/azure-guard.sh` defines `require_personal_subscription`. It compares `AZURE_SUBSCRIPTION_ID` with `az account show --query id -o tsv` and aborts on a mismatch or if the variable is unset. It prints only the last 4 characters of an id.

Rule: every Azure script sources the guard and calls `require_personal_subscription` as its first action (see `docs/guardrails.md`).

```bash
export AZURE_SUBSCRIPTION_ID="<free-trial subscription id>"
source scripts/lib/azure-guard.sh
require_personal_subscription
```

## See remaining credit and days left

1. Azure portal, search **Subscriptions**, open the free-trial subscription.
2. On the **Overview** page, the banner shows the remaining credit and the days left.
3. **Cost Management + Billing**, **Cost analysis** shows spending per resource group.

## Confirm the spending limit is on

1. Portal, **Subscriptions**, open the free-trial subscription.
2. The overview or the banner shows whether the spending limit is on. Free trials have it on by default.
3. While it is on, Azure disables resources when the credit runs out instead of charging a card.

**Do not upgrade to pay-as-you-go.** Upgrading removes the spending limit, and from then on usage beyond the credit is billed to the card. The spending limit cannot be turned back on afterwards.

## Budgets at about $25, $50 and $100

Portal (primary path):

1. **Cost Management + Billing**, **Cost Management**, **Budgets**, **Add**.
2. Scope: the free-trial subscription only.
3. Create three budgets, with amounts of about 25, 50 and 100 (your billing currency). Reset period: monthly.
4. For each, add an alert condition at 100% of actual cost (and optionally 80%), with your email as the recipient.

Optional CLI (**unverified**, may not work on a free trial):

```bash
az consumption budget create --budget-name afinf-25 --amount 25 \
  --category cost --time-grain monthly \
  --start-date 2026-12-01 --end-date 2027-12-01
```

Budgets only send alerts. They do not stop spending. The spending limit and `terraform destroy` do.

## Cost drivers

Prices change by region and date. Check every item in the [Azure pricing calculator](https://azure.microsoft.com/pricing/calculator/) before applying.

| Driver | Why it costs | Notes |
|---|---|---|
| Node VMs | Billed per hour while running | Biggest driver. Destroy at end of session. |
| Standard Load Balancer + public IP | Hourly fee plus data processed | Created by AKS. |
| Managed disks | Billed while they exist, even if the VM is stopped | OS disks of nodes, PVCs. |
| ACR Basic | Daily fee | Small, but runs all day. |
| Private endpoints | Hourly fee plus data processed | Tier B only. |
| Key Vault | Per operation | Very small at this scale. |

## End of session checklist

- [ ] `terraform destroy` for the platform.
- [ ] `az group list -o table`: only the foundation and state groups remain (no `rg-afinf-platform*`).
- [ ] If anything is left over, run `scripts/azure-kill-switch.sh` (owner-run). It lists what it will delete and asks you to type each group name.
- [ ] Check remaining credit in the portal.
