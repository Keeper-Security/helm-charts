#!/usr/bin/env bash
# Bump the keeper-gateway chart to a new Gateway release.
#
# Usage: bump-keeper-gateway.sh <gateway-version>
#
# Sets appVersion to <gateway-version>, bumps the chart patch version, rewrites the
# artifacthub.io/changes note and syncs the README chart table. Prints the new chart
# version on stdout. Exits 3 without changing anything when the chart already
# deploys <gateway-version> or a newer one.
set -euo pipefail

new_app="${1:?usage: bump-keeper-gateway.sh <gateway-version>}"
chart=charts/keeper-gateway/Chart.yaml
readme=README.md

if ! [[ "$new_app" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "::error::'$new_app' is not a release version (X.Y.Z)" >&2
  exit 2
fi

cur_app=$(sed -n 's/^appVersion: "\{0,1\}\([^"]*\)"\{0,1\}$/\1/p' "$chart")
cur_chart=$(sed -n 's/^version: //p' "$chart")
if [ -z "$cur_app" ] || [ -z "$cur_chart" ]; then
  echo "::error::could not read version/appVersion from $chart" >&2
  exit 2
fi

newest=$(printf '%s\n%s\n' "$cur_app" "$new_app" | sort -V | tail -n1)
if [ "$cur_app" = "$new_app" ] || [ "$newest" = "$cur_app" ]; then
  echo "Chart already deploys $cur_app; nothing to do for $new_app" >&2
  exit 3
fi

IFS=. read -r major minor patch <<<"$cur_chart"
new_chart="${major}.${minor}.$((patch + 1))"

tmp=$(mktemp)
awk -v chart="$new_chart" -v app="$new_app" '
  /^version: /    { print "version: " chart; next }
  /^appVersion: / { print "appVersion: \"" app "\""; next }
  /^  artifacthub.io\/changes: \|/ {
    print
    print "    - kind: changed"
    print "      description: \"Bump appVersion to " app " (Keeper Gateway)\""
    skip = 1; next
  }
  # The old changes list ends at the first line that is not indented under it.
  skip && /^    / { next }
  { skip = 0; print }
' "$chart" >"$tmp"
mv "$tmp" "$chart"

row='^| \[keeper-gateway\](charts/keeper-gateway/) | \(.*\) | '"${cur_chart//./\\.}"' |$'
if ! grep -q "$row" "$readme"; then
  echo "::error::README chart table has no keeper-gateway row at $cur_chart" >&2
  exit 2
fi
sed -i.bak "s#${row}#| [keeper-gateway](charts/keeper-gateway/) | \\1 | ${new_chart} |#" "$readme"
rm -f "$readme.bak"

echo "Bumped keeper-gateway chart $cur_chart -> $new_chart (appVersion $cur_app -> $new_app)" >&2
echo "$new_chart"
