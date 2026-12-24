# kev-005 (CT 234) — Kev-0.8B CUDA on `pve-005`

Terraform stack for **CT `234`** (`kev-005`, `172.16.20.14/16`), running `jaredpalmer/kev-0.8b` on the **NVIDIA GeForce GTX 1050 Mobile** (`10de:1c8d`) hosted by `pve-005` (`172.16.0.105`).

## Live state (2026-12-23)

- **Host:** `pve-005` (`172.16.0.105`), kernel pinned to `6.14.11-9-pve`, host NVIDIA driver `550.163.01` (`nvidia-persistenced` + `nvidia-gpu-perf.service` active).
- **CT:** `234` (`kev-005`), unprivileged Debian 13, 4 vCPU, 8 GiB RAM, 32 GiB `local-lvm`, `onboot: 1`, `ha_enabled: false`.
- **GPU passthrough** (applied in `/etc/pve/lxc/234.conf`, outside `modules/lxc-guest` schema):
  ```ini
  lxc.cgroup2.devices.allow: c 195:* rwm
  lxc.cgroup2.devices.allow: c 507:* rwm
  lxc.cgroup2.devices.allow: c 237:* rwm
  lxc.mount.entry: /dev/nvidia0 dev/nvidia0 none bind,optional,create=file
  lxc.mount.entry: /dev/nvidiactl dev/nvidiactl none bind,optional,create=file
  lxc.mount.entry: /dev/nvidia-modeset dev/nvidia-modeset none bind,optional,create=file
  lxc.mount.entry: /dev/nvidia-uvm dev/nvidia-uvm none bind,optional,create=file
  lxc.mount.entry: /dev/nvidia-uvm-tools dev/nvidia-uvm-tools none bind,optional,create=file
  lxc.mount.entry: /dev/nvidia-caps dev/nvidia-caps none bind,optional,create=dir
  ```
- **Service:** `kev.service` (`http://172.16.20.14:8009`, `jaredpalmer/kev@2074cc44256200bb37540103fa4572901faa10f3`, `jaredpalmer/kev-0.8b@bf75a6a8848ea6960ff2ed108d9ed44c2941174f`, `torch==2.6.0+cu124`, `--device cuda`, `KEV_DTYPE=fp16`, `HF_HUB_OFFLINE=1`).
- **Benchmark (`POST /v1/systemone`):** cold `220.0 ms`, warm avg `153.7 ms` (`min: 115.8 ms`, `max: 255.8 ms`).

## Notes

- `manage` defaults to `false` for fixture CI; do **not** run `terraform apply` with `manage=true` without importing CT `234` first.
- `ha_enabled` is intentionally `false` because the GTX 1050 is local to `pve-005` and rootfs lives on `local-lvm`.
