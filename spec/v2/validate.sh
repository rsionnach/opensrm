#!/usr/bin/env bash
# Validate OpenSRM v2 example manifests against spec/v2/schema.json.
#
# Asserts two things:
#   1. every file under examples/ VALIDATES (positive fixtures), except the
#      OpenSLO documents a manifest $refs: a file in a slos/ directory whose
#      first document has apiVersion openslo/... and kind SLO. Those are
#      OpenSLO's format, not this schema's, and are listed as skipped;
#   2. every file under tests/invalid/ is REJECTED (negative fixtures) —
#      proving the schema actually catches errors rather than rubber-stamping.
#
# Requires `check-jsonschema` (run via `uvx check-jsonschema` if not installed).
# Usage: bash spec/v2/validate.sh
set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
schema="$here/schema.json"

if command -v check-jsonschema >/dev/null 2>&1; then
  cjs=(check-jsonschema)
else
  cjs=(uvx --quiet check-jsonschema)
fi

fail=0

# is_openslo_slo FILE: the OpenSLO documents a manifest $refs, which this
# schema does not cover. Narrow on purpose: a file outside slos/, or one
# whose first document is not an openslo/ SLO, is validated whatever else
# it contains. tests/invalid/n97 and tests/invalid/slos/n98-n99 each meet
# two of the three conditions and fail one (path, apiVersion and kind
# respectively), so the skip must not fire on them; the negative loop
# calls a skip a leak.
is_openslo_slo() {
  local first_doc
  # The file up to its second `---` (a leading one is allowed).
  first_doc="$(awk '/^---/ { if (seen) exit; next } { seen = 1; print }' "$1")"
  [[ "$1" == */slos/*.yaml ]] \
    && grep -m1 -E '^apiVersion:' <<<"$first_doc" | grep -qE '^apiVersion:[[:space:]]*"?openslo/' \
    && grep -qE '^kind:[[:space:]]*"?SLO"?[[:space:]]*$' <<<"$first_doc"
}

echo "== positive fixtures (must validate) =="
while IFS= read -r f; do
  if is_openslo_slo "$f"; then
    echo "  skip    ${f#"$here/"} (OpenSLO document)"
  elif "${cjs[@]}" --schemafile "$schema" "$f" >/dev/null 2>&1; then
    echo "  ok      ${f#"$here/"}"
  else
    echo "  FAIL    ${f#"$here/"} (should have validated)"
    fail=1
  fi
done < <(find "$here/examples" -name '*.yaml' | sort)

echo "== negative fixtures (must be rejected) =="
while IFS= read -r f; do
  if is_openslo_slo "$f"; then
    echo "  LEAK    ${f#"$here/"} (skipped as an OpenSLO document)"
    fail=1
  elif "${cjs[@]}" --schemafile "$schema" "$f" >/dev/null 2>&1; then
    echo "  LEAK    ${f#"$here/"} (should have been rejected)"
    fail=1
  else
    echo "  caught  ${f#"$here/"}"
  fi
done < <(find "$here/tests/invalid" -name '*.yaml' | sort)

if [ "$fail" -eq 0 ]; then
  echo "== all v2 schema fixtures behaved as expected =="
else
  echo "== FAILURES above =="
fi
exit "$fail"
