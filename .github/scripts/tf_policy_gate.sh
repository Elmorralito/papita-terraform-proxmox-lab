#!/usr/bin/env bash
# FOSS PR/merge policy gate helper: Conftest (OPA) on WorkloadRequest manifests.
# Checkov + Trivy run as dedicated steps in .github/workflows/tf-policy.yml.
# Replaces mandatory ephemeral sandbox apply (docs/SANDBOX-PR-APPLY.md superseded).
#
# Env:
#   CONFTEST_VERSION  (default 0.70.1)
set -euo pipefail

ROOT="${GITHUB_WORKSPACE:-$(cd "$(dirname "$0")/../.." && pwd)}"
cd "$ROOT"

CONFTEST_VERSION="${CONFTEST_VERSION:-0.70.1}"

echo "::group::Install Conftest ${CONFTEST_VERSION}"
os="$(uname -s)"
arch="$(uname -m)"
case "$os-$arch" in
  Linux-x86_64 | Linux-amd64) asset="conftest_${CONFTEST_VERSION}_Linux_x86_64.tar.gz" ;;
  Linux-aarch64 | Linux-arm64) asset="conftest_${CONFTEST_VERSION}_Linux_arm64.tar.gz" ;;
  Darwin-arm64) asset="conftest_${CONFTEST_VERSION}_Darwin_arm64.tar.gz" ;;
  Darwin-x86_64) asset="conftest_${CONFTEST_VERSION}_Darwin_x86_64.tar.gz" ;;
  *)
    echo "::error::Unsupported platform for Conftest: ${os}-${arch}"
    exit 1
    ;;
esac
tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT
url="https://github.com/open-policy-agent/conftest/releases/download/v${CONFTEST_VERSION}/${asset}"
curl -fsSL "$url" | tar -xz -C "$tmpdir" conftest
export PATH="${tmpdir}:${PATH}"
conftest --version
echo "::endgroup::"

echo "::group::Conftest (OPA) on WorkloadRequest manifests"
roots=()
for d in stacks examples spokes; do
  [[ -d "$d" ]] && roots+=("$d")
done
manifests=()
if [[ ${#roots[@]} -gt 0 ]]; then
  # Collect paths without failing when a root has no matches.
  while IFS= read -r -d '' f; do
    manifests+=("$f")
  done < <(find "${roots[@]}" -path '*/.papita/iac.yaml' -print0 2>/dev/null | sort -z)
fi
if [[ ${#manifests[@]} -eq 0 ]]; then
  echo "No .papita/iac.yaml under ${roots[*]:-*(none)*} — Conftest has nothing to test"
else
  echo "Testing ${#manifests[@]} manifest(s): ${manifests[*]}"
  if ! conftest test --policy policy/iac "${manifests[@]}"; then
    echo "::error::Conftest (OPA) denied one or more WorkloadRequest manifests"
    exit 1
  fi
fi
echo "::endgroup::"

echo "tf_policy_gate (conftest) ok"
exit 0
