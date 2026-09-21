.PHONY: fmt fmt-check init validate plan apply consumer-init consumer-plan schema-check smm-plan

ENV := envs/lab
CONSUMER := examples/consumer-app/infra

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

consumer-init:
	cd $(CONSUMER) && terraform init -input=false -backend=false

consumer-plan: consumer-init
	cd $(CONSUMER) && terraform plan -input=false -var='use_fixture=true' -var='use_remote_state=false'

smm-plan:
	cd examples/client-save-ma-money/infra && terraform init -input=false -backend=false && \
	  terraform plan -input=false -var='use_fixture=true' -var='use_remote_state=false'
