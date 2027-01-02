# shop-finance

Manifests for [`shop_finance`](https://github.com/hegarty/shop_finance): the `/finance`
page at `https://app.devmoto.us/finance`, the linked TD Bank account's balances and
transactions. It fetches from Plaid when a `finance_viewer` presses Refresh, keeps the
result in memory only, and has no database and no CronJob. It can't move money.

## First release (owner)

Prerequisites, in order:
1. shop_keycloak `feat/shop-finance` promoted (the `/finance` redirect and logout URIs).
2. The session secret created by hand (command in eks-prod
   `secrets/finance_devmoto`), then eks-prod `feat/shop-finance` applied: ECR, the push
   role, the three secrets imported, the Pod Identity role, the `finance-prod` edge
   route. eks-lifecycle `feat/shop-finance` merged (retain entries).
3. An image in ECR (shop_finance's release job, after its PR merges).

One PR: set `newTag` **and** `digest` in `kustomization.yaml`, and add `- shop-finance`
to `apps/commerce-intel/kustomization.yaml`.

Check: sign in at `https://app.devmoto.us/finance/` as a member of
`devmoto-finance-viewers`, press Refresh, and compare with TD's activity view. Anyone
without `finance_viewer` gets "No access". Rollback: revert the PR.
