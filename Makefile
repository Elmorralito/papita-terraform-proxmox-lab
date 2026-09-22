.PHONY: fmt fmt-check init validate plan apply consumer-init consumer-plan schema-check smm-plan misc-core-plan stacks-resolve

ENV := envs/lab
CONSUMER := examples/consumer-app/infra
MISC_CORE := examples/misc-core/infra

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
	check-jsonschema --schemafile connectors/iac.schema.json examples/consumer-app/.papita/iac.yaml
	check-jsonschema --schemafile connectors/iac.schema.json examples/client-save-ma-money/.papita/iac.yaml
	check-jsonschema --schemafile connectors/iac.schema.json examples/misc-core/.papita/iac.yaml

stacks-resolve:
	python3 -m pip install -q pyyaml
	python3 .github/scripts/resolve_stacks.py --all --json

consumer-init:
	cd $(CONSUMER) && terraform init -input=false -backend=false

consumer-plan: consumer-init
	cd $(CONSUMER) && terraform plan -input=false -var='use_fixture=true' -var='use_remote_state=false'

smm-plan:
	cd examples/client-save-ma-money/infra && terraform init -input=false -backend=false && \
	  terraform plan -input=false -var='use_fixture=true' -var='use_remote_state=false'

misc-core-plan:
	cd $(MISC_CORE) && terraform init -input=false -backend=false -reconfigure && \
	  terraform plan -input=false -var='use_fixture=true' -var='use_remote_state=false'
