#!/usr/bin/env bash
# Scan an image with Grype. Fail when a vulnerability is fixable and is either known
# to be exploited (KEV), Critical, or High with an EPSS score of 10% or more.
# Findings explained in apps/<app>/openvex.json, if it exists, don't count.
set -euo pipefail

app=${1:?usage: scan-image.sh <app> <image> [grype options]}
image=${2:?usage: scan-image.sh <app> <image> [grype options]}
shift 2

vex=apps/$app/openvex.json
if [[ -f $vex ]]; then
  # The OpenVEX spec requires a reason; Grype doesn't check for one.
  jq -e 'all(.statements[]; .status != "not_affected" or .justification or .impact_statement)' "$vex" >/dev/null ||
    { echo "$vex: every not_affected statement needs a justification or impact_statement"; exit 1; }
  set -- "$@" --vex "$vex"
fi

report=$(mktemp)
trap 'rm -f "$report"' EXIT
"${GRYPE:-grype}" "$image" -o json "$@" > "$report"

# Error out on a malformed report instead of treating it as clean.
total=$(jq -e '.matches | length' "$report")

jq -r '
  .ignoredMatches[]?
  | select(any(.appliedIgnoreRules[]; .namespace == "vex"))
  | "Explained by OpenVEX: \(.vulnerability.id) \(.artifact.name) \(.artifact.version)"
' "$report" | sort -u

blocking=$(jq -r '
  .matches[]
  | .artifact as $pkg
  | .vulnerability
  | (([.epss[]?.epss] | max) // 0) as $epss
  | ((.knownExploited // []) | length > 0) as $kev
  | select(.fix.state == "fixed")
  | select($kev or .severity == "Critical" or (.severity == "High" and $epss >= 0.1))
  | "\(.id) \(.severity) epss=\($epss) kev=\($kev) \($pkg.name) \($pkg.version) -> \(.fix.versions | join(", "))"
' "$report" | sort -u)

if [[ -n $blocking ]]; then
  echo "Blocking vulnerabilities:"
  echo "$blocking"
  exit 1
fi
echo "No blocking vulnerabilities ($total findings in total)."
