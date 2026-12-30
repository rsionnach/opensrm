#!/usr/bin/env bash
# Validate OpenSRM v2 example manifests against spec/v2/schema.json.
#
# Asserts three things:
#   1. every file under examples/ VALIDATES (positive fixtures), except the
#      OpenSLO documents a manifest $refs: a file in a slos/ directory whose
#      first document has apiVersion openslo/... and kind SLO. Those are
#      OpenSLO's format, not this schema's, and are listed as skipped;
#   2. every file under tests/invalid/ is REJECTED (negative fixtures), for
#      the reasons tests/invalid/expected-errors.txt records: the path and
#      message of each schema error. A fixture that is still rejected, but for
#      another reason, no longer tests its rule;
#   3. every key schema.json refuses by name has a description that names no
#      issue. Tools print it to the manifest's author.
#
# After adding a negative fixture or changing the schema, rewrite the expected
# errors and READ THE DIFF: a fixture's lines must include the reason its header
# gives. Where a value may take one of several forms (oneOf, anyOf), there is a
# line for each form it fails, so the others say why it is not that form.
#
#   bash spec/v2/validate.sh            # check
#   bash spec/v2/validate.sh --update   # rewrite expected-errors.txt, then check
#
# Requires `uvx` and `jq`. The validator is pinned, because the expected errors
# are its messages.
set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
cd "$here" || exit 2
expected="tests/invalid/expected-errors.txt"
cjs=(uvx --quiet --with jsonschema==4.26.0 check-jsonschema@0.40.0)

update=0
case "${1:-}" in
  "") ;;
  --update) update=1 ;;
  *) echo "usage: validate.sh [--update]" >&2; exit 2 ;;
esac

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

# report FILE...: the validator's JSON report on the files. It exits 1 when a
# file is invalid, so what proves it ran is the report, not the exit code.
report() {
  local out
  out="$("${cjs[@]}" -v -o json --schemafile schema.json "$@")"
  if ! jq -e 'has("status") and has("errors")' >/dev/null 2>&1 <<<"$out"; then
    echo "validate.sh: the validator gave no report (are uvx and jq installed?)" >&2
    return 1
  fi
  printf '%s\n' "$out"
}

# unparsed REPORT: the files that are not readable YAML. A clean report has no
# parse_errors key.
unparsed() { jq -r '.parse_errors // [] | .[].filename' <<<"$1"; }

# listed NAME LINES: NAME is one of the newline-separated LINES.
listed() { grep -qxF -- "$1" <<<"$2"; }

echo "== positive fixtures (must validate) =="
positives=()
while IFS= read -r f; do
  if is_openslo_slo "$f"; then
    echo "  skip    $f (OpenSLO document)"
  else
    positives+=("$f")
  fi
done < <(find examples -name '*.yaml' | LC_ALL=C sort)
[ "${#positives[@]}" -gt 0 ] || { echo "validate.sh: no positive fixtures" >&2; exit 2; }

good="$(report "${positives[@]}")" || exit 2
rejected="$(jq -r '.errors[].filename' <<<"$good")"
broken="$(unparsed "$good")"
for f in "${positives[@]}"; do
  if listed "$f" "$broken"; then
    echo "  BROKEN  $f (not readable YAML)"
    fail=1
  elif listed "$f" "$rejected"; then
    echo "  FAIL    $f (should have validated)"
    jq -r --arg f "$f" '.errors[] | select(.filename == $f) | (.best_deep_match // .)
      | "            \(.path): \(.message)"' <<<"$good"
    fail=1
  else
    echo "  ok      $f"
  fi
done

echo "== negative fixtures (must be rejected) =="
negatives=()
while IFS= read -r f; do negatives+=("$f"); done \
  < <(find tests/invalid -name '*.yaml' | LC_ALL=C sort)
[ "${#negatives[@]}" -gt 0 ] || { echo "validate.sh: no negative fixtures" >&2; exit 2; }

bad="$(report "${negatives[@]}")" || exit 2
rejected="$(jq -r '.errors[].filename' <<<"$bad")"
broken="$(unparsed "$bad")"
for f in "${negatives[@]}"; do
  if is_openslo_slo "$f"; then
    echo "  LEAK    $f (skipped as an OpenSLO document)"
    fail=1
  elif listed "$f" "$broken"; then
    echo "  BROKEN  $f (not readable YAML, so the schema never saw it)"
    fail=1
  elif listed "$f" "$rejected"; then
    echo "  caught  $f"
  else
    echo "  LEAK    $f (should have been rejected)"
    fail=1
  fi
done

echo "== reasons for rejection =="
# One line per error: file, path, message. For a oneOf or anyOf, one line per
# branch error: the outer message only says that no branch matched, and the
# validator's single "best" one can be the wrong branch's.
actual="$(jq -r '.errors[] | . as $e | (if .has_sub_errors then .sub_errors[] else . end)
  | [($e.filename | ltrimstr("tests/invalid/")), .path, .message] | join(" | ")' <<<"$bad" \
  | LC_ALL=C sort)"
if [ "$update" -eq 1 ]; then
  printf '%s\n' "$actual" > "$expected" || exit 2
  echo "  wrote   $expected (read its diff)"
fi
if diff -u --label expected --label actual "$expected" - <<<"$actual"; then
  echo "  ok      $expected"
else
  echo "  FAIL    the reasons differ from $expected; if that is intended,"
  echo "          run validate.sh --update and read the diff"
  fail=1
fi

echo "== refused keys (must have a description that names no issue) =="
# A property set to `false` or to a bare `not` is a key refused by name,
# wherever in the schema it is declared. One whose own value wraps the `not` in
# a $ref or an allOf is not seen. Tools print the description to the
# manifest's author, so there must be one, and it must not send that reader to
# our issue tracker. `false` cannot carry one.
refused="$(jq -r '
  paths as $p | select(($p | length) > 1 and $p[-2] == "properties")
  | getpath($p) as $v
  | select($v == false or ($v | type == "object" and has("not") and (.not == {} or .not == true)))
  | (if $v == false then "is `false`; use {\"not\": {}, \"description\": ...}"
     elif ($v.description // "" | test("\\S") | not) then "has no description"
     elif $v.description | test("opensrm-[a-z0-9]") then "names an issue in its description"
     else "ok" end) as $verdict
  | "\($verdict)\t\($p | map(tostring) | join("/"))"' schema.json)" || exit 2
[ -n "$refused" ] || { echo "validate.sh: found no refused key in schema.json" >&2; exit 2; }
while IFS=$'\t' read -r verdict key; do
  if [ "$verdict" = ok ]; then
    echo "  ok      $key"
  else
    echo "  FAIL    $key $verdict"
    fail=1
  fi
done <<<"$refused"

if [ "$fail" -eq 0 ]; then
  echo "== all v2 schema fixtures behaved as expected =="
else
  echo "== FAILURES above =="
fi
exit "$fail"
