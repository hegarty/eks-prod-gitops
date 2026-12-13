#!/usr/bin/env bash
# Validates what Flux would apply: builds every cluster entry point with
# Kustomize, checks it against the Kubernetes + CRD schemas, and enforces
# this repo's security rules (shop_docs ADR-0013). Run locally or in CI.
#
# Needs: kubectl (for `kubectl kustomize`), kubeconform.
set -euo pipefail

K8S_VERSION="${K8S_VERSION:-1.37.0}"
# Pinned commit of datreeio/CRDs-catalog (Flux and other CRD schemas).
CRD_CATALOG="https://raw.githubusercontent.com/datreeio/CRDs-catalog/89c736bdde38b5fecd0f8436ec5f3aa3679a3b86"

cd "$(dirname "$0")/.."
status=0

# Cluster entry points (what Flux applies) and app trees not yet wired into
# one (prepared for a promotion PR) are held to the same rules.
# An app tree is either one Kustomization (apps/<app>/kustomization.yaml) or
# per-environment overlays (apps/<app>/<env>/kustomization.yaml, e.g.
# apps/keycloak/{prod,staging}); bases and components are validated through
# the overlays that use them. Prepared Flux Kustomizations in clusters/*/
# that are not yet listed are validated on their own as well.
targets=()
for dir in clusters/*/ apps/*/; do
  dir="${dir%/}"
  if [[ -f "${dir}/kustomization.yaml" ]]; then
    targets+=("${dir}")
  else
    for sub in "${dir}"/*/; do
      sub="${sub%/}"
      case "$(basename "${sub}")" in base|components) continue ;; esac
      [[ -f "${sub}/kustomization.yaml" ]] && targets+=("${sub}")
    done
  fi
done

for dir in "${targets[@]}"; do
  [[ -d "${dir}" ]] || continue
  echo "==> ${dir}"
  rendered="$(kubectl kustomize "${dir}")"

  # Rule 1: no secrets in Git, in any form (plain, SOPS or sealed). Apps read
  # Secrets Manager at runtime through Pod Identity instead.
  if grep -Eq '^kind: (Secret|SealedSecret)$' <<<"${rendered}"; then
    echo "FAIL ${dir}: renders a Secret/SealedSecret - secrets never go in this repo (ADR-0013)" >&2
    status=1
  fi
  if grep -Eq '^sops:' <<<"${rendered}"; then
    echo "FAIL ${dir}: contains SOPS-encrypted content - secrets never go in this repo (ADR-0013)" >&2
    status=1
  fi

  # Rule 2: nothing may give the cluster a way to write Git or pull with a
  # credential (image automation, or a source with a secretRef).
  if grep -Eq '^kind: (ImageUpdateAutomation|ImageRepository|ImagePolicy)$' <<<"${rendered}"; then
    echo "FAIL ${dir}: Flux image automation is not allowed - promotion is a human PR (ADR-0013)" >&2
    status=1
  fi
  if grep -Eq '^\s+secretRef:' <<<"${rendered}"; then
    echo "FAIL ${dir}: a secretRef appears - the cluster's Git/OCI path must be credential-free (ADR-0013)" >&2
    status=1
  fi

  # Rule 3: schema-valid against the cluster's Kubernetes version.
  if [[ -n "${rendered}" ]]; then
    kubeconform -strict -summary \
      -kubernetes-version "${K8S_VERSION}" \
      -schema-location default \
      -schema-location "${CRD_CATALOG}/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json" \
      <<<"${rendered}" || status=1
  else
    echo "    (renders no resources)"
  fi
done

exit "${status}"
