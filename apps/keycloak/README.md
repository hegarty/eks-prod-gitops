# keycloak

DevMoto identity provider (shop_docs ADR-0019; configuration, images and runbooks in
`hegarty/shop_keycloak`).

```
base/      runtime: Deployment (2 replicas, AZ spread, probes, PDB), NodePort Service,
           TargetGroupBinding (persistent Terraform ALB), CiliumNetworkPolicies
           (default-deny + allow-list), reconciler Job, ServiceMonitor
prod/      namespace keycloak,          https://auth.devmoto.us,          target group kc-prod
staging/   namespace keycloak-staging,  https://auth.staging.devmoto.us,  target group kc-staging
```

No secret is in this tree. `KC_LAUNCH_SECRETS` names Secrets Manager IDs, and
`kc-launch` reads them through Pod Identity when the process starts. Identity data
(PostgreSQL), secrets and the public hostname (ALB, DNS, certificate) live outside the
cluster, so pruning this tree loses nothing.

## Wiring
`keycloak-staging.yaml` and `devmoto-staging.yaml` are listed in
`clusters/eks-prod/kustomization.yaml` (steps 1 and 2 below; the bootstrap run is off
again). `keycloak-prod.yaml` is listed too (step 3, bootstrap run), with the digests that passed
staging verification. Production namespace is `keycloak`; staging is `keycloak-staging`. The first deployment follows `shop_keycloak` docs/operations.md §1:

1. PR: set the staging image tags and digests, and uncomment `reconcile-bootstrap.yaml`.
   Add `keycloak-staging.yaml` to the cluster kustomization.
2. PR: comment out `reconcile-bootstrap.yaml`, then add `devmoto-staging.yaml`.
3. After `make verify-postdeploy` passes on staging: repeat for prod.
4. Last: include `../components/portfolio-oidc` in the production app (see that
   component's comment for preconditions).

## Promotion
Staging first (tag **and** digest, for both images), then run `make verify-postdeploy`
(GitHub workflow `postdeploy-staging`), then the same digests for prod. The reconciler
image digest is the realm-configuration revision. A new digest replaces and re-runs the
Job, because the Flux Kustomization has `force: true`.
