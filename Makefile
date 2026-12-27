# kube-bastion Makefile — run `make help` to see targets.

APPS := backend frontend
GO   := go
NPM  := npm
HELM := helm

# Default app for single-app targets.
APP ?= backend

.DEFAULT_GOAL := help

.PHONY: help
help: ## List available targets
	@awk 'BEGIN {FS = ":.*##"; printf "\nUsage:\n  make \033[36m<target>\033[0m [APP=name]\n\nTargets:\n"} \
	/^[a-zA-Z_-]+:.*?##/ { printf "  \033[36m%-18s\033[0m %s\n", $$1, $$2 }' $(MAKEFILE_LIST)
	@echo ""

# ---------- setup ----------

.PHONY: init
init: ## Install frontend packages
	cd apps/frontend && $(NPM) ci --ignore-scripts

# ---------- apps ----------

.PHONY: run-backend
run-backend: ## Run the backend on :8080
	cd apps/backend && $(GO) run .

.PHONY: run-frontend
run-frontend: ## Run the frontend dev server on :5173 (proxies /api to :8080)
	cd apps/frontend && $(NPM) run dev

.PHONY: smoke
smoke: ## Hit /health and /api/v1/info on a backend already running on :8080
	curl -fsS http://localhost:8080/health
	curl -fsS http://localhost:8080/api/v1/info

.PHONY: test-backend
test-backend: ## Vet and test the backend
	cd apps/backend && $(GO) vet ./... && $(GO) test ./...

.PHONY: test-frontend
test-frontend: ## Type-check and test the frontend
	cd apps/frontend && $(NPM) run typecheck && $(NPM) test

.PHONY: test-all
test-all: ## Test both apps (add -j2 to run them in parallel)
test-all: test-backend test-frontend

.PHONY: lint
lint: ## Run golangci-lint on the backend
	cd apps/backend && golangci-lint run ./...

.PHONY: build-image
build-image: ## docker build + tag as :latest for one app (APP=…)
	docker build -t $(APP):latest ./apps/$(APP)

.PHONY: build-all
build-all: ## docker build both apps as :latest
	$(MAKE) build-image APP=backend
	$(MAKE) build-image APP=frontend

# ---------- security scans ----------
# `go run` pins each tool's version and verifies it against the Go checksum database.

.PHONY: scan-secrets
scan-secrets: ## Scan the full git history for secrets (Gitleaks)
	$(GO) run github.com/zricethezav/gitleaks/v8@v8.30.1 git --redact --no-banner

.PHONY: scan-deps
scan-deps: ## Scan dependencies for known vulnerabilities (OSV-Scanner)
	$(GO) run github.com/google/osv-scanner/v2/cmd/osv-scanner@v2.8.1 scan source -r apps

.PHONY: scan-go
scan-go: ## Report vulnerabilities the backend code can reach (govulncheck)
	cd apps/backend && $(GO) run golang.org/x/vuln/cmd/govulncheck@v1.11.0 ./...

# ---------- fleet / GitOps operations ----------

.PHONY: helm-template
helm-template: ## Render the generic chart against prod values for one app (APP=…)
	$(HELM) template $(APP)-prod fleet/charts/microservice \
	  -f fleet/env/prod/$(APP)-values.yaml

.PHONY: helm-lint
helm-lint: ## Lint the chart + values for one app (APP=…)
	$(HELM) lint fleet/charts/microservice \
	  -f fleet/env/prod/$(APP)-values.yaml

.PHONY: helm-validate
helm-validate: ## Check both rendered apps against the Kubernetes schemas
	@set -e; for a in $(APPS); do \
	  out=$$($(HELM) template $$a-prod fleet/charts/microservice -f fleet/env/prod/$$a-values.yaml); \
	  echo "$$out" | $(GO) run github.com/yannh/kubeconform/cmd/kubeconform@v0.8.0 -strict -summary; \
	done

.PHONY: argocd-apply
argocd-apply: ## kubectl apply every ArgoCD Application in fleet/argocd
	kubectl apply -f fleet/argocd/

.PHONY: argocd-list
argocd-list: ## List ArgoCD applications and their sync status
	argocd app list

.PHONY: argocd-sync
argocd-sync: ## Force-sync one app (APP=…)
	argocd app sync $(APP)-prod

# ---------- cleanup ----------

.PHONY: clean
clean: ## Clean app images, Go build caches, K8s prod & ArgoCD namespaces
	@echo "==> Removing app Docker images..."
	@for a in $(APPS); do docker rmi -f $$a:latest 2>/dev/null || true; done
	@echo "==> Cleaning Go build and test caches..."
	@$(GO) clean -cache -testcache
	@echo "==> Deleting ArgoCD applications and K8s namespaces..."
	-kubectl delete -f fleet/argocd/ --ignore-not-found=true
	-kubectl delete namespace prod argocd --ignore-not-found=true
	@echo "==> Clean complete!"
