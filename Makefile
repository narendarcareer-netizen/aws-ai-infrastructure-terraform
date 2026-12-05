TF := terraform
ENV := environments/dev

.PHONY: fmt validate test init plan apply destroy

fmt: ## Format all Terraform files
	$(TF) fmt -recursive

validate: ## Init (no backend) + validate the dev environment
	cd $(ENV) && $(TF) init -backend=false && $(TF) validate

test: ## Run the module + environment unit tests (mocked providers, no account needed)
	cd modules/vpc && $(TF) init -backend=false && $(TF) test
	cd modules/eks && $(TF) init -backend=false && $(TF) test
	cd modules/iam && $(TF) init -backend=false && $(TF) test
	cd $(ENV) && $(TF) init -backend=false && $(TF) test

init: ## Init the dev environment (needs AWS credentials)
	cd $(ENV) && $(TF) init

plan: ## Show what would be created (needs AWS credentials)
	cd $(ENV) && $(TF) plan

apply: ## Create the infrastructure (needs AWS credentials; this costs money)
	cd $(ENV) && $(TF) apply

destroy: ## Tear everything down
	cd $(ENV) && $(TF) destroy
