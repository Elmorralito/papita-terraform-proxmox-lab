#!/usr/bin/env bash
# Export TF_VAR_* for bpg/proxmox snippet SSH + guest cloud-init public keys.
#
# Sources (first win):
#   1. Already-set TF_VAR_proxmox_ssh_private_key_file / TF_VAR_ssh_public_key_file
#   2. PEM/public material in PAPITA_SSH_PRIVATE_KEY / PROXMOX_SSH_PRIVATE_KEY
#      (and PAPITA_SSH_PUBLIC_KEY / PROXMOX_SSH_PUBLIC_KEY) → written under RUNNER_TEMP
#   3. Readable key files (PAPITA_SSH_*_FILE, then ~/.ssh/id_ed25519{,.pub},
#      then /home/nkwn/.ssh/… for the papita-lab workstation layout)
#
# Usage:
#   # shellcheck source=.github/scripts/papita_export_lab_ssh.sh
#   source "${ROOT}/.github/scripts/papita_export_lab_ssh.sh"
#   papita_export_lab_ssh            # best-effort (plan)
#   papita_export_lab_ssh --require  # fail closed (live apply / snippet upload)
#
# shellcheck shell=bash

papita_export_lab_ssh() {
  local require=0
  local arg
  for arg in "$@"; do
    case "$arg" in
      --require | --require-private) require=1 ;;
      *)
        echo "::error::papita_export_lab_ssh: unknown arg: ${arg}"
        return 2
        ;;
    esac
  done

  local tmp_dir key_path pub_path
  tmp_dir="${RUNNER_TEMP:-${TMPDIR:-/tmp}}"
  mkdir -p "$tmp_dir"

  # --- private key ---
  if [[ -z "${TF_VAR_proxmox_ssh_private_key_file:-}" ]]; then
    local pem="${PAPITA_SSH_PRIVATE_KEY:-${PROXMOX_SSH_PRIVATE_KEY:-}}"
    if [[ -n "$pem" ]]; then
      key_path="${tmp_dir}/papita-proxmox-ssh-key"
      umask 077
      # Preserve PEM newlines; ensure trailing newline for OpenSSH.
      printf '%s\n' "$pem" >"$key_path"
      chmod 600 "$key_path"
      export TF_VAR_proxmox_ssh_private_key_file="$key_path"
      echo "papita_export_lab_ssh: private key from secret → ${key_path}"
    else
      local candidate
      for candidate in \
        "${PAPITA_SSH_PRIVATE_KEY_FILE:-}" \
        "${HOME}/.ssh/id_ed25519" \
        /home/nkwn/.ssh/id_ed25519; do
        [[ -n "$candidate" && -r "$candidate" ]] || continue
        export TF_VAR_proxmox_ssh_private_key_file="$candidate"
        echo "papita_export_lab_ssh: private key file → ${candidate}"
        break
      done
    fi
  fi

  # --- public key (guest cloud-init) ---
  if [[ -z "${TF_VAR_ssh_public_key:-}" && -z "${TF_VAR_ssh_public_key_file:-}" ]]; then
    local pub_material="${PAPITA_SSH_PUBLIC_KEY:-${PROXMOX_SSH_PUBLIC_KEY:-}}"
    if [[ -n "$pub_material" ]]; then
      pub_path="${tmp_dir}/papita-proxmox-ssh-key.pub"
      printf '%s\n' "$pub_material" >"$pub_path"
      chmod 644 "$pub_path"
      export TF_VAR_ssh_public_key_file="$pub_path"
      echo "papita_export_lab_ssh: public key from secret → ${pub_path}"
    else
      local pub_candidate
      for pub_candidate in \
        "${PAPITA_SSH_PUBLIC_KEY_FILE:-}" \
        "${HOME}/.ssh/id_ed25519.pub" \
        /home/nkwn/.ssh/id_ed25519.pub; do
        [[ -n "$pub_candidate" && -r "$pub_candidate" ]] || continue
        export TF_VAR_ssh_public_key_file="$pub_candidate"
        echo "papita_export_lab_ssh: public key file → ${pub_candidate}"
        break
      done
    fi
  fi

  if [[ "$require" -eq 1 ]]; then
    if [[ -z "${TF_VAR_proxmox_ssh_private_key_file:-}" || ! -r "${TF_VAR_proxmox_ssh_private_key_file}" ]]; then
      echo "::error::Proxmox snippet SSH private key is required for live apply (bpg/proxmox uploads snippets over SSH)."
      echo "::error::Fix one of: (1) repo secret PROXMOX_SSH_PRIVATE_KEY (PEM), (2) readable key for the runner user at ~/.ssh/id_ed25519 (not root-owned 600), (3) PAPITA_SSH_PRIVATE_KEY_FILE."
      echo "::error::Symptom when missing: ssh handshake to 172.16.0.101:22 attempted methods [none password]."
      return 1
    fi
    if [[ -z "${TF_VAR_ssh_public_key:-}" ]]; then
      if [[ -z "${TF_VAR_ssh_public_key_file:-}" || ! -r "${TF_VAR_ssh_public_key_file}" ]]; then
        echo "::error::Guest cloud-init SSH public key is required (TF_VAR_ssh_public_key or readable .pub / PROXMOX_SSH_PUBLIC_KEY)."
        return 1
      fi
    fi
  fi

  return 0
}
