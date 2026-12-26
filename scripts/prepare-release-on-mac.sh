#!/usr/bin/env bash
# Gathers a whole release on a Mac, for when GitHub has no macOS machine for the run of the tag. It publishes nothing.
# The Windows and Linux packages come from that run, which only makes them after their tests pass.
# Use, from the root of the repository: bash scripts/prepare-release-on-mac.sh vMAJOR.MINOR.PATCH <new folder>
set -euo pipefail

TAG="${1:-}"
OUTPUT_DIR="${2:-}"
[[ "$TAG" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ && -n "$OUTPUT_DIR" ]] || { echo "Use: $0 vMAJOR.MINOR.PATCH <new folder>" >&2; exit 1; }
[[ ! -e "$OUTPUT_DIR" ]] || { echo "Use a new folder." >&2; exit 1; }
RUN="$(gh run list --workflow release.yml --branch "$TAG" --limit 1 --json databaseId --jq '.[].databaseId')"
[[ -n "$RUN" ]] || { echo "The Release workflow never ran for $TAG." >&2; exit 1; }

download() {
  gh run download "$RUN" --name "$1" --dir "$OUTPUT_DIR/$2" || {
    echo "The run of $TAG has no $2 package, or not yet. See why: gh run view $RUN" >&2
    exit 1
  }
}

mkdir -p "$OUTPUT_DIR/source"
OUTPUT_DIR="$(cd "$OUTPUT_DIR" && pwd)"
download steambacklogpicker-windows-x64-portable windows
download linux-release-artifacts linux
gh api "repos/{owner}/{repo}/tarball/$TAG" | tar -xzf - -C "$OUTPUT_DIR/source" --strip-components 1

(cd "$OUTPUT_DIR/source" && swift test && bash scripts/package-macos-app.sh "${TAG#v}" "$OUTPUT_DIR/macos")
echo "Nothing was published. To publish: bash scripts/publish-release.sh $TAG \"$OUTPUT_DIR\""
