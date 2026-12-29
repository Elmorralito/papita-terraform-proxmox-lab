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
  Linux-x86_64 | Linux-amd64)
    asset="conftest_${CONFTEST_VERSION}_Linux_x86_64.tar.gz"
    pinned_sha256="613d124b8f6c1f3cee890491f7ab19114cca5a2102ca47cb2e6c35b4c23f9c8a"
    ;;
  Linux-aarch64 | Linux-arm64)
    asset="conftest_${CONFTEST_VERSION}_Linux_arm64.tar.gz"
    pinned_sha256="8eb914755cb1b3c610d557019d5f373d5528b366ba706961d1a23f2ec55eab57"
    ;;
  Darwin-arm64)
    asset="conftest_${CONFTEST_VERSION}_Darwin_arm64.tar.gz"
    pinned_sha256="b8eae5ce6c7c3a768a9b9c6c12b0c01f8fc065a99267c94646d309c479b218dd"
    ;;
  Darwin-x86_64)
    asset="conftest_${CONFTEST_VERSION}_Darwin_x86_64.tar.gz"
    pinned_sha256="ccfe6dfb526a8d200d91d1a9f234f07d814f56f93a1ae8f47a5cb30f567dc97f"
    ;;
  *)
    echo "::error::Unsupported platform for Conftest: ${os}-${arch}"
    exit 1
    ;;
esac
tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT
base_url="https://github.com/open-policy-agent/conftest/releases/download/v${CONFTEST_VERSION}"
curl -fsSL -o "${tmpdir}/${asset}" "${base_url}/${asset}"
if [[ -n "${CONFTEST_SHA256:-}" ]]; then
  expected="${CONFTEST_SHA256}"
elif [[ "${CONFTEST_VERSION}" == "0.70.1" ]]; then
  expected="${pinned_sha256}"
else
  curl -fsSL -o "${tmpdir}/checksums.txt" "${base_url}/checksums.txt"
  expected="$(awk -v a="${asset}" '{gsub(/^[*./]+/, "", $2); if ($2 == a) print $1}' "${tmpdir}/checksums.txt")"
fi
if [[ ! "$expected" =~ ^[0-9a-fA-F]{64}$ ]]; then
  echo "::error::Invalid or missing SHA-256 checksum for ${asset}"
  exit 1
fi
if command -v sha256sum >/dev/null 2>&1; then
  echo "${expected}  ${tmpdir}/${asset}" | sha256sum -c -
else
  echo "${expected}  ${tmpdir}/${asset}" | shasum -a 256 -c -
fi
tar -xzf "${tmpdir}/${asset}" -C "$tmpdir" conftest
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
