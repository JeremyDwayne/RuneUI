#!/usr/bin/env bash
# Builds the mod.io submission zip, runeui-<version digits>.zip, from a git ref (HEAD by default) and checks it
# holds only what the client loads: main.lua and plugin.json at the top level, src/ and resources/. Prints the
# zip's path on its last line. Usage: tools/build-zip.sh [ref]
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

ref="${1:-HEAD}"
version=$(git show "$ref:plugin.json" | jq -r .version)
if [[ ! "$version" =~ ^[0-9]+(\.[0-9]+)*$ ]]; then
  echo "plugin.json version '$version' must be digits and full stops" >&2
  exit 1
fi
zip="runeui-${version//./}.zip"
rm -f "$zip"
trap 'rm -f "$zip"' ERR
git archive --format=zip -o "$zip" "$ref" main.lua plugin.json src resources

listing=$(unzip -Z1 "$zip")
stray=$(grep -Ev '^(main\.lua|plugin\.json|src/.*\.lua|src/|resources/.*\.png|resources/)$' <<<"$listing" || true)
if [[ -n "$stray" ]]; then
  echo "The zip holds files the client does not load:" >&2
  echo "$stray" >&2
  exit 1
fi
for required in main.lua plugin.json; do
  grep -qx "$required" <<<"$listing" || { echo "The zip lacks $required at its top level" >&2; exit 1; }
done

echo "$listing"
echo "$zip"
