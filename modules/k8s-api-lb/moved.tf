# Preserve live VMs/HA when map keys gained the k8s- prefix.
moved {
  from = proxmox_virtual_environment_file.lb_cloud_init["lb-01"]
  to   = proxmox_virtual_environment_file.lb_cloud_init["k8s-lb-01"]
}

moved {
  from = proxmox_virtual_environment_file.lb_cloud_init["lb-02"]
  to   = proxmox_virtual_environment_file.lb_cloud_init["k8s-lb-02"]
}

moved {
  from = proxmox_virtual_environment_vm.lb["lb-01"]
  to   = proxmox_virtual_environment_vm.lb["k8s-lb-01"]
}

moved {
  from = proxmox_virtual_environment_vm.lb["lb-02"]
  to   = proxmox_virtual_environment_vm.lb["k8s-lb-02"]
}

moved {
  from = proxmox_haresource.lb["lb-01"]
  to   = proxmox_haresource.lb["k8s-lb-01"]
}

moved {
  from = proxmox_haresource.lb["lb-02"]
  to   = proxmox_haresource.lb["k8s-lb-02"]
}

moved {
  from = proxmox_harule.lb["lb-01"]
  to   = proxmox_harule.lb["k8s-lb-01"]
}

moved {
  from = proxmox_harule.lb["lb-02"]
  to   = proxmox_harule.lb["k8s-lb-02"]
}
