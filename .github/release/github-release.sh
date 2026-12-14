#!/usr/bin/env bash
# github-release.sh <notes> <file>...: mirrors a published stable release to
# GitHub: creates the release for FURITEN_RELEASE_TAG (which tag-release.sh
# pushed) with the hand-written notes and the release's files (the DMG, the
# Linux tarball and, when signed, the Windows zip). The DMG is attached as
# Furiten-<version>.dmg; the others keep their names. A rerun leaves an
# existing release alone. Runs gh only, with the job's GITHUB_TOKEN.
. "$(dirname "$0")/lib.sh"

notes=$1
shift
: "${FURITEN_RELEASE_TAG:?Set FURITEN_RELEASE_TAG}"
: "${FURITEN_VERSION:?Set FURITEN_VERSION}"
[ -s "$notes" ] || die "Missing release notes $notes."
[ $# -gt 0 ] || die "Usage: github-release.sh <notes> <file>..."
if gh release view "$FURITEN_RELEASE_TAG" --repo "$GITHUB_REPOSITORY" > /dev/null 2>&1; then
  echo "GitHub release $FURITEN_RELEASE_TAG already exists."
  exit 0
fi
staged=$(mktemp -d)
trap 'rm -rf "$staged"' EXIT
assets=()
for file in "$@"; do
  [ -f "$file" ] || die "Missing $file."
  name=$(basename "$file")
  if [ "$name" = "Furiten-$FURITEN_VERSION-macos-arm64.dmg" ]; then name="Furiten-$FURITEN_VERSION.dmg"; fi
  cp "$file" "$staged/$name"
  assets+=("$staged/$name")
done
gh release create "$FURITEN_RELEASE_TAG" --repo "$GITHUB_REPOSITORY" --verify-tag \
  --title "Furiten $FURITEN_VERSION" --notes-file "$notes" "${assets[@]}"
