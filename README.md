# eks-prod-gitops

The desired application state of the `eks-prod` cluster. [Flux](https://fluxcd.io) runs in
the cluster and keeps it matched to this repo's `main`: **merging here is deploying.**

Why it's built this way:
[`shop_docs` ADR-0013](https://github.com/hegarty/shop_docs/blob/main/docs/adr/0013-gitops-app-deployment-with-flux.md).

## Security model — the rules this repo exists to keep

1. **No credentials in the cluster's Git path.** Flux reads this repo over public HTTPS
   with no credential. It has no Git write access, and image automation controllers are
   not installed, so a compromised cluster cannot change its own desired state.
2. **No secrets in this repo, in any form** — not plaintext, SOPS or Sealed Secrets. The
   repo is public. Apps read AWS Secrets Manager at runtime through EKS Pod Identity; this
   repo may name a secret, never hold one.
3. **Promotion is a human PR.** No CI system holds a credential that can write here.

`scripts/validate.sh` (the required `validate` check) fails a PR that renders a
`Secret`/`SealedSecret`, SOPS content, a `secretRef`, or Flux image-automation objects,
or anything that fails schema validation against Kubernetes 1.37. `trufflehog` scans
every PR as well.

**Pinned images stay pullable** (`images` workflow, `scripts/images.sh`):
- Every PR, and every push to `main`, fails if a pinned digest is no longer in ECR.
- On `main`, each pinned image is tagged `promoted-<tag>`. Rule 1 of the ECR lifecycle
  policy (eks-prod) keeps those images, so they can't be expired once they fall out of
  the newest ten `v` builds.

Background: on 2026-12-28 that expiry deleted staging's pinned image, and `lifecycle up`
stalled on `ImagePullBackOff`. The workflow uses two GitHub OIDC roles:
- the check role can only describe images;
- the tag role (`main` only) can only re-tag a manifest that already exists.

Neither can write to this repo or to the cluster.

## Layout

```
clusters/eks-prod/     # the path Flux syncs; lists everything the cluster runs
```

As apps arrive (`shop_ingestor` first):

```
clusters/eks-prod/
  infrastructure.yaml  # Flux Kustomization: shared app infra (Gateway, namespaces)
  commerce-intel.yaml  # Flux Kustomization: dependsOn infrastructure
infrastructure/
apps/commerce-intel/
  base/
  shop-ingestor/  shop-analytics/  shop-notifier/
```

### Identity (shop_docs ADR-0019)

```
apps/keycloak/{base,prod,staging}       Keycloak per environment (apps/keycloak/README.md)
apps/devmoto-staging/                   staging instance of shop-product-portfolio (OIDC)
apps/commerce-intel/components/
  portfolio-oidc/                       prepared: switches the production app to OIDC + public ALB
clusters/eks-prod/keycloak-*.yaml,
  devmoto-staging.yaml                  prepared Flux Kustomizations (not yet listed)
```

`scripts/validate.sh` also validates per-environment overlays (`apps/<app>/<env>/`).

## Where Flux itself comes from

Not from this repo. Flux is a platform add-on installed by
[`eks-lifecycle`](https://github.com/hegarty/eks-lifecycle) from
[`eks-prod`](https://github.com/hegarty/eks-prod)'s `us-east-1/eks/addons/flux_operator`
and `us-east-1/eks/addons/flux` (version pins, enabled controllers, and the sync source
pointing here). The cluster is rebuilt routinely; after every `up`, Flux re-applies this
repo by itself.

## Working with it

```bash
./scripts/validate.sh                         # same check CI runs (needs kubectl + kubeconform)
kubectl get fluxinstance -n flux-system       # Flux health
kubectl get kustomizations -A                 # what's synced, at which revision
```

- **Deploy:** PR that changes an app's image reference (tag **and** digest), merge.
  Promote staging (`apps/devmoto-staging`) along with production. The `images` check
  names any pinned digest that no longer exists.
- **Roll back:** revert that PR.
- **Pause deploys:** `kubectl -n flux-system patch kustomization <name> --type merge -p '{"spec":{"suspend":true}}'`
  (temporary — a cluster rebuild resets it; change Git for anything lasting).
