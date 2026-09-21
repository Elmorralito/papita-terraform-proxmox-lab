.PHONY: fmt fmt-check init validate plan apply consumer-init consumer-plan

ENV := envs/lab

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

consumer-init:
	cd examples/consumer-app && terraform init -input=false

consumer-plan: consumer-init
	cd examples/consumer-app && terraform plan -input=false
