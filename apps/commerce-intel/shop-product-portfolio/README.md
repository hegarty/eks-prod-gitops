# shop-product-portfolio

Manifests for [`shop_product_portfolio`](https://github.com/hegarty/shop_product_portfolio)
(shop_docs ADR-0017). Prepared, **not yet deployed**: `apps/commerce-intel` is not
referenced from `clusters/eks-prod`.

## First release (owner)
Prerequisites: eks-prod units applied (ECR repo, two secrets, Pod Identity role); secrets
populated (read-only Shopify app credentials, operators); an image in ECR.

One PR:
1. Set `newTag` **and** `digest` in `kustomization.yaml`.
2. Add `clusters/eks-prod/commerce-intel.yaml`, a Flux `Kustomization` with
   `path: ./apps/commerce-intel`, `prune: true`, `wait: true`.

After Flux applies, run `scripts/live-smoke.sh` from the app repo (read-only).
Rollback: revert the PR. Access: `kubectl -n commerce-intel port-forward svc/shop-product-portfolio 8080:80`.
