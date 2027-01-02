# shop-advertising

Manifests for [`shop_advertising`](https://github.com/hegarty/shop_advertising)
(shop_docs ADR-0022 and amendment 1): the `/ads` dashboard at
`https://app.devmoto.us/ads` and the hourly `shop-advertising-sync` CronJob.

## First release (owner)

Prerequisites, in order:
1. eks-prod `feat/advertising-dashboard` applied: the Pod Identity role reads the DB,
   OIDC client and settings secrets; the `ads-prod` edge route exists.
2. The settings secret `commerce-intel/shop-advertising/devmoto` created and imported
   (commands in eks-prod `secrets/advertising_devmoto`).
3. shop_keycloak `feat/ads-roles` promoted (redirect URIs, `ads_viewer` /
   `ads_approver`), and at least one person in `devmoto-ads-approvers`.
4. An image in ECR (shop_advertising's release job).

One PR: set `newTag` **and** `digest` in `kustomization.yaml`, and add
`- shop-advertising` to `apps/commerce-intel/kustomization.yaml`.

Launching starts with `LAUNCH_ENABLED: "false"`: check the pages, then flip it to
`"true"` in its own PR. Rollback: revert the PR. Pausing in the Google Ads console
always works, whatever state this deployment is in.
