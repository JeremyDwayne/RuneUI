#!/usr/bin/env bash
# Tags main at plugin.json's version and pushes the tag, which runs the release workflow: the checks, then a
# GitHub release with the zip tools/build-zip.sh builds. Run it on an up to date, clean main after the version
# bump has merged. Usage: tools/release.sh
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

git fetch --quiet origin main --tags
[[ "$(git branch --show-current)" == main ]] || { echo "Switch to main first" >&2; exit 1; }
[[ -z "$(git status --porcelain)" ]] || { echo "Commit or stash your changes first" >&2; exit 1; }
[[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] || { echo "main differs from origin/main" >&2; exit 1; }

tag="v$(jq -r .version plugin.json)"
if git rev-parse -q --verify "refs/tags/$tag" >/dev/null; then
  echo "$tag already exists: set a new version in plugin.json first" >&2
  exit 1
fi

grep -qF "The next release is ${tag#v}." CHANGELOG.md || { echo "CHANGELOG.md is not about $tag" >&2; exit 1; }
entry="site/src/content/changelog/${tag#v}.md"
grep -qsx "stage: release" "$entry" || { echo "$entry does not announce $tag" >&2; exit 1; }

tools/build-zip.sh >/dev/null
git tag "$tag"
git push origin "$tag"
echo "Pushed $tag. The release workflow attaches the zip to https://github.com/JeremyDwayne/RuneUI/releases/tag/$tag"
