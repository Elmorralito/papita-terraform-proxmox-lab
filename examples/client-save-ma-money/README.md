# Pilot scaffold for https://github.com/Elmorralito/save-ma-money
# Copy `.papita/` + `infra/` into that repo, then use connectors/client-caller.workflow.yml.
#
# Fixture plan (no Proxmox create):
#   cd examples/client-save-ma-money/infra && terraform init -backend=false && terraform plan
#
# Live create (Phase 2): self-hosted runner + manage=true + clone_vmid=<template>
