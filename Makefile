.PHONY: fmt fmt-check init validate plan apply schema-check misc-core-plan stacks-resolve

ENV := envs/lab
MISC_CORE := stacks/misc-core/infra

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

stacks-resolve:
	python3 -m pip install -q pyyaml
	python3 .github/scripts/resolve_stacks.py --all --json

misc-core-plan:
	cd $(MISC_CORE) && terraform init -input=false -backend=false -reconfigure && \
	  terraform plan -input=false -var='use_fixture=true' -var='use_remote_state=false'
