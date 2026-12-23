#!/usr/bin/env bash
# Parser contract for atlantis-apply.yml comment matching (docs/ATLANTIS.md).
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
WF="${ROOT}/.github/workflows/atlantis-apply.yml"
for needle in \
  'terraformer[[:space:]]+apply' \
  'atlantis[[:space:]]+apply' \
  'merge[[:space:]]+no[[:space:]]+apply'; do
  if ! grep -Fq "$needle" "$WF"; then
    echo "FAIL workflow missing parser regex: ${needle}" >&2
    exit 1
  fi
done

parse() {
  local body="$1"
  if grep -qiE '^[[:space:]]*terraformer[[:space:]]+apply([[:space:]]|$)' <<<"$body"; then
    printf '%s\n' "apply/Terraformer apply"
  elif grep -qiE '^[[:space:]]*atlantis[[:space:]]+apply([[:space:]]|$)' <<<"$body"; then
    printf '%s\n' "apply/Atlantis apply"
  elif grep -qiE '^[[:space:]]*merge[[:space:]]+no[[:space:]]+apply([[:space:]]|$)' <<<"$body"; then
    printf '%s\n' "merge-no-apply"
  else
    printf '%s\n' "skip"
  fi
}

fail=0
check() {
  local body="$1"
  local want="$2"
  local got
  got=$(parse "$body")
  if [[ "$got" != "$want" ]]; then
    echo "FAIL want=${want} got=${got}" >&2
    fail=1
  fi
}

check 'terraformer apply' 'apply/Terraformer apply'
check 'Terraformer apply' 'apply/Terraformer apply'
check '  terraformer apply' 'apply/Terraformer apply'
check 'terraformer apply extra' 'apply/Terraformer apply'
check 'atlantis apply' 'apply/Atlantis apply'
check 'ATLANTIS APPLY' 'apply/Atlantis apply'
check 'atlantis apply now' 'apply/Atlantis apply'
check $'merge no apply\n' 'merge-no-apply'
check 'merge no apply' 'merge-no-apply'
check 'atlantis plan' 'skip'
check 'terraformer plan' 'skip'
check 'please terraformer apply' 'skip'
check 'terraformerapply' 'skip'
check 'atlantis  apply' 'apply/Atlantis apply'
check $'review notes\nterraformer apply' 'apply/Terraformer apply'

if [[ "$fail" -ne 0 ]]; then
  echo "atlantis apply parser tests failed" >&2
  exit 1
fi
echo "atlantis apply parser tests passed"
