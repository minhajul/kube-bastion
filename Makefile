# gitops-playground Makefile — run `make help` to see targets.

SERVICES := auth-service order-service payment-service
GO       := go
HELM     := helm

# Pick a default service so single-service targets work out of the box.
SERVICE ?= auth-service

.DEFAULT_GOAL := help

.PHONY: help
help: ## List available targets
	@awk 'BEGIN {FS = ":.*##"; printf "\nUsage:\n  make \033[36m<target>\033[0m [SERVICE=name]\n\nTargets:\n"} \
	/^[a-zA-Z_-]+:.*?##/ { printf "  \033[36m%-18s\033[0m %s\n", $$1, $$2 }' $(MAKEFILE_LIST)
	@echo ""

# ---------- per-service operations ----------

.PHONY: test
test: ## Run `go test -v ./...` for one service (SERVICE=…)
	cd $(SERVICE) && $(GO) test -v ./...

.PHONY: lint
lint: ## Run golangci-lint locally for one service (SERVICE=…)
	cd $(SERVICE) && golangci-lint run ./...

.PHONY: run
run: ## Run a service locally on :8080 (SERVICE=…)
	cd $(SERVICE) && $(GO) run .

.PHONY: smoke
smoke: ## Hit /health and /api/v1/info on a service already running on :8080
	@echo "==> GET /health"; curl -sS http://localhost:8080/health; echo
	@echo "==> GET /api/v1/info"; curl -sS http://localhost:8080/api/v1/info; echo

.PHONY: build-image
build-image: ## docker build + tag as :latest for one service
	docker build -t $(SERVICE):latest ./$(SERVICE)

.PHONY: tidy
tidy: ## go mod tidy for one service
	cd $(SERVICE) && $(GO) mod tidy

# ---------- fleet / GitOps operations ----------

.PHONY: helm-template
helm-template: ## Render the generic chart against prod values for one service
	$(HELM) template $(SERVICE)-prod fleet/charts/microservice \
	  -f fleet/env/prod/$(SERVICE)-values.yaml

.PHONY: helm-lint
helm-lint: ## Lint the chart + values for one service
	$(HELM) lint fleet/charts/microservice \
	  -f fleet/env/prod/$(SERVICE)-values.yaml

.PHONY: argocd-apply
argocd-apply: ## kubectl apply every ArgoCD Application in fleet/argocd
	kubectl apply -f fleet/argocd/

.PHONY: argocd-list
argocd-list: ## List ArgoCD applications and their sync status
	argocd app list

.PHONY: argocd-sync
argocd-sync: ## Force-sync one service (SERVICE=…)
	argocd app sync $(SERVICE)-service-prod

# ---------- cross-service checks ----------

.PHONY: test-all
test-all: ## Run `go test -v ./...` for every service in parallel
	@set -e; for s in $(SERVICES); do (cd $$s && $(GO) test -v ./...) & done; wait

.PHONY: build-all
build-all: ## docker build every service as :latest in parallel
	@set -e; for s in $(SERVICES); do (docker build -t $$s:latest ./$$s) & done; wait

# ---------- cleanup ----------

.PHONY: clean
clean: ## Clean service images, Go build caches, K8s prod & ArgoCD namespaces
	@echo "==> Removing service Docker images..."
	@for s in $(SERVICES); do docker rmi -f $$s:latest 2>/dev/null || true; done
	@echo "==> Cleaning Go build and test caches..."
	@for s in $(SERVICES); do (cd $$s && $(GO) clean -cache -testcache) 2>/dev/null || true; done
	@echo "==> Deleting ArgoCD applications and K8s namespaces..."
	-kubectl delete -f fleet/argocd/ --ignore-not-found=true
	-kubectl delete namespace prod argocd --ignore-not-found=true
	@echo "==> Clean complete!"