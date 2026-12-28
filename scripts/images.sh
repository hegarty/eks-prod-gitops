#!/usr/bin/env bash
# Pinned images (shop_docs ADR-0013): every image this repo pins from the
# platform's ECR registry is listed with newName + newTag + digest in a
# kustomization.yaml under apps/.
#
#   scripts/images.sh list      print "<repository> <tag> <digest> <file>" per pin
#   scripts/images.sh check     fail unless every pinned digest exists in ECR
#   scripts/images.sh protect   tag every pinned image "promoted-<tag>"
#
# Why: the ECR lifecycle policy keeps only the newest ten "v" builds, and
# deleted staging's pinned image (2026-12-28); the pod could not be pulled
# on the recreated cluster and lifecycle up stalled. Rule 1 of the policy
# (eks-prod) keeps every image tagged "promoted-", which `protect` adds when
# a promotion lands on main, and `check` refuses a PR that pins a digest ECR
# no longer has.
#
# Needs: aws CLI with credentials that can describe (check) or read and
# put images (protect) in the pinned repositories.
set -euo pipefail

REGISTRY="${REGISTRY:-868150784168.dkr.ecr.us-east-1.amazonaws.com}"
cd "$(dirname "$0")/.."

pins() {
  # One images: entry is "- name:" followed by newName/newTag/digest.
  find apps -name kustomization.yaml -print0 | sort -z | while IFS= read -r -d '' f; do
    awk -v f="$f" -v reg="$REGISTRY/" '
      function emit() { if (name ~ "^" reg && digest != "") print substr(name, length(reg) + 1), tag, digest, f; name = tag = digest = "" }
      /^[[:space:]]*- name:/   { emit() }
      /^[[:space:]]*newName:/ { name = $2 }
      /^[[:space:]]*newTag:/  { tag = $2 }
      /^[[:space:]]*digest:/  { digest = $2 }
      END { emit() }' "$f"
  done
}

case "${1:-}" in
list)
  pins
  ;;
check)
  status=0 n=0
  while read -r repo tag digest file; do
    n=$((n + 1))
    if aws ecr describe-images --repository-name "$repo" --image-ids imageDigest="$digest" >/dev/null 2>err.txt; then
      echo "ok   $repo@$digest ($tag) in $file"
    else
      echo "FAIL $repo@$digest ($tag) in $file is not in ECR: $(grep -v "^$" err.txt | tail -n1)" >&2
      status=1
    fi
  done < <(pins)
  rm -f err.txt
  [[ $n -gt 0 ]] || { echo "FAIL no pinned images found" >&2; exit 1; }
  exit $status
  ;;
protect)
  status=0
  # The same image can be pinned in several places; tag each digest once.
  while read -r repo tag digest; do
    want="promoted-${tag}"
    tags="$(aws ecr describe-images --repository-name "$repo" --image-ids imageDigest="$digest" \
      --query 'imageDetails[0].imageTags' --output text)" || { echo "FAIL $repo@$digest is not in ECR" >&2; status=1; continue; }
    if grep -qw -- "$want" <<<"$tags"; then
      echo "ok   $repo@$digest already tagged $want"
      continue
    fi
    # Re-tag the existing manifest (no new content): read it back, put it
    # under the extra tag. Tags are immutable, so this cannot move a tag.
    aws ecr batch-get-image --repository-name "$repo" --image-ids imageDigest="$digest" \
      --accepted-media-types application/vnd.docker.distribution.manifest.v2+json \
        application/vnd.oci.image.manifest.v1+json application/vnd.oci.image.index.v1+json \
        application/vnd.docker.distribution.manifest.list.v2+json \
      --query 'images[0].[imageManifestMediaType,imageManifest]' --output json >img.json
    media="$(python3 -c 'import json,sys; print(json.load(open("img.json"))[0])')"
    python3 -c 'import json,sys; sys.stdout.write(json.load(open("img.json"))[1])' >manifest.json
    if aws ecr put-image --repository-name "$repo" --image-tag "$want" --image-digest "$digest" \
      --image-manifest-media-type "$media" --image-manifest file://manifest.json >/dev/null; then
      echo "tag  $repo@$digest as $want"
    else
      echo "FAIL could not tag $repo@$digest as $want" >&2
      status=1
    fi
  done < <(pins | awk '!seen[$1" "$3]++ { print $1, $2, $3 }')
  rm -f img.json manifest.json
  exit $status
  ;;
*)
  echo "usage: $0 list|check|protect" >&2
  exit 2
  ;;
esac
