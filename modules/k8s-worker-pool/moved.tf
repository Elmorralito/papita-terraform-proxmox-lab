# Preserve live VMs/HA when map keys gained the k8s- prefix.
moved {
  from = proxmox_virtual_environment_file.worker_cloud_init["worker-01"]
  to   = proxmox_virtual_environment_file.worker_cloud_init["k8s-worker-01"]
}

moved {
  from = proxmox_virtual_environment_file.worker_cloud_init["worker-02"]
  to   = proxmox_virtual_environment_file.worker_cloud_init["k8s-worker-02"]
}

moved {
  from = proxmox_virtual_environment_vm.worker["worker-01"]
  to   = proxmox_virtual_environment_vm.worker["k8s-worker-01"]
}

moved {
  from = proxmox_virtual_environment_vm.worker["worker-02"]
  to   = proxmox_virtual_environment_vm.worker["k8s-worker-02"]
}

moved {
  from = proxmox_haresource.worker["worker-01"]
  to   = proxmox_haresource.worker["k8s-worker-01"]
}

moved {
  from = proxmox_haresource.worker["worker-02"]
  to   = proxmox_haresource.worker["k8s-worker-02"]
}

moved {
  from = proxmox_harule.worker["worker-01"]
  to   = proxmox_harule.worker["k8s-worker-01"]
}

moved {
  from = proxmox_harule.worker["worker-02"]
  to   = proxmox_harule.worker["k8s-worker-02"]
}
