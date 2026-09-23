# Preserve live VMs/HA when map keys gained the k8s- prefix.
moved {
  from = proxmox_virtual_environment_file.control_plane_cloud_init["cp-01"]
  to   = proxmox_virtual_environment_file.control_plane_cloud_init["k8s-cp-01"]
}

moved {
  from = proxmox_virtual_environment_file.control_plane_cloud_init["cp-02"]
  to   = proxmox_virtual_environment_file.control_plane_cloud_init["k8s-cp-02"]
}

moved {
  from = proxmox_virtual_environment_file.control_plane_cloud_init["cp-03"]
  to   = proxmox_virtual_environment_file.control_plane_cloud_init["k8s-cp-03"]
}

moved {
  from = proxmox_virtual_environment_vm.control_plane["cp-01"]
  to   = proxmox_virtual_environment_vm.control_plane["k8s-cp-01"]
}

moved {
  from = proxmox_virtual_environment_vm.control_plane["cp-02"]
  to   = proxmox_virtual_environment_vm.control_plane["k8s-cp-02"]
}

moved {
  from = proxmox_virtual_environment_vm.control_plane["cp-03"]
  to   = proxmox_virtual_environment_vm.control_plane["k8s-cp-03"]
}

moved {
  from = proxmox_haresource.control_plane["cp-01"]
  to   = proxmox_haresource.control_plane["k8s-cp-01"]
}

moved {
  from = proxmox_haresource.control_plane["cp-02"]
  to   = proxmox_haresource.control_plane["k8s-cp-02"]
}

moved {
  from = proxmox_haresource.control_plane["cp-03"]
  to   = proxmox_haresource.control_plane["k8s-cp-03"]
}

moved {
  from = proxmox_harule.control_plane["cp-01"]
  to   = proxmox_harule.control_plane["k8s-cp-01"]
}

moved {
  from = proxmox_harule.control_plane["cp-02"]
  to   = proxmox_harule.control_plane["k8s-cp-02"]
}

moved {
  from = proxmox_harule.control_plane["cp-03"]
  to   = proxmox_harule.control_plane["k8s-cp-03"]
}
