# Conftest / OPA policies for papita WorkloadRequest manifests (.papita/iac.yaml).
# Merge-time safety net for spoke metadata (replaces ephemeral sandbox apply).
package main

import rego.v1

assets := object.get(object.get(input, "spec", {}), "assets", [])

sandbox_manifest if {
	object.get(object.get(input, "spec", {}), "sandbox", false) == true
}

# Production manifests must not reserve the PR sandbox VMID band (850–899).
deny contains msg if {
	input.kind == "WorkloadRequest"
	not sandbox_manifest
	some asset in assets
	is_number(asset.vmid)
	asset.vmid >= 850
	asset.vmid <= 899
	msg := sprintf(
		"asset %q uses sandbox VMID band 850–899 (vmid=%v); reserve that band for ephemeral CI only",
		[object.get(asset, "name", "<unnamed>"), asset.vmid],
	)
}

# Sandbox manifests must stay inside 850–899 so they cannot claim production VMIDs.
deny contains msg if {
	input.kind == "WorkloadRequest"
	sandbox_manifest
	some asset in assets
	is_number(asset.vmid)
	asset.vmid < 850
	msg := sprintf(
		"sandbox asset %q must use VMID band 850–899 (vmid=%v)",
		[object.get(asset, "name", "<unnamed>"), asset.vmid],
	)
}

deny contains msg if {
	input.kind == "WorkloadRequest"
	sandbox_manifest
	some asset in assets
	is_number(asset.vmid)
	asset.vmid > 899
	msg := sprintf(
		"sandbox asset %q must use VMID band 850–899 (vmid=%v)",
		[object.get(asset, "name", "<unnamed>"), asset.vmid],
	)
}

# Infrastructure guests (100–101) must never appear in tenant manifests.
deny contains msg if {
	input.kind == "WorkloadRequest"
	some asset in assets
	asset.vmid == 100
	msg := sprintf("asset %q claims reserved infra VMID 100 (pfSense)", [object.get(asset, "name", "<unnamed>")])
}

deny contains msg if {
	input.kind == "WorkloadRequest"
	some asset in assets
	asset.vmid == 101
	msg := sprintf("asset %q claims reserved infra VMID 101 (TrueNAS)", [object.get(asset, "name", "<unnamed>")])
}

# Proxmox tags: alphanumeric + . _ - only (same charset as tfplan_apply_dry_run.sh).
deny contains msg if {
	input.kind == "WorkloadRequest"
	some asset in assets
	some t in object.get(asset, "tags", [])
	not regex.match(`^[A-Za-z0-9][A-Za-z0-9._-]*$`, t)
	msg := sprintf("asset %q has Proxmox-invalid tag %q", [object.get(asset, "name", "<unnamed>"), t])
}

# Every asset must declare a positive VMID.
deny contains msg if {
	input.kind == "WorkloadRequest"
	some asset in assets
	not is_number(asset.vmid)
	msg := sprintf("asset %q missing numeric vmid", [object.get(asset, "name", "<unnamed>")])
}

deny contains msg if {
	input.kind == "WorkloadRequest"
	some asset in assets
	is_number(asset.vmid)
	asset.vmid <= 0
	msg := sprintf("asset %q has non-positive vmid %v", [object.get(asset, "name", "<unnamed>"), asset.vmid])
}
