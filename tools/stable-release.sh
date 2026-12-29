#!/usr/bin/env bash
# The stable release entry points: create a real tag and titled draft, then
# stage the build and publish it exactly once. No command below sets draft=true
# on an existing release. Both callers share the same per-tag concurrency group.
set -euo pipefail

repo=${GITHUB_REPOSITORY:?GITHUB_REPOSITORY is required}
tag=${RELEASE_TAG:?RELEASE_TAG is required}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

assets=(
  Front_Porch_AI-Linux.AppImage
  Front_Porch_AI-Linux.deb
  Front_Porch_AI-Linux.rpm
  Front_Porch_AI_Linux.tar.gz
  Front_Porch_AI_Setup.exe
  Front_Porch_AI.pkg
)

die() { echo "::error::$*" >&2; exit 1; }

# gh release view searches published releases AND drafts. Only its explicit
# not-found result means "create"; a rate limit or auth/network error must stop.
release_json() {
  local data
  if data=$(gh release view "$tag" --repo "$repo" \
      --json id,tagName,isDraft,isPrerelease,name,body,assets 2>"$tmp/error"); then
    jq -e --arg tag "$tag" '.tagName == $tag and (.isDraft | type == "boolean")' \
      <<<"$data" >/dev/null || die "Unexpected release response for $tag"
    printf '%s' "$data"
  elif grep -qx 'release not found' "$tmp/error"; then
    printf 'null'
  else
    cat "$tmp/error" >&2
    die "Could not determine release state for $tag"
  fi
}

# Resolve the real remote tag, including annotated tags. A pending tag on a
# draft is not sufficient: Actions must be able to dispatch on the git ref.
tag_commit() {
  local ref type sha depth=0
  if ref=$(gh api "repos/$repo/git/ref/tags/$tag" 2>"$tmp/error"); then
    ref=$(jq -ec '.object' <<<"$ref")
  elif grep -q '(HTTP 404)' "$tmp/error"; then
    return 0
  else
    cat "$tmp/error" >&2
    die "Could not determine tag ref for $tag"
  fi
  while :; do
    type=$(jq -er '.type' <<<"$ref")
    sha=$(jq -er '.sha' <<<"$ref")
    [[ "$sha" =~ ^[0-9a-f]{40}$ ]] || die "Unexpected tag object SHA"
    case "$type" in
      commit) printf '%s' "$sha"; return ;;
      tag)
        depth=$((depth + 1))
        [[ "$depth" -le 10 ]] || die "Too many annotated tag objects"
        ref=$(gh api "repos/$repo/git/tags/$sha" --jq '.object') ;;
      *) die "Tag $tag does not refer to a commit" ;;
    esac
  done
}

new_tag() {
  gh api "repos/$repo/git/refs" -f ref="refs/tags/$tag" -f sha="$1" >/dev/null
}

assert_tag() {
  [[ "$(tag_commit)" == "$1" ]] || die "Tag $tag no longer points at the expected commit; refusing to publish"
}

cut() {
  [[ "$tag" =~ ^[vV][0-9]+\.[0-9]+\.[0-9]+$ ]] || die "Tag must be strict vX.Y.Z"
  local target=${RELEASE_TARGET:?RELEASE_TARGET is required} sha actual release title
  title=${RELEASE_TITLE:-$tag}
  sha=$(gh api "repos/$repo/commits/$target" --jq .sha)
  [[ "$sha" =~ ^[0-9a-f]{40}$ ]] || die "Could not resolve target commit"
  release=$(release_json)
  actual=$(tag_commit)

  if [[ "$release" != null ]] && jq -e '.isDraft == false' <<<"$release" >/dev/null; then
    [[ "$actual" == "$sha" ]] || die "Release $tag is already public. Never move its tag; cut a new version instead."
    echo "Release $tag is already public at $sha; left untouched."
    return
  fi

  if [[ -z "$actual" ]]; then
    new_tag "$sha"
  elif [[ "$actual" != "$sha" ]]; then
    # A broken build may need a new workflow at the tag. Make that decision
    # explicit, and allow it only while the existing release is still a draft.
    [[ "$release" != null && "${RELEASE_RETARGET_DRAFT:-false}" == true ]] ||
      die "Tag $tag already exists at another commit; only an existing draft can be explicitly retargeted."
    local draft_id
    draft_id=$(jq -er '.id' <<<"$release")
    release=$(release_json)
    jq -e --arg id "$draft_id" '.isDraft and .id == $id' <<<"$release" >/dev/null ||
      die "The draft changed; refusing to retarget it"
    gh api -X PATCH "repos/$repo/git/refs/tags/$tag" \
      -f sha="$sha" -F force=true >/dev/null
  fi
  assert_tag "$sha"

  if [[ "$release" == null ]]; then
    gh release create "$tag" --repo "$repo" --verify-tag --draft --title "$title" --notes ""
    release=$(release_json)
    jq -e --arg title "$title" '.isDraft and .name == $title' <<<"$release" >/dev/null ||
      die "Could not verify newly created titled draft"
    echo "Created $tag at $sha; release is still a draft."
  else
    echo "Reusing the existing draft for $tag; title, notes and assets unchanged."
  fi
  echo "Next: dispatch release.yml with ref='$tag' to build and publish."
}

prepare_notes() {
  local source="docs/main.md" body
  [[ -f "$source" ]] || die "No release notes file at $source"
  # A prior release's non-blank notes are not the changelog for this tag.
  body=$(awk -v tag="$tag" '
    /^## / {
      if (seen) exit
      seen=1
      if (tolower($2) != tolower(tag)) exit 2
      next
    }
    seen { print }
    END { if (!seen) exit 2 }
  ' "$source") || die "First section of $source is not for $tag"
  grep -q '[^[:space:]]' <<<"$body" || die "No release notes found for $tag"
  printf '%s' "$body" > "$tmp/notes"
  # Direct tag pushes use the checked-in heading as their display name so the
  # first notification is complete even without a separate Cut Release.
  awk '/^## / { print substr($0, 4); exit }' "$source" > "$tmp/title"
}

verify_local_assets() {
  local name size
  for name in "${assets[@]}"; do
    [[ -f "$name" ]] || die "Build artifact MISSING: $name"
    size=$(wc -c < "$name")
    [[ "$size" -ge 1000000 ]] || die "Build artifact SUSPICIOUSLY SMALL (${size} bytes): $name"
  done
}

# Check the release itself, not just action success: uploads may omit files
# without failing. For a draft also require bytes matching this run, so an
# older draft's leftover asset cannot satisfy verification after a retarget.
verify_release_assets() {
  local release=$1 compare=$2 name size local_size
  for name in "${assets[@]}"; do
    size=$(jq -er --arg name "$name" '
      [.assets[] | select(.name == $name and .state == "uploaded") | .size]
      | if length == 1 and (.[0] | type == "number") then .[0] else empty end
    ' <<<"$release") || die "Release asset MISSING or not uploaded: $name"
    [[ "$size" -ge 1000000 ]] || die "Release asset SUSPICIOUSLY SMALL (${size} bytes): $name"
    if [[ "$compare" == true ]]; then
      local_size=$(wc -c < "$name")
      [[ "$size" -eq "$local_size" ]] || die "Release asset size differs from build artifact: $name"
    fi
  done
  echo "Verified all ${#assets[@]} installers on the release."
}

verify_public_release() {
  local release=$1
  jq -e '
    .isDraft == false and
    (.body | type == "string" and test("[^[:space:]]")) and
    (.body | startswith("Build in progress") | not)
  ' <<<"$release" >/dev/null ||
    die "Existing public release is incomplete; inspect it manually without changing its draft state"
  verify_release_assets "$release" false
}

publish() {
  local sha=${RELEASE_COMMIT:?RELEASE_COMMIT is required}
  local release release_id
  [[ "$tag" =~ ^[vV][0-9]+(\.[0-9]+){2,}$ ]] || die "Invalid stable release tag"
  [[ "$sha" =~ ^[0-9a-f]{40}$ ]] || die "Invalid build commit SHA"
  assert_tag "$sha"
  prepare_notes
  verify_local_assets

  release=$(release_json)
  if [[ "$release" != null ]] && jq -e '.isDraft == false' <<<"$release" >/dev/null; then
    # A retry might be needed for downstream package publication. Leave the
    # already-public release and any maintainer-edited title/body/assets alone.
    verify_public_release "$release"
    echo "Release $tag is already public and complete; left untouched."
    return
  fi

  if [[ "$release" == null ]]; then
    # Direct tag pushes don't run Cut Release; initialize a draft here too.
    gh release create "$tag" --repo "$repo" --verify-tag --draft --title "$(cat "$tmp/title")" --notes ""
    release=$(release_json)
  fi
  jq -e '.isDraft' <<<"$release" >/dev/null || die "Expected an unpublished draft"
  release_id=$(jq -er '.id' <<<"$release")

  # A retry replaces assets only on the draft. Omit title entirely to preserve
  # the human-selected name; never re-draft an existing release.
  gh release edit "$tag" --repo "$repo" --notes-file "$tmp/notes"
  release=$(release_json)
  jq -e --arg id "$release_id" '.isDraft and .id == $id' <<<"$release" >/dev/null ||
    die "Draft changed during staging"
  gh release upload "$tag" "${assets[@]}" --repo "$repo" --clobber

  # Fail closed before the single public transition. Verify the changelog and
  # every asset after staging, and recheck that the tag still identifies this
  # exact build. All downstream package jobs depend on this job succeeding.
  release=$(release_json)
  jq -e --arg id "$release_id" --rawfile notes "$tmp/notes" \
    '.isDraft and .id == $id and .body == $notes' <<<"$release" >/dev/null ||
    die "Draft state or release notes did not verify"
  verify_release_assets "$release" true
  assert_tag "$sha"
  gh release edit "$tag" --repo "$repo" --verify-tag --draft=false
  release=$(release_json)
  jq -e --arg id "$release_id" '.isDraft == false and .id == $id' <<<"$release" >/dev/null ||
    die "Could not confirm release publication"
  echo "Published the verified release $tag."
}

case "${1:-}" in
  cut) cut ;;
  publish) publish ;;
  *) die "Usage: $0 cut|publish" ;;
esac
