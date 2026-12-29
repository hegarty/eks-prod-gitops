# shop-ingestor

Manifests for [`shop_ingestor`](https://github.com/hegarty/shop_ingestor) (shop_docs
ADR-0021). Applied with the rest of `apps/commerce-intel` by the Flux Kustomization
`clusters/eks-prod/commerce-intel.yaml`.

Runs only the **reconciler** CronJob for now: it fills `orders` and `order_line_items`
read-only from Shopify, which shop_product_portfolio's item pages read (its ADR 0011).
The webhook receiver comes later, after the backfill.

## Preconditions (owner)
- eks-prod: `pod_identity/ingestor` (reads `commerce-intel/shopify/devmoto/ingestor` and
  `commerce-intel/db-credentials`), `ecr/shop-ingestor`, `github_push/shop_ingestor`.
- Shopify: the DevMoto-Ingestor app has `read_orders` (no `write_` scope), protected
  customer data access and Read all orders; its client ID and secret are in
  `commerce-intel/shopify/devmoto/ingestor`.
- An image from shop_ingestor's `release` job, pinned below with `newTag` and `digest`.

## First run
The first runs backfill the whole history (`shopify_stores.backfilled_at` stays empty
until one completes with no failed order). Watch it:
```
kubectl -n commerce-intel create job --from=cronjob/shop-ingestor-reconcile shop-ingestor-reconcile-manual
kubectl -n commerce-intel logs -f job/shop-ingestor-reconcile-manual -c reconcile
```
Expect `backfilling the store's whole history`, then `reconciliation complete` and
`backfill complete`. A missing scope fails at start-up and names it.

Rollback: revert the PR (the CronJob is removed; stored orders stay).
