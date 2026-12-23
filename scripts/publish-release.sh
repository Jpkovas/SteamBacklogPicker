#!/usr/bin/env bash
# Publishes the packages of the three platforms together. It never changes a release that is already public.
# Use, from the root of the repository: bash scripts/publish-release.sh vMAJOR.MINOR.PATCH <folder with windows, macos and linux>
set -euo pipefail

TAG="${1:-}"
PACKAGES="${2:-}"
[[ "$TAG" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ && -d "$PACKAGES" ]] || { echo "Use: $0 vMAJOR.MINOR.PATCH <folder with windows, macos and linux>" >&2; exit 1; }
VERSION="${TAG#v}"
NOTES="docs/releases/$TAG.md"

for platform in windows macos linux; do
  (cd "$PACKAGES/$platform" && shasum -a 256 --check ./*.sha256)
done
for file in "$NOTES" \
  "$PACKAGES/windows/SteamBacklogPicker-$VERSION-win-x64.zip" \
  "$PACKAGES"/macos/SteamBacklogPicker-"$VERSION"-macos-*.zip \
  "$PACKAGES/linux/SteamBacklogPicker-$VERSION-linux-x64.AppImage" \
  "$PACKAGES/linux/linux-appimage-update.json"; do
  [[ -f "$file" ]] || { echo "Missing: $file" >&2; exit 1; }
done

ASSETS=()
while IFS= read -r -d '' file; do ASSETS+=("$file"); done < <(
  find "$PACKAGES/windows" "$PACKAGES/macos" "$PACKAGES/linux" -maxdepth 1 -type f \
    \( -name '*.zip' -o -name '*.AppImage' -o -name '*.sha256' -o -name linux-appimage-update.json \) -print0)

# The packages meet in a draft, so nobody ever sees half a release.
IS_DRAFT="$(gh release list --json tagName,isDraft --jq ".[] | select(.tagName == \"$TAG\") | .isDraft")"
case "$IS_DRAFT" in
  "") gh release create "$TAG" "${ASSETS[@]}" --verify-tag --draft \
    --title "Steam Backlog Picker $VERSION" --notes-file "$NOTES" ;;
  true) gh release upload "$TAG" "${ASSETS[@]}" --clobber ;;
  *) echo "$TAG is already public; refusing to replace its packages." >&2; exit 1 ;;
esac
gh release edit "$TAG" --draft=false --latest
