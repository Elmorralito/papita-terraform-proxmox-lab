.PHONY: fmt fmt-check init validate plan apply schema-check misc-core-plan k8s-ha-plan k8s-monitor-plan piggies-reporting-plan stacks-resolve

ENV := envs/lab
MISC_CORE := stacks/misc-core/infra
K8S_HA := stacks/k8s-ha/infra
K8S_MONITOR := stacks/k8s-monitor/infra
PIGGIES_REPORTING := stacks/piggies-reporting/infra

fmt:
	terraform fmt -recursive

fmt-check:
	terraform fmt -check -recursive

init:
	cd $(ENV) && terraform init -input=false

validate: init
	cd $(ENV) && terraform validate

plan: init
	cd $(ENV) && terraform plan -input=false

apply: init
	cd $(ENV) && terraform apply -input=false -auto-approve

schema-check:
	pip install -q check-jsonschema pyyaml
	check-jsonschema --schemafile connectors/iac.schema.json stacks/misc-core/.papita/iac.yaml
	check-jsonschema --schemafile connectors/iac.schema.json stacks/k8s-ha/.papita/iac.yaml
	check-jsonschema --schemafile connectors/iac.schema.json stacks/k8s-monitor/.papita/iac.yaml
	check-jsonschema --schemafile connectors/iac.schema.json stacks/piggies-reporting/.papita/iac.yaml

stacks-resolve:
	python3 -m pip install -q pyyaml
	python3 .github/scripts/resolve_stacks.py --all --json

misc-core-plan:
	cd $(MISC_CORE) && terraform init -input=false -backend=false -reconfigure && \
	  terraform plan -input=false -var='use_fixture=true' -var='use_remote_state=false'

k8s-ha-plan:
	cd $(K8S_HA) && terraform init -input=false -backend=false -reconfigure && \
	  terraform plan -input=false -var='use_fixture=true' -var='use_remote_state=false' -var='manage=false'

k8s-monitor-plan:
	cd $(K8S_MONITOR) && terraform init -input=false -backend=false -reconfigure && \
	  terraform plan -input=false -var='use_fixture=true' -var='use_remote_state=false' -var='manage=false'

piggies-reporting-plan:
	cd $(PIGGIES_REPORTING) && terraform init -input=false -backend=false -reconfigure && \
	  terraform plan -input=false -var='use_fixture=true' -var='use_remote_state=false' -var='manage=false'
