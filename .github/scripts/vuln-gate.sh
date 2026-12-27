#!/usr/bin/env bash
# Fail when a Grype JSON report has a vulnerability that is fixable and is either
# known to be exploited (KEV), Critical, or High with an EPSS score of 10% or more.
set -euo pipefail

report=${1:?usage: vuln-gate.sh <grype-report.json>}

# Error out on a missing or malformed report instead of treating it as clean.
total=$(jq -e '.matches | length' "$report")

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
