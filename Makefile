# kube-bastion Makefile — run `make help` to see targets.

APPS := backend frontend

# Default app for single-app targets.
APP ?= backend

.DEFAULT_GOAL := help

.PHONY: help init run-backend run-frontend smoke test-all test-backend test-frontend lint \
	build-image build-all scan-secrets scan-deps scan-go helm-template helm-validate \
	argocd-apply clean cluster-destroy

help: ## List available targets
	@awk 'BEGIN {FS = ":.*##"; printf "\nUsage:\n  make \033[36m<target>\033[0m [APP=name]\n\nTargets:\n"} \
	/^[a-zA-Z_-]+:.*?##/ { printf "  \033[36m%-18s\033[0m %s\n", $$1, $$2 }' $(MAKEFILE_LIST)
	@echo ""

# ---------- apps ----------

init: ## Install frontend packages
	cd apps/frontend && npm ci --ignore-scripts

run-backend: ## Run the backend on :8080
	cd apps/backend && go run .

run-frontend: ## Run the frontend dev server on :5173 (proxies /api to :8080)
	cd apps/frontend && npm run dev

smoke: ## Hit /health and /api/v1/info on a backend already running on :8080
	curl -fsS http://localhost:8080/health
	curl -fsS http://localhost:8080/api/v1/info

test-all: test-backend test-frontend ## Test both apps (add -j2 to run them in parallel)

test-backend: ## Vet and test the backend
	cd apps/backend && go vet ./... && go test -race ./...

test-frontend: ## Type-check and test the frontend
	cd apps/frontend && npm run typecheck && npm test

lint: ## Run golangci-lint on the backend
	cd apps/backend && golangci-lint run ./...

build-image: ## docker build + tag as :latest for one app (APP=…)
	docker build -t $(APP):latest ./apps/$(APP)

build-all: ## docker build both apps as :latest
	@set -e; for a in $(APPS); do $(MAKE) build-image APP=$$a; done

# ---------- security scans ----------
# `go run` pins each tool's version and verifies it against the Go checksum database.

scan-secrets: ## Scan the full git history for secrets (Gitleaks)
	go run github.com/zricethezav/gitleaks/v8@v8.30.1 git --redact --no-banner

scan-deps: ## Scan dependencies for known vulnerabilities (OSV-Scanner)
	go run github.com/google/osv-scanner/v2/cmd/osv-scanner@v2.8.1 scan source -r apps

scan-go: ## Report vulnerabilities the backend code can reach (govulncheck)
	cd apps/backend && go run golang.org/x/vuln/cmd/govulncheck@v1.11.0 ./...

# ---------- fleet / GitOps ----------

helm-template: ## Render the chart with prod values for one app (APP=…)
	@helm template $(APP)-prod fleet/charts/microservice -f fleet/env/prod/$(APP)-values.yaml

helm-validate: ## Lint the chart and check both rendered apps against the Kubernetes schemas
	@set -e; for a in $(APPS); do \
	  helm lint fleet/charts/microservice -f fleet/env/prod/$$a-values.yaml; \
	  out=$$($(MAKE) -s --no-print-directory helm-template APP=$$a); \
	  echo "$$out" | go run github.com/yannh/kubeconform/cmd/kubeconform@v0.8.0 -strict -summary; \
	done

argocd-apply: ## kubectl apply every ArgoCD Application in fleet/argocd
	kubectl apply -f fleet/argocd/

# ---------- cleanup ----------

clean: ## Remove the local app images and the frontend build
	-docker rmi -f $(APPS:%=%:latest)
	rm -rf apps/frontend/dist

# Policies go before Kyverno, which owns their CRD. The finalizer makes ArgoCD
# delete what each app deployed instead of leaving it behind.
cluster-destroy: ## Delete everything in fleet/ and ArgoCD from a cluster (CONTEXT=…)
	@test -n "$(CONTEXT)" || { echo "Set CONTEXT to the kubectl context to destroy"; exit 1; }
	@set -e; for a in policies kyverno frontend-prod backend-prod; do \
	  kubectl --context $(CONTEXT) -n argocd get application $$a >/dev/null 2>&1 || continue; \
	  kubectl --context $(CONTEXT) -n argocd patch application $$a --type merge \
	    -p '{"metadata":{"finalizers":["resources-finalizer.argocd.argoproj.io"]}}'; \
	  kubectl --context $(CONTEXT) -n argocd delete application $$a --timeout=180s; \
	done
	kubectl --context $(CONTEXT) delete namespace prod kyverno argocd --ignore-not-found
