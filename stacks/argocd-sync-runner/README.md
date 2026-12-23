# Argo CD Sync Runner (`CT 233`)

Dedicated, minimal Proxmox Debian LXC (`172.16.20.13/16`, 1 vCPU, 1 GiB RAM, 16 GiB disk) running a GitHub Actions self-hosted runner labeled `papita-argocd-sync` for `Elmorralito/Piggies-VetPharma-Track`.

Used **only** by the `sync-prod-argocd` job in `.github/workflows/docker-release.yml` to reach `https://argocd.lab.papita` (`172.16.30.50`) on `v*` tag releases.

## Provision & Bootstrap

1. Apply `stacks/argocd-sync-runner/infra` (`manage=true` via Terraformer or `terraform apply`).
2. Run `stacks/argocd-sync-runner/bootstrap-runner.sh` inside CT `233` (`172.16.20.13`) with a fresh registration token from `gh api -X POST repos/Elmorralito/Piggies-VetPharma-Track/actions/runners/registration-token --jq .token`.
