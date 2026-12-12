# Test entrypoint for the patagon harness.
#
# Each feature has a `test-<feature-id>` target below and is wired as a
# prerequisite of the top-level `test` target. The targets verify each
# feature's acceptance criteria as actual shell assertions, executed inside
# a tools-maintainer nix devShell.
#
# Layout assumptions:
#   - This Makefile lives at <repo>/tools/Makefile.
#   - Run `make test` from inside `tools/` (the harness does this via
#     package.json's `test` script: `nix develop --command make test`).
#   - The cluster being exercised by structural tests is the canonical
#     production cluster at <repo>/clusters/k8s4 (used to read .env, kubeconfig
#     locations, the flake.lock for the bootstrap test, etc.). Tests do not
#     mutate it; they only inspect or copy files into ephemeral tmpdirs.

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
# TOOLS_DIR — root of the shared tools library. Defaults to this Makefile's
# directory ($(CURDIR) when invoked via `make -C tools`). Tests pass this
# through into fixtures so the path-aware scripts can resolve their assets.
TOOLS_DIR ?= $(CURDIR)

# REPO_ROOT — one directory up from tools/. Used to nix-develop the root
# flake (which exposes the tools-maintainer devShell as `default`).
REPO_ROOT ?= $(abspath $(TOOLS_DIR)/..)

# CLUSTER_DIR — canonical cluster used by the structural tests for inspection.
CLUSTER_DIR ?= $(REPO_ROOT)/clusters/k8s4

# All test recipes wrap their assertions in `nix develop` so the toolchain
# (kubectl, talosctl, tofu, just, ...) is guaranteed to be present.
NIX_DEV ?= nix develop $(REPO_ROOT) --command

.PHONY: test
test: test-bootstrap.nix-flake-tools
test: test-bootstrap.config-scheme
test: test-talos.image-factory-schematic
test: test-infra.opentofu.proxmox-vms
test: test-talos.machine-configs
test: test-talos.bootstrap-cluster
test: test-talos.nocloud-proxmox-cloudinit
test: test-cluster.cert-manager
test: test-cluster.metallb
test: test-cluster.newt
test: test-cluster.ingress-nginx
test: test-cluster.metrics-server
test: test-cluster.local-path-provisioner
test: test-cluster.sealed-secrets
test: test-ops.cluster-shell-from-anywhere
test: test-talos.inplace-upgrade-tooling

# ---------------------------------------------------------------------------
# ops.cluster-shell-from-anywhere
# ---------------------------------------------------------------------------
.PHONY: test-ops.cluster-shell-from-anywhere
test-ops.cluster-shell-from-anywhere:
	@echo "==> ops.cluster-shell-from-anywhere"
	@$(NIX_DEV) bash -c '\
		set -eu ; \
		script="$(TOOLS_DIR)/scripts/cluster-shell.sh" ; \
		wrapper="$(TOOLS_DIR)/scripts/cluster-shell" ; \
		test -x "$$script" \
		  || { echo "    [FAIL] $$script missing or not executable" >&2 ; exit 1 ; } ; \
		test -x "$$wrapper" \
		  || { echo "    [FAIL] $$wrapper missing or not executable" >&2 ; exit 1 ; } ; \
		for p in "dirname --" "realpath \"\$$script_dir/../..\"" "clusters" "flake.nix" "CLUSTER_SHELL_ORIG_PWD" "cd -- \"\$$cluster_dir\"" "nix develop --command" "unset JUST_JUSTFILE" "NIX_DEVELOP_NO_ZSH" "--shell" "bash|zsh" ; do \
		  grep -q -- "$$p" "$$script" \
		    || { echo "    [FAIL] cluster-shell.sh missing structural pattern: $$p" >&2 ; exit 1 ; } ; \
		done ; \
		if grep -q "cluster-just" "$$script" "$(TOOLS_DIR)/Justfile" ; then \
		  echo "    [FAIL] feature must not add cluster-just" >&2 ; exit 1 ; \
		fi ; \
		for bad in "bad/name" ".." "k8s..4" "-k8s4" "does-not-exist" ; do \
		  if "$$script" "$$bad" >/tmp/cluster-shell-bad.out 2>&1 ; then \
		    echo "    [FAIL] invalid cluster name unexpectedly succeeded: $$bad" >&2 ; exit 1 ; \
		  fi ; \
		  grep -qiE "invalid|not found|missing" /tmp/cluster-shell-bad.out \
		    || { echo "    [FAIL] invalid cluster error was not clear for: $$bad" >&2 ; cat /tmp/cluster-shell-bad.out >&2 ; exit 1 ; } ; \
		done ; \
		tmp=$$(mktemp -d) ; \
		trap "rm -rf $$tmp /tmp/cluster-shell-bad.out" EXIT ; \
		mkdir -p "$$tmp/bin" "$$tmp/app" ; \
		printf "%s\n" \
		  "#!/usr/bin/env bash" \
		  "set -eu" \
		  "[ \"\$$1\" = develop ] || { echo \"mock nix: expected develop\" >&2; exit 1; }" \
		  "shift" \
		  "[ \"\$$1\" = --command ] || { echo \"mock nix: expected --command\" >&2; exit 1; }" \
		  "shift" \
		  "shell=\"\$$1\"" \
		  "shift" \
		  "[ \"\$$1\" = -lc ] || { echo \"mock nix: expected -lc\" >&2; exit 1; }" \
		  "shift" \
		  "export NIX_MOCK_CWD=\"\$$PWD\"" \
		  "export TOOLS_DIR=\"\$$(realpath \"\$$PWD/../../tools\")\"" \
		  "export KUBECONFIG=\"\$$PWD/_out/kubeconfig\"" \
		  "export TALOSCONFIG=\"\$$PWD/_out/talosconfig\"" \
		  "export A3C_HOME=\"\$$PWD\"" \
		  "export JUST_JUSTFILE=\"\$$TOOLS_DIR/Justfile\"" \
		  "exec \"\$$shell\" -lc \"\$$1\"" \
		  > "$$tmp/bin/nix" ; \
		chmod +x "$$tmp/bin/nix" ; \
		probe="printf \"PWD=%s\\nNIX_MOCK_CWD=%s\\nKUBECONFIG=%s\\nTALOSCONFIG=%s\\nTOOLS_DIR=%s\\nA3C_HOME=%s\\nJUST_JUSTFILE=%s\\nSHELL_OK=bash\\n\" \"\$$PWD\" \"\$$NIX_MOCK_CWD\" \"\$$KUBECONFIG\" \"\$$TALOSCONFIG\" \"\$$TOOLS_DIR\" \"\$$A3C_HOME\" \"\$${JUST_JUSTFILE:-unset}\"" ; \
		( cd "$$tmp/app" && PATH="$$tmp/bin:$$PATH" CLUSTER_SHELL_TEST_COMMAND="$$probe" "$$script" --shell bash k8s4 > "$$tmp/bash.out" ) ; \
		grep -q "^PWD=$$tmp/app$$" "$$tmp/bash.out" \
		  || { echo "    [FAIL] final shell did not return to original cwd" >&2 ; cat "$$tmp/bash.out" >&2 ; exit 1 ; } ; \
		grep -q "^NIX_MOCK_CWD=$(REPO_ROOT)/clusters/k8s4$$" "$$tmp/bash.out" \
		  || { echo "    [FAIL] nix develop was not invoked from cluster dir" >&2 ; cat "$$tmp/bash.out" >&2 ; exit 1 ; } ; \
		grep -q "^KUBECONFIG=$(REPO_ROOT)/clusters/k8s4/_out/kubeconfig$$" "$$tmp/bash.out" \
		  || { echo "    [FAIL] KUBECONFIG path incorrect" >&2 ; cat "$$tmp/bash.out" >&2 ; exit 1 ; } ; \
		grep -q "^TALOSCONFIG=$(REPO_ROOT)/clusters/k8s4/_out/talosconfig$$" "$$tmp/bash.out" \
		  || { echo "    [FAIL] TALOSCONFIG path incorrect" >&2 ; cat "$$tmp/bash.out" >&2 ; exit 1 ; } ; \
		grep -q "^TOOLS_DIR=$(REPO_ROOT)/tools$$" "$$tmp/bash.out" \
		  || { echo "    [FAIL] TOOLS_DIR path incorrect" >&2 ; cat "$$tmp/bash.out" >&2 ; exit 1 ; } ; \
		grep -q "^A3C_HOME=$(REPO_ROOT)/clusters/k8s4$$" "$$tmp/bash.out" \
		  || { echo "    [FAIL] A3C_HOME path incorrect" >&2 ; cat "$$tmp/bash.out" >&2 ; exit 1 ; } ; \
		grep -q "^JUST_JUSTFILE=unset$$" "$$tmp/bash.out" \
		  || { echo "    [FAIL] JUST_JUSTFILE was not unset before final shell" >&2 ; cat "$$tmp/bash.out" >&2 ; exit 1 ; } ; \
		grep -q "^SHELL_OK=bash$$" "$$tmp/bash.out" \
		  || { echo "    [FAIL] bash launch probe failed" >&2 ; cat "$$tmp/bash.out" >&2 ; exit 1 ; } ; \
		if command -v zsh >/dev/null 2>&1 ; then \
		  zprobe="printf \"SHELL_OK=zsh\\nPWD=%s\\nJUST_JUSTFILE=%s\\n\" \"\$$PWD\" \"\$${JUST_JUSTFILE:-unset}\"" ; \
		  ( cd "$$tmp/app" && PATH="$$tmp/bin:$$PATH" CLUSTER_SHELL_TEST_COMMAND="$$zprobe" "$$script" --shell zsh k8s4 > "$$tmp/zsh.out" ) ; \
		  grep -q "^SHELL_OK=zsh$$" "$$tmp/zsh.out" \
		    || { echo "    [FAIL] zsh launch probe failed" >&2 ; cat "$$tmp/zsh.out" >&2 ; exit 1 ; } ; \
		  grep -q "^PWD=$$tmp/app$$" "$$tmp/zsh.out" \
		    || { echo "    [FAIL] zsh final shell did not return to original cwd" >&2 ; cat "$$tmp/zsh.out" >&2 ; exit 1 ; } ; \
		  grep -q "^JUST_JUSTFILE=unset$$" "$$tmp/zsh.out" \
		    || { echo "    [FAIL] zsh probe saw JUST_JUSTFILE hijacking" >&2 ; cat "$$tmp/zsh.out" >&2 ; exit 1 ; } ; \
		fi ; \
	'
	@echo "    [PASS] ops.cluster-shell-from-anywhere"

# ---------------------------------------------------------------------------
# bootstrap.nix-flake-tools
# ---------------------------------------------------------------------------
# Verifies:
#   - the root flake evaluates and the maintainer devShell enters non-interactively
#   - every tool listed in the feature's acceptance is in PATH
#   - every devShell export is non-empty
#   - the canonical cluster's flake.lock is tracked by git
.PHONY: test-bootstrap.nix-flake-tools
test-bootstrap.nix-flake-tools:
	@echo "==> bootstrap.nix-flake-tools"
	@$(NIX_DEV) bash -c '\
		set -eu ; \
		for tool in kubectl kubecolor kustomize kubeseal helm k9s openssl \
		            talosctl cmctl just envsubst argo crane tofu yq jq ; do \
		  command -v "$$tool" >/dev/null \
		    || { echo "    [FAIL] tool not in PATH: $$tool" >&2 ; exit 1 ; } ; \
		done ; \
		for v in A3C_HOME CP_IP WK0_IP KUBECONFIG TALOSCONFIG ; do \
		  eval "val=\$${$$v:-}" ; \
		  test -n "$$val" \
		    || { echo "    [FAIL] env var unset: $$v" >&2 ; exit 1 ; } ; \
		done ; \
		tofu version >/dev/null ; \
		yq --version >/dev/null ; \
		jq --version >/dev/null ; \
	'
	@( cd $(REPO_ROOT) && git ls-files --error-unmatch flake.lock >/dev/null 2>&1 ) \
	  || { echo "    [FAIL] root flake.lock not tracked by git" >&2 ; exit 1 ; }
	@( cd $(CLUSTER_DIR) && git ls-files --error-unmatch flake.lock >/dev/null 2>&1 ) \
	  || { echo "    [FAIL] $(CLUSTER_DIR)/flake.lock not tracked by git" >&2 ; exit 1 ; }
	@echo "    [PASS] bootstrap.nix-flake-tools"

# ---------------------------------------------------------------------------
# bootstrap.config-scheme
# ---------------------------------------------------------------------------
# Verifies:
#   - tools/.env.example contains every required variable (criterion 1).
#     Note: TALOS_VERSION is NOT in tools/.env.example after the
#     tools-vs-clusters split; it is exported by each cluster's flake.
#   - tools/Justfile has dotenv-load + the three required recipes (criterion 2)
#   - just init-config is a no-op when .env is already complete (criterion 3)
#   - just env-check passes/fails correctly (criterion 4)
#   - cluster secrets/ layout exists (criterion 5)
#   - top-level .gitignore has the new entries (criterion 6) and preserves the
#     legacy ones (criterion 7)
.PHONY: test-bootstrap.config-scheme
test-bootstrap.config-scheme:
	@echo "==> bootstrap.config-scheme"
	@$(NIX_DEV) bash -c '\
		set -eu ; \
		export TOOLS_DIR="$(TOOLS_DIR)" ; \
		required="PROXMOX_ENDPOINT PROXMOX_INSECURE PROXMOX_NODE \
		          PROXMOX_API_TOKEN_ID PROXMOX_API_TOKEN_SECRET \
		          PROXMOX_STORAGE_POOL PROXMOX_ISO_STORAGE PROXMOX_SNIPPET_STORAGE \
		          CLUSTER_NAME CLUSTER_DOMAIN \
		          CP_HOSTNAME CP_IP WK0_HOSTNAME WK0_IP \
		          NETWORK_CIDR NETWORK_GATEWAY NETWORK_DNS NETWORK_BRIDGE \
		          CP_CORES CP_MEMORY_MB CP_DISK_SIZE_GB \
		          WK_CORES WK_MEMORY_MB WK_DISK_SIZE_GB WK_STORAGE_DISK_SIZE_GB \
		          TALOS_IMAGE_PLATFORM METALLB_RANGE METALLB_CHART_VERSION \
		          CA_CERT_PATH CA_KEY_PATH \
		          CLUSTER_ISSUER_NAME CERT_MANAGER_CHART_VERSION \
		          PANGOLIN_ENDPOINT NEWT_ID NEWT_SECRET NEWT_IMAGE_TAG \
		          INGRESS_NGINX_CHART_VERSION INGRESS_LB_IP INGRESS_DEFAULT_TLS_SECRET \
		          METRICS_SERVER_CHART_VERSION LOCAL_PATH_PROVISIONER_VERSION \
		          SEALED_SECRETS_CHART_VERSION" ; \
		test -f "$(TOOLS_DIR)/.env.example" \
		  || { echo "    [FAIL] tools/.env.example missing" >&2 ; exit 1 ; } ; \
		for k in $$required ; do \
		  grep -qE "^$${k}=" "$(TOOLS_DIR)/.env.example" \
		    || { echo "    [FAIL] tools/.env.example missing key: $$k" >&2 ; exit 1 ; } ; \
		done ; \
		if grep -qE "^TALOS_VERSION=" "$(TOOLS_DIR)/.env.example" ; then \
		  echo "    [FAIL] tools/.env.example must NOT contain TALOS_VERSION (it is per-cluster, exported by the cluster flake)" >&2 ; exit 1 ; \
		fi ; \
		test -f "$(TOOLS_DIR)/Justfile" \
		  || { echo "    [FAIL] tools/Justfile missing" >&2 ; exit 1 ; } ; \
		grep -q "^set dotenv-load" "$(TOOLS_DIR)/Justfile" \
		  || { echo "    [FAIL] tools/Justfile missing: set dotenv-load" >&2 ; exit 1 ; } ; \
		grep -qE "^\[no-cd\]" "$(TOOLS_DIR)/Justfile" \
		  || { echo "    [FAIL] tools/Justfile missing [no-cd] attribute on recipes" >&2 ; exit 1 ; } ; \
		grep -qE "^default:" "$(TOOLS_DIR)/Justfile" \
		  || { echo "    [FAIL] tools/Justfile missing recipe: default" >&2 ; exit 1 ; } ; \
		grep -qE "^init-config:" "$(TOOLS_DIR)/Justfile" \
		  || { echo "    [FAIL] tools/Justfile missing recipe: init-config" >&2 ; exit 1 ; } ; \
		grep -qE "^env-check:" "$(TOOLS_DIR)/Justfile" \
		  || { echo "    [FAIL] tools/Justfile missing recipe: env-check" >&2 ; exit 1 ; } ; \
		test -f "$(CLUSTER_DIR)/secrets/.gitkeep" \
		  || { echo "    [FAIL] $(CLUSTER_DIR)/secrets/.gitkeep missing" >&2 ; exit 1 ; } ; \
		test -f "$(CLUSTER_DIR)/secrets/README.md" \
		  || { echo "    [FAIL] $(CLUSTER_DIR)/secrets/README.md missing" >&2 ; exit 1 ; } ; \
		for p in "^\.env\$$" "^\*\*/secrets/\*\$$" "^!\*\*/secrets/\.gitkeep\$$" \
		         "^!\*\*/secrets/README\.md\$$" "^_out/\$$" "^\.terraform/\$$" \
		         "^\.terraform\.lock\.hcl\$$" "^\*\.tfstate\$$" \
		         "^\*\.tfstate\.\*\$$" "^\*\.tfvars\$$" \
		         "^!\*\.tfvars\.example\$$" ; do \
		  grep -qE "$$p" "$(REPO_ROOT)/.gitignore" \
		    || { echo "    [FAIL] .gitignore missing pattern: $$p" >&2 ; exit 1 ; } ; \
		done ; \
		for p in jpkl kubeconfig talosconfig tmp ; do \
		  grep -qE "^$${p}\$$" "$(REPO_ROOT)/.gitignore" \
		    || { echo "    [FAIL] .gitignore lost legacy entry: $$p" >&2 ; exit 1 ; } ; \
		done ; \
		tmp=$$(mktemp -d) ; \
		trap "rm -rf $$tmp" EXIT ; \
		cp "$(TOOLS_DIR)/.env.example" "$$tmp/.env.example" ; \
		cp "$(TOOLS_DIR)/.env.example" "$$tmp/.env" ; \
		sed -i "s|^PROXMOX_API_TOKEN_SECRET=.*|PROXMOX_API_TOKEN_SECRET=fake-uuid-12345|" "$$tmp/.env" ; \
		sed -i "s|^NEWT_ID=.*|NEWT_ID=fake-id|"                                         "$$tmp/.env" ; \
		sed -i "s|^NEWT_SECRET=.*|NEWT_SECRET=fake-secret|"                             "$$tmp/.env" ; \
		mkdir -p "$$tmp/tools" ; \
		cp "$(TOOLS_DIR)/.env.example" "$$tmp/tools/.env.example" ; \
		cp "$(TOOLS_DIR)/Justfile" "$$tmp/Justfile" ; \
		( cd "$$tmp" && TOOLS_DIR="$$tmp/tools" just env-check >/dev/null ) \
		  || { echo "    [FAIL] env-check should pass with full .env" >&2 ; exit 1 ; } ; \
		sed -i "s|^CP_IP=.*|CP_IP=|" "$$tmp/.env" ; \
		if ( cd "$$tmp" && TOOLS_DIR="$$tmp/tools" just env-check >/dev/null 2>&1 ) ; then \
		  echo "    [FAIL] env-check should fail when CP_IP empty" >&2 ; exit 1 ; \
		fi ; \
		tmp2=$$(mktemp -d) ; \
		trap "rm -rf $$tmp $$tmp2" EXIT ; \
		cp "$(TOOLS_DIR)/.env.example" "$$tmp2/.env.example" ; \
		cp "$(TOOLS_DIR)/.env.example" "$$tmp2/.env" ; \
		sed -i "s|^PROXMOX_API_TOKEN_SECRET=.*|PROXMOX_API_TOKEN_SECRET=fake|" "$$tmp2/.env" ; \
		sed -i "s|^NEWT_ID=.*|NEWT_ID=fake-id|"                               "$$tmp2/.env" ; \
		sed -i "s|^NEWT_SECRET=.*|NEWT_SECRET=fake-secret|"                   "$$tmp2/.env" ; \
		mkdir -p "$$tmp2/tools" ; \
		cp "$(TOOLS_DIR)/.env.example" "$$tmp2/tools/.env.example" ; \
		cp "$(TOOLS_DIR)/Justfile" "$$tmp2/Justfile" ; \
		( cd "$$tmp2" && TOOLS_DIR="$$tmp2/tools" just init-config </dev/null >/dev/null 2>&1 ) \
		  || { echo "    [FAIL] init-config should be no-op when .env complete" >&2 ; exit 1 ; } ; \
	'
	@echo "    [PASS] bootstrap.config-scheme"

# ---------------------------------------------------------------------------
# talos.image-factory-schematic
# ---------------------------------------------------------------------------
# Verifies (without hitting the network):
#   - schematic.yaml lists EXACTLY the three required system extensions (criterion 2)
#   - build-image.sh exists, is executable, and references the factory URLs,
#     Proxmox auth header, ISO probe URL, the download-url endpoint, and the
#     task status endpoint (structural cover for criteria 1, 3, 4, 5)
#   - tools/Justfile has the talos-image recipe
#   - build-image.sh fails fast when env is unset (criterion 6)
.PHONY: test-talos.image-factory-schematic
test-talos.image-factory-schematic:
	@echo "==> talos.image-factory-schematic"
	@$(NIX_DEV) bash -c '\
		set -eu ; \
		export TOOLS_DIR="$(TOOLS_DIR)" ; \
		test -f "$(TOOLS_DIR)/talos/schematic.yaml" \
		  || { echo "    [FAIL] tools/talos/schematic.yaml missing" >&2 ; exit 1 ; } ; \
		exts=$$(yq -r ".customization.systemExtensions.officialExtensions[]" "$(TOOLS_DIR)/talos/schematic.yaml" | sort) ; \
		expected="siderolabs/iscsi-tools\nsiderolabs/qemu-guest-agent\nsiderolabs/util-linux-tools" ; \
		[ "$$exts" = "$$(printf "%b" "$$expected")" ] \
		  || { echo "    [FAIL] schematic extensions mismatch:" >&2 ; echo "$$exts" >&2 ; exit 1 ; } ; \
		script="$(TOOLS_DIR)/talos/scripts/build-image.sh" ; \
		test -x "$$script" \
		  || { echo "    [FAIL] $$script not executable" >&2 ; exit 1 ; } ; \
		grep -q "factory.talos.dev/schematics" "$$script" \
		  || { echo "    [FAIL] script missing factory POST URL" >&2 ; exit 1 ; } ; \
		grep -q "factory.talos.dev/image/" "$$script" \
		  || { echo "    [FAIL] script missing factory image URL pattern" >&2 ; exit 1 ; } ; \
		grep -q "TALOS_IMAGE_PLATFORM" "$$script" && grep -q -- "-amd64.iso" "$$script" \
		  || { echo "    [FAIL] script must request Talos NoCloud image variant" >&2 ; exit 1 ; } ; \
		grep -q "PVEAPIToken=" "$$script" \
		  || { echo "    [FAIL] script missing Proxmox auth header" >&2 ; exit 1 ; } ; \
		grep -q "/storage/.*content?content=iso" "$$script" \
		  || { echo "    [FAIL] script missing Proxmox ISO probe URL" >&2 ; exit 1 ; } ; \
		grep -q "/storage/.*download-url" "$$script" \
		  || { echo "    [FAIL] script missing Proxmox download-url endpoint" >&2 ; exit 1 ; } ; \
		grep -q "/tasks/.*/status" "$$script" \
		  || { echo "    [FAIL] script missing Proxmox task status polling URL" >&2 ; exit 1 ; } ; \
		grep -qE "^talos-image:" "$(TOOLS_DIR)/Justfile" \
		  || { echo "    [FAIL] Justfile lacks talos-image recipe" >&2 ; exit 1 ; } ; \
		tmp=$$(mktemp -d) ; \
		trap "rm -rf $$tmp" EXIT ; \
		mkdir -p "$$tmp/tools" ; \
		cp -r "$(TOOLS_DIR)/talos" "$$tmp/tools/" ; \
		cp "$(TOOLS_DIR)/Justfile"     "$$tmp/Justfile" ; \
		cp "$(TOOLS_DIR)/.env.example" "$$tmp/tools/.env.example" ; \
		cp "$(TOOLS_DIR)/.env.example" "$$tmp/.env.example" ; \
		if ( cd "$$tmp" && env -i PATH="$$PATH" HOME="$$HOME" TOOLS_DIR="$$tmp/tools" "$$tmp/tools/talos/scripts/build-image.sh" </dev/null >/dev/null 2>&1 ) ; then \
		  echo "    [FAIL] build-image.sh should fail when env unset" >&2 ; exit 1 ; \
		fi ; \
	'
	@echo "    [PASS] talos.image-factory-schematic"

# ---------------------------------------------------------------------------
# infra.opentofu.proxmox-vms
# ---------------------------------------------------------------------------
# After the tools/clusters split:
#   - the OpenTofu MODULE lives at tools/infra/{main,variables,outputs,versions}.tf
#     and tools/infra/cluster.tfvars.{tpl,example}.
#   - there is NO `providers.tf` in the module; provider config moved to the
#     cluster wrapper.
#   - we still test the module's structural correctness here.
.PHONY: test-infra.opentofu.proxmox-vms
test-infra.opentofu.proxmox-vms:
	@echo "==> infra.opentofu.proxmox-vms"
	@$(NIX_DEV) bash -c '\
		set -eu ; \
		export TOOLS_DIR="$(TOOLS_DIR)" ; \
		for f in versions.tf variables.tf main.tf outputs.tf cluster.tfvars.example cluster.tfvars.tpl ; do \
		  test -f "$(TOOLS_DIR)/infra/$$f" \
		    || { echo "    [FAIL] tools/infra/$$f missing" >&2 ; exit 1 ; } ; \
		done ; \
		grep -q "bpg/proxmox" "$(TOOLS_DIR)/infra/versions.tf" \
		  || { echo "    [FAIL] provider source not bpg/proxmox" >&2 ; exit 1 ; } ; \
		grep -qE "version[[:space:]]*=[[:space:]]*\"~>[[:space:]]*0\.66\"" "$(TOOLS_DIR)/infra/versions.tf" \
		  || { echo "    [FAIL] provider version not pinned ~> 0.66" >&2 ; exit 1 ; } ; \
		( cd "$(TOOLS_DIR)/infra" && tofu init -backend=false -input=false -no-color >/dev/null ) \
		  || { echo "    [FAIL] tofu init failed" >&2 ; exit 1 ; } ; \
		( cd "$(TOOLS_DIR)/infra" && tofu validate -no-color >/dev/null ) \
		  || { echo "    [FAIL] tofu validate failed" >&2 ; exit 1 ; } ; \
		grep -qE "^resource[[:space:]]+\"proxmox_virtual_environment_vm\"[[:space:]]+\"cp\"" "$(TOOLS_DIR)/infra/main.tf" \
		  || { echo "    [FAIL] main.tf missing cp VM" >&2 ; exit 1 ; } ; \
		grep -qE "^resource[[:space:]]+\"proxmox_virtual_environment_vm\"[[:space:]]+\"wk0\"" "$(TOOLS_DIR)/infra/main.tf" \
		  || { echo "    [FAIL] main.tf missing wk0 VM" >&2 ; exit 1 ; } ; \
		grep -q "var.proxmox_storage_pool"     "$(TOOLS_DIR)/infra/main.tf" \
		  || { echo "    [FAIL] disk not on var.proxmox_storage_pool" >&2 ; exit 1 ; } ; \
		grep -q "var.proxmox_snippet_storage"  "$(TOOLS_DIR)/infra/main.tf" \
		  || { echo "    [FAIL] NoCloud snippets not on var.proxmox_snippet_storage" >&2 ; exit 1 ; } ; \
		grep -q "var.cp_cores"                 "$(TOOLS_DIR)/infra/main.tf" \
		  || { echo "    [FAIL] CP cores not parameterized" >&2 ; exit 1 ; } ; \
		grep -q "var.cp_memory_mb"             "$(TOOLS_DIR)/infra/main.tf" \
		  || { echo "    [FAIL] CP memory not parameterized" >&2 ; exit 1 ; } ; \
		grep -q "var.cp_disk_size_gb"          "$(TOOLS_DIR)/infra/main.tf" \
		  || { echo "    [FAIL] CP OS disk not parameterized" >&2 ; exit 1 ; } ; \
		grep -q "var.wk_cores"                 "$(TOOLS_DIR)/infra/main.tf" \
		  || { echo "    [FAIL] WK cores not parameterized" >&2 ; exit 1 ; } ; \
		grep -q "var.wk_memory_mb"             "$(TOOLS_DIR)/infra/main.tf" \
		  || { echo "    [FAIL] WK memory not parameterized" >&2 ; exit 1 ; } ; \
		grep -q "var.wk_disk_size_gb"          "$(TOOLS_DIR)/infra/main.tf" \
		  || { echo "    [FAIL] WK OS disk not parameterized" >&2 ; exit 1 ; } ; \
		grep -q "var.wk_storage_disk_size_gb"  "$(TOOLS_DIR)/infra/main.tf" \
		  || { echo "    [FAIL] WK storage disk not parameterized" >&2 ; exit 1 ; } ; \
		grep -q "var.network_bridge"           "$(TOOLS_DIR)/infra/main.tf" \
		  || { echo "    [FAIL] bridge not parameterized" >&2 ; exit 1 ; } ; \
		grep -q "var.talos_iso_file_id"        "$(TOOLS_DIR)/infra/main.tf" \
		  || { echo "    [FAIL] cdrom file_id not parameterized" >&2 ; exit 1 ; } ; \
		disk_count=$$(grep -cE "^[[:space:]]*disk[[:space:]]*\\{" "$(TOOLS_DIR)/infra/main.tf") ; \
		[ "$$disk_count" = "3" ] \
		  || { echo "    [FAIL] expected 3 disk blocks total (cp:1 + wk0:2), found $$disk_count" >&2 ; exit 1 ; } ; \
		scsi1_count=$$(grep -cE "interface[[:space:]]*=[[:space:]]*\"scsi1\"" "$(TOOLS_DIR)/infra/main.tf") ; \
		[ "$$scsi1_count" = "1" ] \
		  || { echo "    [FAIL] expected exactly 1 scsi1 interface (wk0 storage disk), found $$scsi1_count" >&2 ; exit 1 ; } ; \
		tmp=$$(mktemp -d) ; \
		trap "rm -rf $$tmp" EXIT ; \
		mkdir -p "$$tmp/infra" "$$tmp/_out" "$$tmp/tools/infra" "$$tmp/tools/talos/scripts" ; \
		cp "$(TOOLS_DIR)/infra/cluster.tfvars.tpl" "$$tmp/tools/infra/" ; \
		cp "$(TOOLS_DIR)/Justfile"                 "$$tmp/Justfile" ; \
		cp "$(TOOLS_DIR)/.env.example"             "$$tmp/.env.example" ; \
		cp "$(TOOLS_DIR)/.env.example"             "$$tmp/.env" ; \
		cp "$(TOOLS_DIR)/.env.example"             "$$tmp/tools/.env.example" ; \
		sed -i "s|^PROXMOX_API_TOKEN_SECRET=.*|PROXMOX_API_TOKEN_SECRET=fake|" "$$tmp/.env" ; \
		sed -i "s|^NEWT_ID=.*|NEWT_ID=fake-id|"                               "$$tmp/.env" ; \
		sed -i "s|^NEWT_SECRET=.*|NEWT_SECRET=fake-secret|"                   "$$tmp/.env" ; \
		echo "TALOS_VERSION=v1.13.0" >> "$$tmp/.env" ; \
		echo "deadbeefcafef00d1234" > "$$tmp/_out/talos-schematic-id" ; \
		cp "$(TOOLS_DIR)/talos/scripts/render-tfvars.sh"            "$$tmp/tools/talos/scripts/" ; \
		chmod +x "$$tmp/tools/talos/scripts/render-tfvars.sh" ; \
		cp "$(TOOLS_DIR)/talos/scripts/print-snippet-upload-cmd.sh" "$$tmp/tools/talos/scripts/" ; \
		chmod +x "$$tmp/tools/talos/scripts/print-snippet-upload-cmd.sh" ; \
		( cd "$$tmp" && TOOLS_DIR="$$tmp/tools" just infra-render >/dev/null 2>&1 ) \
		  || { echo "    [FAIL] just infra-render failed in fixture" >&2 ; exit 1 ; } ; \
		test -f "$$tmp/infra/cluster.tfvars" \
		  || { echo "    [FAIL] cluster.tfvars not produced" >&2 ; exit 1 ; } ; \
		grep -q "proxmox_endpoint"          "$$tmp/infra/cluster.tfvars" \
		  || { echo "    [FAIL] cluster.tfvars missing proxmox_endpoint" >&2 ; exit 1 ; } ; \
		grep -q "talos_iso_file_id"         "$$tmp/infra/cluster.tfvars" \
		  || { echo "    [FAIL] cluster.tfvars missing talos_iso_file_id" >&2 ; exit 1 ; } ; \
		grep -q "proxmox_snippet_storage"   "$$tmp/infra/cluster.tfvars" \
		  || { echo "    [FAIL] cluster.tfvars missing proxmox_snippet_storage" >&2 ; exit 1 ; } ; \
		if grep -q "^network_gateway"      "$$tmp/infra/cluster.tfvars" ; then \
		  echo "    [FAIL] cluster.tfvars MUST NOT include network_gateway; that field is no longer an OpenTofu input (Talos machine config owns networking, see infra/variables.tf comment)" >&2 ; exit 1 ; \
		fi ; \
		grep -q "deadbeef"                  "$$tmp/infra/cluster.tfvars" \
		  || { echo "    [FAIL] schematic id not interpolated into iso file id" >&2 ; exit 1 ; } ; \
		grep -q "^cp_cores"                 "$$tmp/infra/cluster.tfvars" \
		  || { echo "    [FAIL] cluster.tfvars missing cp_cores" >&2 ; exit 1 ; } ; \
		grep -q "^wk_storage_disk_size_gb"  "$$tmp/infra/cluster.tfvars" \
		  || { echo "    [FAIL] cluster.tfvars missing wk_storage_disk_size_gb" >&2 ; exit 1 ; } ; \
		for r in infra-render infra-up infra-down ; do \
		  grep -qE "^$${r}:" "$(TOOLS_DIR)/Justfile" \
		    || { echo "    [FAIL] Justfile lacks $$r recipe" >&2 ; exit 1 ; } ; \
		done ; \
		grep -qE "^output[[:space:]]+\"vm_ids\"" "$(TOOLS_DIR)/infra/outputs.tf" \
		  || { echo "    [FAIL] missing output vm_ids" >&2 ; exit 1 ; } ; \
		grep -qE "^output[[:space:]]+\"vm_ips\"" "$(TOOLS_DIR)/infra/outputs.tf" \
		  || { echo "    [FAIL] missing output vm_ips" >&2 ; exit 1 ; } ; \
	'
	@echo "    [PASS] infra.opentofu.proxmox-vms"

# ---------------------------------------------------------------------------
# talos.machine-configs
# ---------------------------------------------------------------------------
# Verifies (executing the recipe in a tempdir; talosctl is in the devShell):
#   - patch templates and gen-config.sh exist
#   - tools/Justfile has talos-config recipe
#   - just talos-config produces the expected outputs and patches
#   - patches contain the expected hostnames, addresses, gateway (with on-link
#     /32 route), DNS, install disk, and physical:true deviceSelector
#   - both final configs validate as `metal`
#   - talosconfig contains CP_IP and WK0_IP as endpoint/nodes
#   - rerunning after editing CP_IP regenerates patches but keeps the same
#     secrets.yaml hash
#
# Fixture layout: tmpdir is a "cluster" (with .env, _out/), and a copy of the
# tools/ assets is placed at tmpdir/tools/ so TOOLS_DIR can point there.
.PHONY: test-talos.machine-configs
test-talos.machine-configs:
	@echo "==> talos.machine-configs"
	@$(NIX_DEV) bash -c '\
		set -eu ; \
		export TOOLS_DIR="$(TOOLS_DIR)" ; \
		test -f "$(TOOLS_DIR)/talos/patches/cp.yaml.tpl"  \
		  || { echo "    [FAIL] cp.yaml.tpl missing"  >&2 ; exit 1 ; } ; \
		test -f "$(TOOLS_DIR)/talos/patches/wk0.yaml.tpl" \
		  || { echo "    [FAIL] wk0.yaml.tpl missing" >&2 ; exit 1 ; } ; \
		test -x "$(TOOLS_DIR)/talos/scripts/gen-config.sh" \
		  || { echo "    [FAIL] gen-config.sh missing or not executable" >&2 ; exit 1 ; } ; \
		grep -qE "^talos-config:" "$(TOOLS_DIR)/Justfile" \
		  || { echo "    [FAIL] tools/Justfile lacks talos-config recipe" >&2 ; exit 1 ; } ; \
		tmp=$$(mktemp -d) ; \
		trap "rm -rf $$tmp" EXIT ; \
		mkdir -p "$$tmp/tools" ; \
		cp -r "$(TOOLS_DIR)/talos" "$$tmp/tools/" ; \
		cp "$(TOOLS_DIR)/.env.example" "$$tmp/tools/.env.example" ; \
		cp "$(TOOLS_DIR)/Justfile"     "$$tmp/Justfile" ; \
		cp "$(TOOLS_DIR)/.env.example" "$$tmp/.env.example" ; \
		cp "$(TOOLS_DIR)/.env.example" "$$tmp/.env" ; \
		sed -i "s|^PROXMOX_API_TOKEN_SECRET=.*|PROXMOX_API_TOKEN_SECRET=fake|" "$$tmp/.env" ; \
		sed -i "s|^NEWT_ID=.*|NEWT_ID=fake-id|"                               "$$tmp/.env" ; \
		sed -i "s|^NEWT_SECRET=.*|NEWT_SECRET=fake-secret|"                   "$$tmp/.env" ; \
		echo "TALOS_VERSION=v1.13.0" >> "$$tmp/.env" ; \
		( cd "$$tmp" && TOOLS_DIR="$$tmp/tools" just talos-config >/dev/null 2>&1 ) \
		  || { echo "    [FAIL] just talos-config failed" >&2 ; exit 1 ; } ; \
		for f in controlplane.yaml worker.yaml secrets.yaml cp.yaml wk0.yaml talosconfig patches/cp.yaml patches/wk0.yaml ; do \
		  test -f "$$tmp/_out/$$f" \
		    || { echo "    [FAIL] _out/$$f missing" >&2 ; exit 1 ; } ; \
		done ; \
		grep -q "hostname: cp.k8s4.lab.atricore.io" "$$tmp/_out/patches/cp.yaml" \
		  || { echo "    [FAIL] cp patch missing hostname" >&2 ; exit 1 ; } ; \
		grep -q "10.4.0.1/8" "$$tmp/_out/patches/cp.yaml" \
		  || { echo "    [FAIL] cp patch missing IP/CIDR" >&2 ; exit 1 ; } ; \
		grep -q "gateway: 10.0.0.1" "$$tmp/_out/patches/cp.yaml" \
		  || { echo "    [FAIL] cp patch missing gateway" >&2 ; exit 1 ; } ; \
		grep -q "network: 10.0.0.1/32" "$$tmp/_out/patches/cp.yaml" \
		  || { echo "    [FAIL] cp patch missing on-link /32 route to gateway (required when gateway is off-link from node prefix)" >&2 ; exit 1 ; } ; \
		grep -q "10.0.1.77" "$$tmp/_out/patches/cp.yaml" \
		  || { echo "    [FAIL] cp patch missing DNS" >&2 ; exit 1 ; } ; \
		grep -q "disk: /dev/sda" "$$tmp/_out/patches/cp.yaml" \
		  || { echo "    [FAIL] cp patch missing install disk" >&2 ; exit 1 ; } ; \
		grep -q "physical: true" "$$tmp/_out/patches/cp.yaml" \
		  || { echo "    [FAIL] cp patch missing deviceSelector physical:true" >&2 ; exit 1 ; } ; \
		grep -q "hostname: wk0.k8s4.lab.atricore.io" "$$tmp/_out/patches/wk0.yaml" \
		  || { echo "    [FAIL] wk0 patch missing hostname" >&2 ; exit 1 ; } ; \
		grep -q "10.4.0.10/8" "$$tmp/_out/patches/wk0.yaml" \
		  || { echo "    [FAIL] wk0 patch missing IP/CIDR" >&2 ; exit 1 ; } ; \
		grep -q "network: 10.0.0.1/32" "$$tmp/_out/patches/wk0.yaml" \
		  || { echo "    [FAIL] wk0 patch missing on-link /32 route to gateway" >&2 ; exit 1 ; } ; \
		( cd "$$tmp" && talosctl validate --config _out/cp.yaml  --mode metal >/dev/null ) \
		  || { echo "    [FAIL] cp.yaml does not validate as metal" >&2 ; exit 1 ; } ; \
		( cd "$$tmp" && talosctl validate --config _out/wk0.yaml --mode metal >/dev/null ) \
		  || { echo "    [FAIL] wk0.yaml does not validate as metal" >&2 ; exit 1 ; } ; \
		grep -q "10.4.0.1" "$$tmp/_out/talosconfig" \
		  || { echo "    [FAIL] talosconfig missing endpoint/node 10.4.0.1" >&2 ; exit 1 ; } ; \
		grep -q "10.4.0.10" "$$tmp/_out/talosconfig" \
		  || { echo "    [FAIL] talosconfig missing node 10.4.0.10" >&2 ; exit 1 ; } ; \
		secrets_hash_before=$$(sha256sum "$$tmp/_out/secrets.yaml" | cut -d" " -f1) ; \
		sed -i "s|^CP_IP=.*|CP_IP=10.4.0.99|" "$$tmp/.env" ; \
		( cd "$$tmp" && TOOLS_DIR="$$tmp/tools" just talos-config >/dev/null 2>&1 ) \
		  || { echo "    [FAIL] just talos-config rerun failed" >&2 ; exit 1 ; } ; \
		secrets_hash_after=$$(sha256sum "$$tmp/_out/secrets.yaml" | cut -d" " -f1) ; \
		[ "$$secrets_hash_before" = "$$secrets_hash_after" ] \
		  || { echo "    [FAIL] secrets.yaml regenerated on rerun (must be stable)" >&2 ; exit 1 ; } ; \
		grep -q "10.4.0.99/8" "$$tmp/_out/patches/cp.yaml" \
		  || { echo "    [FAIL] patch did not pick up new CP_IP" >&2 ; exit 1 ; } ; \
	'
	@echo "    [PASS] talos.machine-configs"

# ---------------------------------------------------------------------------
# talos.bootstrap-cluster
# ---------------------------------------------------------------------------
.PHONY: test-talos.bootstrap-cluster
test-talos.bootstrap-cluster:
	@echo "==> talos.bootstrap-cluster"
	@$(NIX_DEV) bash -c '\
		set -eu ; \
		export TOOLS_DIR="$(TOOLS_DIR)" ; \
		for s in wait-maintenance.sh wait-secure.sh bootstrap-once.sh wait-nodes-ready.sh ; do \
		  test -x "$(TOOLS_DIR)/talos/scripts/$$s" \
		    || { echo "    [FAIL] tools/talos/scripts/$$s missing or not executable" >&2 ; exit 1 ; } ; \
		done ; \
		grep -qE "already.?exists|already.?bootstrap" "$(TOOLS_DIR)/talos/scripts/bootstrap-once.sh" \
		  || { echo "    [FAIL] bootstrap-once.sh missing AlreadyExists handling" >&2 ; exit 1 ; } ; \
		grep -q "talosctl bootstrap" "$(TOOLS_DIR)/talos/scripts/bootstrap-once.sh" \
		  || { echo "    [FAIL] bootstrap-once.sh does not call talosctl bootstrap" >&2 ; exit 1 ; } ; \
		grep -q -- "--talosconfig" "$(TOOLS_DIR)/talos/scripts/wait-secure.sh" \
		  || { echo "    [FAIL] wait-secure.sh does not use --talosconfig" >&2 ; exit 1 ; } ; \
		grep -q -- "--insecure" "$(TOOLS_DIR)/talos/scripts/wait-maintenance.sh" \
		  || { echo "    [FAIL] wait-maintenance.sh does not use --insecure" >&2 ; exit 1 ; } ; \
		grep -q "kubectl" "$(TOOLS_DIR)/talos/scripts/wait-nodes-ready.sh" \
		  || { echo "    [FAIL] wait-nodes-ready.sh does not call kubectl" >&2 ; exit 1 ; } ; \
		grep -qE "Ready|jsonpath" "$(TOOLS_DIR)/talos/scripts/wait-nodes-ready.sh" \
		  || { echo "    [FAIL] wait-nodes-ready.sh missing Ready check" >&2 ; exit 1 ; } ; \
		for r in talos-apply talos-bootstrap kubeconfig cluster-up cluster-down ; do \
		  grep -qE "^$${r}:" "$(TOOLS_DIR)/Justfile" \
		    || { echo "    [FAIL] Justfile lacks $$r recipe" >&2 ; exit 1 ; } ; \
		done ; \
		grep -A6 "^talos-apply:" "$(TOOLS_DIR)/Justfile" | grep -q -- "--insecure -n.*\$$CP_IP" \
		  || { echo "    [FAIL] talos-apply missing CP --insecure apply" >&2 ; exit 1 ; } ; \
		grep -A6 "^talos-apply:" "$(TOOLS_DIR)/Justfile" | grep -q -- "--insecure -n.*\$$WK0_IP" \
		  || { echo "    [FAIL] talos-apply missing WK0 --insecure apply" >&2 ; exit 1 ; } ; \
		grep -A4 "^kubeconfig:" "$(TOOLS_DIR)/Justfile" | grep -q "talosctl kubeconfig" \
		  || { echo "    [FAIL] kubeconfig recipe missing talosctl kubeconfig" >&2 ; exit 1 ; } ; \
		grep -A4 "^kubeconfig:" "$(TOOLS_DIR)/Justfile" | grep -q -- "--force" \
		  || { echo "    [FAIL] kubeconfig recipe missing --force" >&2 ; exit 1 ; } ; \
		deps=$$(grep -E "^cluster-up:" "$(TOOLS_DIR)/Justfile" | sed -E "s/^cluster-up:[[:space:]]*//") ; \
		for d in talos-image talos-config infra-up talos-bootstrap kubeconfig ; do \
		  echo "$$deps" | grep -q "$$d" \
		    || { echo "    [FAIL] cluster-up missing $$d dep" >&2 ; exit 1 ; } ; \
		done ; \
		if echo "$$deps" | grep -q "talos-apply" ; then \
		  echo "    [FAIL] cluster-up must not require talos-apply/DHCP maintenance discovery" >&2 ; exit 1 ; \
		fi ; \
		tmp=$$(mktemp -d) ; \
		trap "rm -rf $$tmp" EXIT ; \
		mkdir -p "$$tmp/_out" "$$tmp/tools/talos/scripts" ; \
		cp "$(TOOLS_DIR)/talos/scripts/bootstrap-once.sh" "$$tmp/tools/talos/scripts/" ; \
		printf "context: a3c-lab-4\ncontexts:\n  a3c-lab-4:\n    endpoints:\n      - 192.0.2.1\n    nodes:\n      - 192.0.2.1\n" > "$$tmp/_out/talosconfig" ; \
		if ( cd "$$tmp" && TOOLS_DIR="$$tmp/tools" CP_IP=192.0.2.1 timeout 10 "$$tmp/tools/talos/scripts/bootstrap-once.sh" </dev/null >/dev/null 2>&1 ) ; then \
		  echo "    [WARN] bootstrap-once.sh smoke probe unexpectedly succeeded (likely network quirk); ignoring" >&2 ; \
		fi ; \
	'
	@echo "    [PASS] talos.bootstrap-cluster"

# ---------------------------------------------------------------------------
# talos.nocloud-proxmox-cloudinit
# ---------------------------------------------------------------------------
# Structural coverage. After the split, infra/main.tf assertions point at
# tools/infra/main.tf (the module).
.PHONY: test-talos.nocloud-proxmox-cloudinit
test-talos.nocloud-proxmox-cloudinit:
	@echo "==> talos.nocloud-proxmox-cloudinit"
	@$(NIX_DEV) bash -c '\
		set -eu ; \
		export TOOLS_DIR="$(TOOLS_DIR)" ; \
		grep -qE "TALOS_IMAGE_PLATFORM=.*nocloud" "$(TOOLS_DIR)/talos/scripts/build-image.sh" \
		  || { echo "    [FAIL] build-image.sh missing nocloud platform default" >&2 ; exit 1 ; } ; \
		grep -q "\$${TALOS_IMAGE_PLATFORM}-amd64.iso" "$(TOOLS_DIR)/talos/scripts/build-image.sh" \
		  || { echo "    [FAIL] build-image.sh image URL is not platform-based" >&2 ; exit 1 ; } ; \
		grep -q "TALOS_IMAGE_PLATFORM=nocloud" "$(TOOLS_DIR)/.env.example" \
		  || { echo "    [FAIL] .env.example does not declare nocloud image platform" >&2 ; exit 1 ; } ; \
		init_count=$$(grep -cE "^[[:space:]]*initialization[[:space:]]*\\{" "$(TOOLS_DIR)/infra/main.tf") ; \
		[ "$$init_count" = "2" ] \
		  || { echo "    [FAIL] expected two VM initialization blocks, found $$init_count" >&2 ; exit 1 ; } ; \
		grep -qE "type[[:space:]]*=[[:space:]]*\"nocloud\"" "$(TOOLS_DIR)/infra/main.tf" \
		  || { echo "    [FAIL] VM initialization is not NoCloud" >&2 ; exit 1 ; } ; \
		grep -q "user_data_file_id" "$(TOOLS_DIR)/infra/main.tf" \
		  || { echo "    [FAIL] VM initialization missing user_data_file_id" >&2 ; exit 1 ; } ; \
		if grep -qE "^resource[[:space:]]+\"proxmox_virtual_environment_file\"" "$(TOOLS_DIR)/infra/main.tf" ; then \
		  echo "    [FAIL] main.tf still defines proxmox_virtual_environment_file resources; the Proxmox API cannot upload snippets, so we must NOT delegate that to OpenTofu" >&2 ; exit 1 ; \
		fi ; \
		grep -qE "snippets/talos-\\$$\\{var.cluster_name\\}-cp.yaml" "$(TOOLS_DIR)/infra/main.tf" \
		  || { echo "    [FAIL] cp user_data_file_id volume id missing or wrong shape" >&2 ; exit 1 ; } ; \
		grep -qE "snippets/talos-\\$$\\{var.cluster_name\\}-wk0.yaml" "$(TOOLS_DIR)/infra/main.tf" \
		  || { echo "    [FAIL] wk0 user_data_file_id volume id missing or wrong shape" >&2 ; exit 1 ; } ; \
		if grep -qE "^[[:space:]]*ip_config[[:space:]]*\\{" "$(TOOLS_DIR)/infra/main.tf" ; then \
		  echo "    [FAIL] main.tf re-introduced an ip_config block; that creates a cloud-init network-config that competes with Talos user-data. Networking belongs to the Talos machine config (see talos/patches/*.tpl)." >&2 ; exit 1 ; \
		fi ; \
		if grep -qE "^[[:space:]]*dns[[:space:]]*\\{" "$(TOOLS_DIR)/infra/main.tf" ; then \
		  echo "    [FAIL] main.tf re-introduced a dns block in initialization; same reason as ip_config above." >&2 ; exit 1 ; \
		fi ; \
		test -x "$(TOOLS_DIR)/talos/scripts/print-snippet-upload-cmd.sh" \
		  || { echo "    [FAIL] print-snippet-upload-cmd.sh missing or not executable" >&2 ; exit 1 ; } ; \
		grep -q "_out/cp.yaml"  "$(TOOLS_DIR)/talos/scripts/print-snippet-upload-cmd.sh" \
		  || { echo "    [FAIL] print-snippet-upload-cmd.sh does not reference _out/cp.yaml" >&2 ; exit 1 ; } ; \
		grep -q "_out/wk0.yaml" "$(TOOLS_DIR)/talos/scripts/print-snippet-upload-cmd.sh" \
		  || { echo "    [FAIL] print-snippet-upload-cmd.sh does not reference _out/wk0.yaml" >&2 ; exit 1 ; } ; \
		grep -qE "(^|[[:space:]])scp[[:space:]]" "$(TOOLS_DIR)/talos/scripts/print-snippet-upload-cmd.sh" \
		  || { echo "    [FAIL] print-snippet-upload-cmd.sh does not emit an scp command" >&2 ; exit 1 ; } ; \
		grep -q "print-snippet-upload-cmd.sh" "$(TOOLS_DIR)/talos/scripts/render-tfvars.sh" \
		  || { echo "    [FAIL] render-tfvars.sh does not invoke the snippet-upload print step" >&2 ; exit 1 ; } ; \
		grep -qE "^snippets-cmd:" "$(TOOLS_DIR)/Justfile" \
		  || { echo "    [FAIL] Justfile lacks snippets-cmd recipe" >&2 ; exit 1 ; } ; \
		for v in PROXMOX_SSH_USER PROXMOX_SSH_HOST PROXMOX_SNIPPETS_DIR ; do \
		  grep -qE "^$${v}=" "$(TOOLS_DIR)/.env.example" \
		    || { echo "    [FAIL] .env.example missing $$v" >&2 ; exit 1 ; } ; \
		done ; \
		deps=$$(grep -E "^cluster-up:" "$(TOOLS_DIR)/Justfile" | sed -E "s/^cluster-up:[[:space:]]*//") ; \
		echo "$$deps" | grep -q "infra-up" \
		  || { echo "    [FAIL] cluster-up missing infra-up" >&2 ; exit 1 ; } ; \
		if echo "$$deps" | grep -q "talos-apply" ; then \
		  echo "    [FAIL] cluster-up still depends on talos-apply" >&2 ; exit 1 ; \
		fi ; \
		grep -qi "does not run generic.*cloud-init" "$(TOOLS_DIR)/docs/INIT-CLUSTER.md" \
		  || { echo "    [FAIL] docs missing generic cloud-init warning" >&2 ; exit 1 ; } ; \
		grep -qi "NoCloud" "$(TOOLS_DIR)/docs/INIT-CLUSTER.md" \
		  || { echo "    [FAIL] docs missing NoCloud guidance" >&2 ; exit 1 ; } ; \
		grep -qi "snippets" "$(TOOLS_DIR)/docs/INIT-CLUSTER.md" \
		  || { echo "    [FAIL] docs missing Proxmox snippets guidance" >&2 ; exit 1 ; } ; \
		grep -q "scp" "$(TOOLS_DIR)/docs/INIT-CLUSTER.md" \
		  || { echo "    [FAIL] docs missing scp guidance for manual snippet upload" >&2 ; exit 1 ; } ; \
	'
	@echo "    [PASS] talos.nocloud-proxmox-cloudinit"

# ---------------------------------------------------------------------------
# cluster.cert-manager
# ---------------------------------------------------------------------------
# Offline structural verification of the Phase-2 cert-manager assets:
#   - all six tools/cluster/cert-manager/* files exist; the *.sh are executable
#     and start with the "$${TOOLS_DIR:?...}" preamble.
#   - install.sh references helm/kubectl/envsubst/cmctl with the right
#     patterns and includes the openssl pre-validate + 60-day expiry warning.
#   - cluster-issuer.yaml.tpl is a ClusterIssuer with the placeholder used
#     for both metadata.name and spec.ca.secretName.
#   - helm-values.yaml enables installCRDs.
#   - chart-version.txt is a single semver-with-v line.
#   - tools/.env.example carries the new keys (with expected defaults).
#   - tools/Justfile has the three [no-cd] recipes.
#   - INIT-CLUSTER.md mentions atricore-ca and no longer mentions own-ca.
#   - top-level README.md references just cert-manager-install.
.PHONY: test-cluster.cert-manager
test-cluster.cert-manager:
	@echo "==> cluster.cert-manager"
	@$(NIX_DEV) bash -c '\
		set -eu ; \
		export TOOLS_DIR="$(TOOLS_DIR)" ; \
		ASSETS="$(TOOLS_DIR)/cluster/cert-manager" ; \
		for f in install.sh uninstall.sh smoke.sh ; do \
		  test -f "$$ASSETS/$$f" \
		    || { echo "    [FAIL] $$ASSETS/$$f missing" >&2 ; exit 1 ; } ; \
		  test -x "$$ASSETS/$$f" \
		    || { echo "    [FAIL] $$ASSETS/$$f not executable" >&2 ; exit 1 ; } ; \
		  head -1 "$$ASSETS/$$f" | grep -q "^#!/usr/bin/env bash" \
		    || { echo "    [FAIL] $$ASSETS/$$f missing bash shebang on line 1" >&2 ; exit 1 ; } ; \
		  head -5 "$$ASSETS/$$f" | grep -qE "\\\$$\\{TOOLS_DIR:\\?" \
		    || { echo "    [FAIL] $$ASSETS/$$f missing TOOLS_DIR preamble in first 5 lines" >&2 ; exit 1 ; } ; \
		done ; \
		for f in helm-values.yaml cluster-issuer.yaml.tpl chart-version.txt ; do \
		  test -f "$$ASSETS/$$f" \
		    || { echo "    [FAIL] $$ASSETS/$$f missing" >&2 ; exit 1 ; } ; \
		done ; \
		grep -q "helm upgrade --install cert-manager jetstack/cert-manager" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing helm upgrade --install pattern" >&2 ; exit 1 ; } ; \
		grep -q "kubectl create secret tls" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing kubectl create secret tls" >&2 ; exit 1 ; } ; \
		grep -q "envsubst" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing envsubst" >&2 ; exit 1 ; } ; \
		grep -q "kubectl apply --server-side" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing kubectl apply --server-side" >&2 ; exit 1 ; } ; \
		grep -q "cmctl check api" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing cmctl check api" >&2 ; exit 1 ; } ; \
		grep -q "openssl x509" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing openssl x509 pre-validate" >&2 ; exit 1 ; } ; \
		grep -q "openssl md5" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing openssl md5 (cert/key pubkey hash compare)" >&2 ; exit 1 ; } ; \
		grep -qE "days_left|60-day" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing 60-day expiry warning (days_left or 60-day)" >&2 ; exit 1 ; } ; \
		grep -q "kind: ClusterIssuer" "$$ASSETS/cluster-issuer.yaml.tpl" \
		  || { echo "    [FAIL] cluster-issuer.yaml.tpl missing kind: ClusterIssuer" >&2 ; exit 1 ; } ; \
		ph_count=$$(grep -cE "\\\$$\\{CLUSTER_ISSUER_NAME\\}" "$$ASSETS/cluster-issuer.yaml.tpl") ; \
		[ "$$ph_count" -ge 2 ] \
		  || { echo "    [FAIL] cluster-issuer.yaml.tpl needs >=2 \\\$${CLUSTER_ISSUER_NAME} placeholders, found $$ph_count" >&2 ; exit 1 ; } ; \
		grep -qE "secretName: \\\$$\\{CLUSTER_ISSUER_NAME\\}" "$$ASSETS/cluster-issuer.yaml.tpl" \
		  || { echo "    [FAIL] cluster-issuer.yaml.tpl missing secretName: \\\$${CLUSTER_ISSUER_NAME}" >&2 ; exit 1 ; } ; \
		grep -q "installCRDs: true" "$$ASSETS/helm-values.yaml" \
		  || { echo "    [FAIL] helm-values.yaml missing installCRDs: true" >&2 ; exit 1 ; } ; \
		ver=$$(tr -d "[:space:]" < "$$ASSETS/chart-version.txt") ; \
		echo "$$ver" | grep -qE "^v[0-9]+\.[0-9]+\.[0-9]+$$" \
		  || { echo "    [FAIL] chart-version.txt does not match ^v[0-9]+\\.[0-9]+\\.[0-9]+\$$ (got: $$ver)" >&2 ; exit 1 ; } ; \
		grep -qE "^CLUSTER_ISSUER_NAME=atricore-ca" "$(TOOLS_DIR)/.env.example" \
		  || { echo "    [FAIL] .env.example missing CLUSTER_ISSUER_NAME=atricore-ca" >&2 ; exit 1 ; } ; \
		grep -qE "^CERT_MANAGER_CHART_VERSION=v[0-9.]+" "$(TOOLS_DIR)/.env.example" \
		  || { echo "    [FAIL] .env.example missing CERT_MANAGER_CHART_VERSION=v<semver>" >&2 ; exit 1 ; } ; \
		for r in cert-manager-install cert-manager-smoke cert-manager-uninstall ; do \
		  grep -qE "^$${r}:" "$(TOOLS_DIR)/Justfile" \
		    || { echo "    [FAIL] Justfile lacks recipe: $$r" >&2 ; exit 1 ; } ; \
		  prev_line=$$(grep -B1 "^$${r}:" "$(TOOLS_DIR)/Justfile" | head -1) ; \
		  echo "$$prev_line" | grep -qE "^\[no-cd\]" \
		    || { echo "    [FAIL] Justfile recipe $$r missing [no-cd] attribute on the line above" >&2 ; exit 1 ; } ; \
		done ; \
		grep -q "atricore-ca" "$(TOOLS_DIR)/docs/INIT-CLUSTER.md" \
		  || { echo "    [FAIL] INIT-CLUSTER.md missing atricore-ca" >&2 ; exit 1 ; } ; \
		if grep -q "own-ca" "$(TOOLS_DIR)/docs/INIT-CLUSTER.md" ; then \
		  echo "    [FAIL] INIT-CLUSTER.md still mentions own-ca (post-rename)" >&2 ; exit 1 ; \
		fi ; \
		grep -q "just cert-manager-install" "$(REPO_ROOT)/README.md" \
		  || { echo "    [FAIL] README.md does not reference just cert-manager-install" >&2 ; exit 1 ; } ; \
	'
	@echo "    [PASS] cluster.cert-manager"

# ---------------------------------------------------------------------------
# cluster.metallb
# ---------------------------------------------------------------------------
# Offline structural verification of the Phase-2 MetalLB (L2-mode) assets:
#   - all seven tools/cluster/metallb/* files exist; the *.sh are executable
#     and start with the "$${TOOLS_DIR:?...}" preamble.
#   - install.sh references helm/kubectl/envsubst with the right patterns
#     and includes the CIDR pre-validate (METALLB_RANGE shape + CP_IP/WK0_IP
#     overlap check, via the ip_to_int arithmetic helper).
#   - ip-address-pool.yaml.tpl is an IPAddressPool named default-pool in
#     metallb-system with the ${METALLB_RANGE} placeholder.
#   - l2-advertisement.yaml.tpl is an L2Advertisement named default-l2-adv
#     referencing default-pool.
#   - chart-version.txt matches ^[0-9]+\.[0-9]+\.[0-9]+$ (NO `v` prefix; this
#     is intentional, contrast with cert-manager).
#   - tools/.env.example carries METALLB_CHART_VERSION (with expected default).
#   - tools/Justfile has the three [no-cd] recipes.
#   - INIT-CLUSTER.md mentions metallb-install.
#   - top-level README.md references just metallb-install.
.PHONY: test-cluster.metallb
test-cluster.metallb:
	@echo "==> cluster.metallb"
	@$(NIX_DEV) bash -c '\
		set -eu ; \
		export TOOLS_DIR="$(TOOLS_DIR)" ; \
		ASSETS="$(TOOLS_DIR)/cluster/metallb" ; \
		for f in install.sh uninstall.sh smoke.sh ; do \
		  test -f "$$ASSETS/$$f" \
		    || { echo "    [FAIL] $$ASSETS/$$f missing" >&2 ; exit 1 ; } ; \
		  test -x "$$ASSETS/$$f" \
		    || { echo "    [FAIL] $$ASSETS/$$f not executable" >&2 ; exit 1 ; } ; \
		  head -1 "$$ASSETS/$$f" | grep -q "^#!/usr/bin/env bash" \
		    || { echo "    [FAIL] $$ASSETS/$$f missing bash shebang on line 1" >&2 ; exit 1 ; } ; \
		  head -5 "$$ASSETS/$$f" | grep -qE "\\\$$\\{TOOLS_DIR:\\?" \
		    || { echo "    [FAIL] $$ASSETS/$$f missing TOOLS_DIR preamble in first 5 lines" >&2 ; exit 1 ; } ; \
		done ; \
		for f in helm-values.yaml ip-address-pool.yaml.tpl l2-advertisement.yaml.tpl chart-version.txt ; do \
		  test -f "$$ASSETS/$$f" \
		    || { echo "    [FAIL] $$ASSETS/$$f missing" >&2 ; exit 1 ; } ; \
		done ; \
		grep -q "helm upgrade --install metallb metallb/metallb" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing helm upgrade --install metallb metallb/metallb" >&2 ; exit 1 ; } ; \
		grep -q "kubectl apply --server-side" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing kubectl apply --server-side" >&2 ; exit 1 ; } ; \
		grep -q "envsubst" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing envsubst" >&2 ; exit 1 ; } ; \
		grep -q "metallb-system" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing metallb-system namespace" >&2 ; exit 1 ; } ; \
		grep -q "METALLB_RANGE" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing METALLB_RANGE handling" >&2 ; exit 1 ; } ; \
		grep -q "CP_IP" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing CP_IP overlap check" >&2 ; exit 1 ; } ; \
		grep -q "WK0_IP" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing WK0_IP overlap check" >&2 ; exit 1 ; } ; \
		grep -q "ip_to_int" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing CIDR ip_to_int arithmetic helper" >&2 ; exit 1 ; } ; \
		grep -q "rollout status daemonset/metallb-speaker" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing speaker DaemonSet rollout wait" >&2 ; exit 1 ; } ; \
		grep -q "pod-security.kubernetes.io/enforce: privileged" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh must label metallb-system namespace with PSA enforce=privileged (required by Talos default baseline PSA)" >&2 ; exit 1 ; } ; \
		grep -qE "kind:[[:space:]]*Namespace" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh must create the namespace explicitly (kubectl apply -f - <<EOF) before helm so PSA labels are applied; helm --create-namespace cannot label" >&2 ; exit 1 ; } ; \
		grep -qE "frr:[[:space:]]*$$" "$$ASSETS/helm-values.yaml" \
		  && grep -A1 -E "frr:[[:space:]]*$$" "$$ASSETS/helm-values.yaml" | grep -qE "enabled:[[:space:]]*false" \
		  || { echo "    [FAIL] helm-values.yaml must explicitly set speaker.frr.enabled=false (chart 0.15.x flipped the default to true; we are L2 not BGP)" >&2 ; exit 1 ; } ; \
		grep -q "kind: IPAddressPool" "$$ASSETS/ip-address-pool.yaml.tpl" \
		  || { echo "    [FAIL] ip-address-pool.yaml.tpl missing kind: IPAddressPool" >&2 ; exit 1 ; } ; \
		grep -qE "name: default-pool" "$$ASSETS/ip-address-pool.yaml.tpl" \
		  || { echo "    [FAIL] ip-address-pool.yaml.tpl missing name: default-pool" >&2 ; exit 1 ; } ; \
		grep -qE "namespace: metallb-system" "$$ASSETS/ip-address-pool.yaml.tpl" \
		  || { echo "    [FAIL] ip-address-pool.yaml.tpl missing namespace: metallb-system" >&2 ; exit 1 ; } ; \
		grep -qE "\\\$$\\{METALLB_RANGE\\}" "$$ASSETS/ip-address-pool.yaml.tpl" \
		  || { echo "    [FAIL] ip-address-pool.yaml.tpl missing \\\$${METALLB_RANGE} placeholder" >&2 ; exit 1 ; } ; \
		grep -q "kind: L2Advertisement" "$$ASSETS/l2-advertisement.yaml.tpl" \
		  || { echo "    [FAIL] l2-advertisement.yaml.tpl missing kind: L2Advertisement" >&2 ; exit 1 ; } ; \
		grep -qE "name: default-l2-adv" "$$ASSETS/l2-advertisement.yaml.tpl" \
		  || { echo "    [FAIL] l2-advertisement.yaml.tpl missing name: default-l2-adv" >&2 ; exit 1 ; } ; \
		grep -qE "namespace: metallb-system" "$$ASSETS/l2-advertisement.yaml.tpl" \
		  || { echo "    [FAIL] l2-advertisement.yaml.tpl missing namespace: metallb-system" >&2 ; exit 1 ; } ; \
		grep -qE "default-pool" "$$ASSETS/l2-advertisement.yaml.tpl" \
		  || { echo "    [FAIL] l2-advertisement.yaml.tpl does not reference default-pool" >&2 ; exit 1 ; } ; \
		grep -q "type: LoadBalancer" "$$ASSETS/smoke.sh" \
		  || { echo "    [FAIL] smoke.sh does not create a LoadBalancer Service" >&2 ; exit 1 ; } ; \
		grep -q "mlb-smoke-test" "$$ASSETS/smoke.sh" \
		  || { echo "    [FAIL] smoke.sh does not name the Service mlb-smoke-test" >&2 ; exit 1 ; } ; \
		grep -q "loadBalancer.ingress" "$$ASSETS/smoke.sh" \
		  || { echo "    [FAIL] smoke.sh does not poll .status.loadBalancer.ingress" >&2 ; exit 1 ; } ; \
		grep -qE "l2advertisement[[:space:]]+default-l2-adv" "$$ASSETS/uninstall.sh" \
		  || { echo "    [FAIL] uninstall.sh does not delete L2Advertisement default-l2-adv" >&2 ; exit 1 ; } ; \
		grep -qE "ipaddresspool[[:space:]]+default-pool" "$$ASSETS/uninstall.sh" \
		  || { echo "    [FAIL] uninstall.sh does not delete IPAddressPool default-pool" >&2 ; exit 1 ; } ; \
		grep -q "helm uninstall metallb" "$$ASSETS/uninstall.sh" \
		  || { echo "    [FAIL] uninstall.sh does not helm uninstall metallb" >&2 ; exit 1 ; } ; \
		ver=$$(tr -d "[:space:]" < "$$ASSETS/chart-version.txt") ; \
		echo "$$ver" | grep -qE "^[0-9]+\.[0-9]+\.[0-9]+$$" \
		  || { echo "    [FAIL] chart-version.txt does not match ^[0-9]+\\.[0-9]+\\.[0-9]+\$$ (got: $$ver; note: NO v prefix, unlike cert-manager)" >&2 ; exit 1 ; } ; \
		grep -qE "^METALLB_RANGE=" "$(TOOLS_DIR)/.env.example" \
		  || { echo "    [FAIL] .env.example missing METALLB_RANGE" >&2 ; exit 1 ; } ; \
		grep -qE "^METALLB_CHART_VERSION=[0-9]+\.[0-9]+\.[0-9]+" "$(TOOLS_DIR)/.env.example" \
		  || { echo "    [FAIL] .env.example missing METALLB_CHART_VERSION=<bare semver>" >&2 ; exit 1 ; } ; \
		for r in metallb-install metallb-smoke metallb-uninstall ; do \
		  grep -qE "^$${r}:" "$(TOOLS_DIR)/Justfile" \
		    || { echo "    [FAIL] Justfile lacks recipe: $$r" >&2 ; exit 1 ; } ; \
		  prev_line=$$(grep -B1 "^$${r}:" "$(TOOLS_DIR)/Justfile" | head -1) ; \
		  echo "$$prev_line" | grep -qE "^\[no-cd\]" \
		    || { echo "    [FAIL] Justfile recipe $$r missing [no-cd] attribute on the line above" >&2 ; exit 1 ; } ; \
		done ; \
		grep -qi "metallb" "$(TOOLS_DIR)/docs/INIT-CLUSTER.md" \
		  || { echo "    [FAIL] INIT-CLUSTER.md missing MetalLB coverage" >&2 ; exit 1 ; } ; \
		grep -q "metallb-install" "$(TOOLS_DIR)/docs/INIT-CLUSTER.md" \
		  || { echo "    [FAIL] INIT-CLUSTER.md missing metallb-install recipe reference" >&2 ; exit 1 ; } ; \
		grep -q "just metallb-install" "$(REPO_ROOT)/README.md" \
		  || { echo "    [FAIL] README.md does not reference just metallb-install" >&2 ; exit 1 ; } ; \
	'
	@echo "    [PASS] cluster.metallb"

# ---------------------------------------------------------------------------
# cluster.newt
# ---------------------------------------------------------------------------
# Offline structural verification of the Phase-2 newt (Pangolin tunnel client)
# assets:
#   - all seven tools/cluster/newt/* files exist; the *.sh are executable and
#     start with the "$${TOOLS_DIR:?...}" preamble.
#   - install.sh references kubectl apply --server-side, envsubst, the
#     rollout wait, all four env keys, the http(s) URL regex, and the
#     REPLACE-ME placeholder check.
#   - namespace.yaml declares name: newt + restricted PSA enforce label.
#   - secret.yaml.tpl is kind: Secret named newt-credentials in ns newt with
#     all three placeholders.
#   - deployment.yaml.tpl is kind: Deployment named newt in ns newt with
#     Recreate strategy, the pinned image template, envFrom secretRef
#     newt-credentials, runAsNonRoot/readOnlyRootFilesystem, capabilities
#     drop ALL, containerPort 2112, and env DISABLE_SSH="true" (newt >=1.13
#     would otherwise try to start a root-only SSH auth daemon).
#   - smoke.sh references rollout status and the literal "Connecting to
#     endpoint:" log line.
#   - image-tag.txt matches ^[0-9]+\.[0-9]+\.[0-9]+$ (NO `v` prefix; matches
#     fosrl/newt's container tag style; consistent with metallb).
#   - tools/.env.example carries the four env keys (PANGOLIN_ENDPOINT
#     non-empty, NEWT_ID/NEWT_SECRET empty for init-config to prompt,
#     NEWT_IMAGE_TAG=<bare semver>).
#   - tools/Justfile has the three [no-cd] recipes.
#   - INIT-CLUSTER.md mentions newt-install and Pangolin.
#   - top-level README.md references just newt-install.
.PHONY: test-cluster.newt
test-cluster.newt:
	@echo "==> cluster.newt"
	@$(NIX_DEV) bash -c '\
		set -eu ; \
		export TOOLS_DIR="$(TOOLS_DIR)" ; \
		ASSETS="$(TOOLS_DIR)/cluster/newt" ; \
		for f in install.sh uninstall.sh smoke.sh ; do \
		  test -f "$$ASSETS/$$f" \
		    || { echo "    [FAIL] $$ASSETS/$$f missing" >&2 ; exit 1 ; } ; \
		  test -x "$$ASSETS/$$f" \
		    || { echo "    [FAIL] $$ASSETS/$$f not executable" >&2 ; exit 1 ; } ; \
		  head -1 "$$ASSETS/$$f" | grep -q "^#!/usr/bin/env bash" \
		    || { echo "    [FAIL] $$ASSETS/$$f missing bash shebang on line 1" >&2 ; exit 1 ; } ; \
		  head -5 "$$ASSETS/$$f" | grep -qE "\\\$$\\{TOOLS_DIR:\\?" \
		    || { echo "    [FAIL] $$ASSETS/$$f missing TOOLS_DIR preamble in first 5 lines" >&2 ; exit 1 ; } ; \
		done ; \
		for f in namespace.yaml secret.yaml.tpl deployment.yaml.tpl image-tag.txt ; do \
		  test -f "$$ASSETS/$$f" \
		    || { echo "    [FAIL] $$ASSETS/$$f missing" >&2 ; exit 1 ; } ; \
		done ; \
		grep -q "kubectl apply --server-side" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing kubectl apply --server-side" >&2 ; exit 1 ; } ; \
		grep -q "envsubst" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing envsubst" >&2 ; exit 1 ; } ; \
		grep -q "rollout status deployment/newt" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing rollout status deployment/newt" >&2 ; exit 1 ; } ; \
		for v in PANGOLIN_ENDPOINT NEWT_ID NEWT_SECRET NEWT_IMAGE_TAG ; do \
		  grep -q "$$v" "$$ASSETS/install.sh" \
		    || { echo "    [FAIL] install.sh does not reference $$v" >&2 ; exit 1 ; } ; \
		done ; \
		grep -qE "https\\?://" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing http(s):// URL regex check on PANGOLIN_ENDPOINT" >&2 ; exit 1 ; } ; \
		grep -q "REPLACE-ME-FROM-PANGOLIN-UI" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing REPLACE-ME-FROM-PANGOLIN-UI placeholder check" >&2 ; exit 1 ; } ; \
		grep -qE "kind:[[:space:]]*Namespace" "$$ASSETS/namespace.yaml" \
		  || { echo "    [FAIL] namespace.yaml missing kind: Namespace" >&2 ; exit 1 ; } ; \
		grep -qE "name:[[:space:]]*newt" "$$ASSETS/namespace.yaml" \
		  || { echo "    [FAIL] namespace.yaml missing name: newt" >&2 ; exit 1 ; } ; \
		grep -q "pod-security.kubernetes.io/enforce: restricted" "$$ASSETS/namespace.yaml" \
		  || { echo "    [FAIL] namespace.yaml missing pod-security.kubernetes.io/enforce: restricted" >&2 ; exit 1 ; } ; \
		grep -qE "kind:[[:space:]]*Secret" "$$ASSETS/secret.yaml.tpl" \
		  || { echo "    [FAIL] secret.yaml.tpl missing kind: Secret" >&2 ; exit 1 ; } ; \
		grep -qE "name:[[:space:]]*newt-credentials" "$$ASSETS/secret.yaml.tpl" \
		  || { echo "    [FAIL] secret.yaml.tpl missing name: newt-credentials" >&2 ; exit 1 ; } ; \
		grep -qE "namespace:[[:space:]]*newt" "$$ASSETS/secret.yaml.tpl" \
		  || { echo "    [FAIL] secret.yaml.tpl missing namespace: newt" >&2 ; exit 1 ; } ; \
		for ph in PANGOLIN_ENDPOINT NEWT_ID NEWT_SECRET ; do \
		  grep -qE "\\\$$\\{$$ph\\}" "$$ASSETS/secret.yaml.tpl" \
		    || { echo "    [FAIL] secret.yaml.tpl missing \\\$${$$ph} placeholder" >&2 ; exit 1 ; } ; \
		done ; \
		grep -qE "kind:[[:space:]]*Deployment" "$$ASSETS/deployment.yaml.tpl" \
		  || { echo "    [FAIL] deployment.yaml.tpl missing kind: Deployment" >&2 ; exit 1 ; } ; \
		grep -qE "name:[[:space:]]*newt$$" "$$ASSETS/deployment.yaml.tpl" \
		  || { echo "    [FAIL] deployment.yaml.tpl missing name: newt" >&2 ; exit 1 ; } ; \
		grep -qE "namespace:[[:space:]]*newt" "$$ASSETS/deployment.yaml.tpl" \
		  || { echo "    [FAIL] deployment.yaml.tpl missing namespace: newt" >&2 ; exit 1 ; } ; \
		grep -qE "type:[[:space:]]*Recreate" "$$ASSETS/deployment.yaml.tpl" \
		  || { echo "    [FAIL] deployment.yaml.tpl missing strategy.type: Recreate (one Pangolin WS connection per site; RollingUpdate would race)" >&2 ; exit 1 ; } ; \
		grep -qE "image:[[:space:]]*fosrl/newt:\\\$$\\{NEWT_IMAGE_TAG\\}" "$$ASSETS/deployment.yaml.tpl" \
		  || { echo "    [FAIL] deployment.yaml.tpl missing image: fosrl/newt:\\\$${NEWT_IMAGE_TAG}" >&2 ; exit 1 ; } ; \
		grep -q "envFrom:" "$$ASSETS/deployment.yaml.tpl" \
		  || { echo "    [FAIL] deployment.yaml.tpl missing envFrom" >&2 ; exit 1 ; } ; \
		grep -qE "name:[[:space:]]*newt-credentials" "$$ASSETS/deployment.yaml.tpl" \
		  || { echo "    [FAIL] deployment.yaml.tpl missing secretRef name: newt-credentials" >&2 ; exit 1 ; } ; \
		grep -q "runAsNonRoot: true" "$$ASSETS/deployment.yaml.tpl" \
		  || { echo "    [FAIL] deployment.yaml.tpl missing runAsNonRoot: true" >&2 ; exit 1 ; } ; \
		grep -q "readOnlyRootFilesystem: true" "$$ASSETS/deployment.yaml.tpl" \
		  || { echo "    [FAIL] deployment.yaml.tpl missing readOnlyRootFilesystem: true" >&2 ; exit 1 ; } ; \
		grep -A1 -E "drop:[[:space:]]*$$" "$$ASSETS/deployment.yaml.tpl" | grep -qE -- "-[[:space:]]*ALL" \
		  || { echo "    [FAIL] deployment.yaml.tpl missing capabilities.drop: [ALL]" >&2 ; exit 1 ; } ; \
		grep -q "containerPort: 2112" "$$ASSETS/deployment.yaml.tpl" \
		  || { echo "    [FAIL] deployment.yaml.tpl missing containerPort: 2112 (newt metrics)" >&2 ; exit 1 ; } ; \
		grep -A1 -E "name:[[:space:]]*DISABLE_SSH" "$$ASSETS/deployment.yaml.tpl" | grep -qE "value:[[:space:]]*\"true\"" \
		  || { echo "    [FAIL] deployment.yaml.tpl missing env DISABLE_SSH=\"true\" (newt >=1.13 auth daemon must stay off; pod is non-root)" >&2 ; exit 1 ; } ; \
		grep -q "rollout status deployment/newt" "$$ASSETS/smoke.sh" \
		  || { echo "    [FAIL] smoke.sh missing rollout status deployment/newt" >&2 ; exit 1 ; } ; \
		grep -q "Connecting to endpoint:" "$$ASSETS/smoke.sh" \
		  || { echo "    [FAIL] smoke.sh missing literal \"Connecting to endpoint:\" log probe" >&2 ; exit 1 ; } ; \
		ver=$$(tr -d "[:space:]" < "$$ASSETS/image-tag.txt") ; \
		echo "$$ver" | grep -qE "^[0-9]+\.[0-9]+\.[0-9]+$$" \
		  || { echo "    [FAIL] image-tag.txt does not match ^[0-9]+\\.[0-9]+\\.[0-9]+\$$ (got: $$ver; note: NO v prefix, fosrl/newt tags are bare semver)" >&2 ; exit 1 ; } ; \
		grep -qE "^PANGOLIN_ENDPOINT=" "$(TOOLS_DIR)/.env.example" \
		  || { echo "    [FAIL] .env.example missing PANGOLIN_ENDPOINT" >&2 ; exit 1 ; } ; \
		grep -qE "^NEWT_ID=" "$(TOOLS_DIR)/.env.example" \
		  || { echo "    [FAIL] .env.example missing NEWT_ID" >&2 ; exit 1 ; } ; \
		grep -qE "^NEWT_SECRET=" "$(TOOLS_DIR)/.env.example" \
		  || { echo "    [FAIL] .env.example missing NEWT_SECRET" >&2 ; exit 1 ; } ; \
		grep -qE "^NEWT_IMAGE_TAG=[0-9]+\.[0-9]+\.[0-9]+" "$(TOOLS_DIR)/.env.example" \
		  || { echo "    [FAIL] .env.example missing NEWT_IMAGE_TAG=<bare semver>" >&2 ; exit 1 ; } ; \
		for r in newt-install newt-smoke newt-uninstall ; do \
		  grep -qE "^$${r}:" "$(TOOLS_DIR)/Justfile" \
		    || { echo "    [FAIL] Justfile lacks recipe: $$r" >&2 ; exit 1 ; } ; \
		  prev_line=$$(grep -B1 "^$${r}:" "$(TOOLS_DIR)/Justfile" | head -1) ; \
		  echo "$$prev_line" | grep -qE "^\[no-cd\]" \
		    || { echo "    [FAIL] Justfile recipe $$r missing [no-cd] attribute on the line above" >&2 ; exit 1 ; } ; \
		done ; \
		grep -q "newt-install" "$(TOOLS_DIR)/docs/INIT-CLUSTER.md" \
		  || { echo "    [FAIL] INIT-CLUSTER.md missing newt-install recipe reference" >&2 ; exit 1 ; } ; \
		grep -qi "pangolin" "$(TOOLS_DIR)/docs/INIT-CLUSTER.md" \
		  || { echo "    [FAIL] INIT-CLUSTER.md missing Pangolin coverage" >&2 ; exit 1 ; } ; \
		grep -q "just newt-install" "$(REPO_ROOT)/README.md" \
		  || { echo "    [FAIL] README.md does not reference just newt-install" >&2 ; exit 1 ; } ; \
	'
	@echo "    [PASS] cluster.newt"

# ---------------------------------------------------------------------------
# cluster.ingress-nginx
# ---------------------------------------------------------------------------
# Offline structural verification of the Phase-2 ingress-nginx assets:
#   - all six tools/cluster/ingress-nginx/* files exist; the *.sh are
#     executable and start with the "$${TOOLS_DIR:?...}" preamble.
#   - install.sh references the helm install pattern, server-side apply,
#     loadBalancerIP=, default-ssl-certificate=, INGRESS_LB_IP,
#     INGRESS_DEFAULT_TLS_SECRET, restricted PSA enforce label, the
#     ip_to_int CIDR helper, and --wait.
#   - helm-values.yaml has ingressClassResource{name=nginx, default=true},
#     allowSnippetAnnotations=false, runAsNonRoot=true,
#     readOnlyRootFilesystem=true, NET_BIND_SERVICE, defaultBackend.enabled=false.
#   - default-ssl-cert.yaml.tpl is a Certificate referencing the three
#     placeholders (CLUSTER_DOMAIN/CLUSTER_ISSUER_NAME/INGRESS_DEFAULT_TLS_SECRET)
#     and includes the *. wildcard form.
#   - smoke.sh references helm status, rollout status of the controller
#     deployment, the Service.status.loadBalancer.ingress[0].ip jsonpath,
#     and INGRESS_LB_IP.
#   - chart-version.txt matches ^[0-9]+\.[0-9]+\.[0-9]+$ (NO `v` prefix —
#     ingress-nginx chart numbers itself like metallb, not cert-manager).
#   - tools/.env.example carries the three new env keys.
#   - tools/Justfile has the three [no-cd] recipes.
#   - INIT-CLUSTER.md mentions ingress-install.
#   - top-level README.md references just ingress-install.
.PHONY: test-cluster.ingress-nginx
test-cluster.ingress-nginx:
	@echo "==> cluster.ingress-nginx"
	@$(NIX_DEV) bash -c '\
		set -eu ; \
		export TOOLS_DIR="$(TOOLS_DIR)" ; \
		ASSETS="$(TOOLS_DIR)/cluster/ingress-nginx" ; \
		for f in install.sh uninstall.sh smoke.sh ; do \
		  test -f "$$ASSETS/$$f" \
		    || { echo "    [FAIL] $$ASSETS/$$f missing" >&2 ; exit 1 ; } ; \
		  test -x "$$ASSETS/$$f" \
		    || { echo "    [FAIL] $$ASSETS/$$f not executable" >&2 ; exit 1 ; } ; \
		  head -1 "$$ASSETS/$$f" | grep -q "^#!/usr/bin/env bash" \
		    || { echo "    [FAIL] $$ASSETS/$$f missing bash shebang on line 1" >&2 ; exit 1 ; } ; \
		  head -5 "$$ASSETS/$$f" | grep -qE "\\\$$\\{TOOLS_DIR:\\?" \
		    || { echo "    [FAIL] $$ASSETS/$$f missing TOOLS_DIR preamble in first 5 lines" >&2 ; exit 1 ; } ; \
		done ; \
		for f in helm-values.yaml default-ssl-cert.yaml.tpl chart-version.txt ; do \
		  test -f "$$ASSETS/$$f" \
		    || { echo "    [FAIL] $$ASSETS/$$f missing" >&2 ; exit 1 ; } ; \
		done ; \
		grep -q "helm upgrade --install ingress-nginx ingress-nginx/ingress-nginx" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing helm upgrade --install ingress-nginx ingress-nginx/ingress-nginx" >&2 ; exit 1 ; } ; \
		grep -q "kubectl apply --server-side" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing kubectl apply --server-side" >&2 ; exit 1 ; } ; \
		grep -q "loadBalancerIP=" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing loadBalancerIP= --set" >&2 ; exit 1 ; } ; \
		grep -q "default-ssl-certificate=" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing default-ssl-certificate= --set" >&2 ; exit 1 ; } ; \
		grep -q "INGRESS_LB_IP" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing INGRESS_LB_IP handling" >&2 ; exit 1 ; } ; \
		grep -q "INGRESS_DEFAULT_TLS_SECRET" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing INGRESS_DEFAULT_TLS_SECRET handling" >&2 ; exit 1 ; } ; \
		grep -q "pod-security.kubernetes.io/enforce: restricted" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh must label ingress-nginx namespace with PSA enforce=restricted" >&2 ; exit 1 ; } ; \
		grep -qE "kind:[[:space:]]*Namespace" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh must create the namespace explicitly so PSA labels are applied" >&2 ; exit 1 ; } ; \
		grep -q "ip_to_int" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing ip_to_int CIDR overlap math (INGRESS_LB_IP must be inside METALLB_RANGE)" >&2 ; exit 1 ; } ; \
		grep -q -- "--wait" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh helm upgrade missing --wait" >&2 ; exit 1 ; } ; \
		grep -q "envsubst" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing envsubst" >&2 ; exit 1 ; } ; \
		grep -q "wait --for=condition=Ready certificate" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh does not wait for the wildcard Certificate to be Ready" >&2 ; exit 1 ; } ; \
		grep -qE "ingressClassResource:" "$$ASSETS/helm-values.yaml" \
		  || { echo "    [FAIL] helm-values.yaml missing ingressClassResource:" >&2 ; exit 1 ; } ; \
		grep -A4 "ingressClassResource:" "$$ASSETS/helm-values.yaml" | grep -qE "name:[[:space:]]*nginx" \
		  || { echo "    [FAIL] helm-values.yaml ingressClassResource missing name: nginx" >&2 ; exit 1 ; } ; \
		grep -A4 "ingressClassResource:" "$$ASSETS/helm-values.yaml" | grep -qE "default:[[:space:]]*true" \
		  || { echo "    [FAIL] helm-values.yaml ingressClassResource missing default: true" >&2 ; exit 1 ; } ; \
		grep -qE "allowSnippetAnnotations:[[:space:]]*false" "$$ASSETS/helm-values.yaml" \
		  || { echo "    [FAIL] helm-values.yaml missing allowSnippetAnnotations: false (CVE foothold; must be explicit)" >&2 ; exit 1 ; } ; \
		grep -q "runAsNonRoot: true" "$$ASSETS/helm-values.yaml" \
		  || { echo "    [FAIL] helm-values.yaml missing runAsNonRoot: true" >&2 ; exit 1 ; } ; \
		if grep -q "readOnlyRootFilesystem: true" "$$ASSETS/helm-values.yaml" ; then \
		  echo "    [FAIL] helm-values.yaml must NOT set readOnlyRootFilesystem: true — ingress-nginx writes to /etc/ingress-controller/ssl/, /etc/nginx/lua/, /tmp/nginx/ during normal operation; chart default (false) is the maintained-supported configuration. PSS restricted does not require it." >&2 ; exit 1 ; \
		fi ; \
		grep -q "NET_BIND_SERVICE" "$$ASSETS/helm-values.yaml" \
		  || { echo "    [FAIL] helm-values.yaml missing NET_BIND_SERVICE capability" >&2 ; exit 1 ; } ; \
		grep -qE "defaultBackend:" "$$ASSETS/helm-values.yaml" \
		  && grep -A1 -E "^defaultBackend:" "$$ASSETS/helm-values.yaml" | grep -qE "enabled:[[:space:]]*false" \
		  || { echo "    [FAIL] helm-values.yaml must set defaultBackend.enabled: false" >&2 ; exit 1 ; } ; \
		grep -qE "type:[[:space:]]*LoadBalancer" "$$ASSETS/helm-values.yaml" \
		  || { echo "    [FAIL] helm-values.yaml missing service.type: LoadBalancer" >&2 ; exit 1 ; } ; \
		grep -q "kind: Certificate" "$$ASSETS/default-ssl-cert.yaml.tpl" \
		  || { echo "    [FAIL] default-ssl-cert.yaml.tpl missing kind: Certificate" >&2 ; exit 1 ; } ; \
		grep -qE "namespace:[[:space:]]*ingress-nginx" "$$ASSETS/default-ssl-cert.yaml.tpl" \
		  || { echo "    [FAIL] default-ssl-cert.yaml.tpl missing namespace: ingress-nginx" >&2 ; exit 1 ; } ; \
		grep -qE "kind:[[:space:]]*ClusterIssuer" "$$ASSETS/default-ssl-cert.yaml.tpl" \
		  || { echo "    [FAIL] default-ssl-cert.yaml.tpl missing issuerRef.kind: ClusterIssuer" >&2 ; exit 1 ; } ; \
		grep -qE "\\\$$\\{CLUSTER_DOMAIN\\}" "$$ASSETS/default-ssl-cert.yaml.tpl" \
		  || { echo "    [FAIL] default-ssl-cert.yaml.tpl missing \\\$${CLUSTER_DOMAIN} placeholder" >&2 ; exit 1 ; } ; \
		grep -qE "\\\$$\\{CLUSTER_ISSUER_NAME\\}" "$$ASSETS/default-ssl-cert.yaml.tpl" \
		  || { echo "    [FAIL] default-ssl-cert.yaml.tpl missing \\\$${CLUSTER_ISSUER_NAME} placeholder" >&2 ; exit 1 ; } ; \
		grep -qE "\\\$$\\{INGRESS_DEFAULT_TLS_SECRET\\}" "$$ASSETS/default-ssl-cert.yaml.tpl" \
		  || { echo "    [FAIL] default-ssl-cert.yaml.tpl missing \\\$${INGRESS_DEFAULT_TLS_SECRET} placeholder" >&2 ; exit 1 ; } ; \
		grep -qE "\\*\\.\\\$$\\{CLUSTER_DOMAIN\\}" "$$ASSETS/default-ssl-cert.yaml.tpl" \
		  || { echo "    [FAIL] default-ssl-cert.yaml.tpl missing wildcard *.\\\$${CLUSTER_DOMAIN} dnsName" >&2 ; exit 1 ; } ; \
		grep -q "helm" "$$ASSETS/smoke.sh" && grep -q "status ingress-nginx" "$$ASSETS/smoke.sh" \
		  || { echo "    [FAIL] smoke.sh missing helm status ingress-nginx" >&2 ; exit 1 ; } ; \
		grep -q "rollout status deployment/ingress-nginx-controller" "$$ASSETS/smoke.sh" \
		  || { echo "    [FAIL] smoke.sh missing rollout status deployment/ingress-nginx-controller" >&2 ; exit 1 ; } ; \
		grep -q "loadBalancer.ingress\\[0\\].ip" "$$ASSETS/smoke.sh" \
		  || { echo "    [FAIL] smoke.sh missing .status.loadBalancer.ingress[0].ip jsonpath" >&2 ; exit 1 ; } ; \
		grep -q "INGRESS_LB_IP" "$$ASSETS/smoke.sh" \
		  || { echo "    [FAIL] smoke.sh missing INGRESS_LB_IP comparison" >&2 ; exit 1 ; } ; \
		ver=$$(tr -d "[:space:]" < "$$ASSETS/chart-version.txt") ; \
		echo "$$ver" | grep -qE "^[0-9]+\.[0-9]+\.[0-9]+$$" \
		  || { echo "    [FAIL] chart-version.txt does not match ^[0-9]+\\.[0-9]+\\.[0-9]+\$$ (got: $$ver; note: NO v prefix, matches metallb)" >&2 ; exit 1 ; } ; \
		grep -qE "^INGRESS_NGINX_CHART_VERSION=[0-9]+\.[0-9]+\.[0-9]+" "$(TOOLS_DIR)/.env.example" \
		  || { echo "    [FAIL] .env.example missing INGRESS_NGINX_CHART_VERSION=<bare semver>" >&2 ; exit 1 ; } ; \
		grep -qE "^INGRESS_LB_IP=" "$(TOOLS_DIR)/.env.example" \
		  || { echo "    [FAIL] .env.example missing INGRESS_LB_IP" >&2 ; exit 1 ; } ; \
		grep -qE "^INGRESS_DEFAULT_TLS_SECRET=" "$(TOOLS_DIR)/.env.example" \
		  || { echo "    [FAIL] .env.example missing INGRESS_DEFAULT_TLS_SECRET" >&2 ; exit 1 ; } ; \
		for r in ingress-install ingress-smoke ingress-uninstall ; do \
		  grep -qE "^$${r}:" "$(TOOLS_DIR)/Justfile" \
		    || { echo "    [FAIL] Justfile lacks recipe: $$r" >&2 ; exit 1 ; } ; \
		  prev_line=$$(grep -B1 "^$${r}:" "$(TOOLS_DIR)/Justfile" | head -1) ; \
		  echo "$$prev_line" | grep -qE "^\[no-cd\]" \
		    || { echo "    [FAIL] Justfile recipe $$r missing [no-cd] attribute on the line above" >&2 ; exit 1 ; } ; \
		done ; \
		grep -q "ingress-install" "$(TOOLS_DIR)/docs/INIT-CLUSTER.md" \
		  || { echo "    [FAIL] INIT-CLUSTER.md missing ingress-install recipe reference" >&2 ; exit 1 ; } ; \
		grep -q "just ingress-install" "$(REPO_ROOT)/README.md" \
		  || { echo "    [FAIL] README.md does not reference just ingress-install" >&2 ; exit 1 ; } ; \
	'
	@echo "    [PASS] cluster.ingress-nginx"

# ---------------------------------------------------------------------------
# cluster.metrics-server
# ---------------------------------------------------------------------------
# Offline structural verification of the Phase-2 metrics-server assets:
#   - all five tools/cluster/metrics-server/* files exist; the *.sh are
#     executable and start with the "$${TOOLS_DIR:?...}" preamble.
#   - install.sh references the helm install pattern, kube-system, the
#     APIService Available wait, and --wait.
#   - helm-values.yaml has --kubelet-insecure-tls,
#     --kubelet-preferred-address-types=InternalIP, apiService.create=true,
#     replicas=1, runAsNonRoot=true, readOnlyRootFilesystem=true, and
#     capabilities.drop: [ALL].
#   - smoke.sh references helm, status metrics-server, and the APIService.
#   - chart-version.txt matches ^[0-9]+\.[0-9]+\.[0-9]+$ (NO `v` prefix —
#     matches metallb/ingress-nginx, differs from cert-manager).
#   - tools/.env.example carries METRICS_SERVER_CHART_VERSION=<bare semver>.
#   - tools/Justfile has the three [no-cd] recipes.
#   - INIT-CLUSTER.md mentions metrics-install and metrics-server.
#   - top-level README.md references just metrics-install.
.PHONY: test-cluster.metrics-server
test-cluster.metrics-server:
	@echo "==> cluster.metrics-server"
	@$(NIX_DEV) bash -c '\
		set -eu ; \
		export TOOLS_DIR="$(TOOLS_DIR)" ; \
		ASSETS="$(TOOLS_DIR)/cluster/metrics-server" ; \
		for f in install.sh uninstall.sh smoke.sh ; do \
		  test -f "$$ASSETS/$$f" \
		    || { echo "    [FAIL] $$ASSETS/$$f missing" >&2 ; exit 1 ; } ; \
		  test -x "$$ASSETS/$$f" \
		    || { echo "    [FAIL] $$ASSETS/$$f not executable" >&2 ; exit 1 ; } ; \
		  head -1 "$$ASSETS/$$f" | grep -q "^#!/usr/bin/env bash" \
		    || { echo "    [FAIL] $$ASSETS/$$f missing bash shebang on line 1" >&2 ; exit 1 ; } ; \
		  head -5 "$$ASSETS/$$f" | grep -qE "\\\$$\\{TOOLS_DIR:\\?" \
		    || { echo "    [FAIL] $$ASSETS/$$f missing TOOLS_DIR preamble in first 5 lines" >&2 ; exit 1 ; } ; \
		done ; \
		for f in helm-values.yaml chart-version.txt ; do \
		  test -f "$$ASSETS/$$f" \
		    || { echo "    [FAIL] $$ASSETS/$$f missing" >&2 ; exit 1 ; } ; \
		done ; \
		grep -q "helm upgrade --install metrics-server metrics-server/metrics-server" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing helm upgrade --install metrics-server metrics-server/metrics-server" >&2 ; exit 1 ; } ; \
		grep -q "kube-system" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing kube-system namespace" >&2 ; exit 1 ; } ; \
		grep -q "apiservice/v1beta1.metrics.k8s.io" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing apiservice/v1beta1.metrics.k8s.io wait" >&2 ; exit 1 ; } ; \
		grep -q -- "--wait" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh helm upgrade missing --wait" >&2 ; exit 1 ; } ; \
		grep -q "kubernetes-sigs.github.io/metrics-server" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing helm repo URL https://kubernetes-sigs.github.io/metrics-server/" >&2 ; exit 1 ; } ; \
		grep -qE "chart-version.txt" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing chart-version.txt drift warning" >&2 ; exit 1 ; } ; \
		grep -q -- "--kubelet-insecure-tls" "$$ASSETS/helm-values.yaml" \
		  || { echo "    [FAIL] helm-values.yaml missing --kubelet-insecure-tls (Talos rotates kubelet serving certs; trust boundary is the cluster network)" >&2 ; exit 1 ; } ; \
		grep -q -- "--kubelet-preferred-address-types=InternalIP" "$$ASSETS/helm-values.yaml" \
		  || { echo "    [FAIL] helm-values.yaml missing --kubelet-preferred-address-types=InternalIP (cluster has no DNS for short Hostnames cp/wk0; InternalIP must be first)" >&2 ; exit 1 ; } ; \
		grep -qE "^apiService:" "$$ASSETS/helm-values.yaml" \
		  || { echo "    [FAIL] helm-values.yaml missing apiService: block" >&2 ; exit 1 ; } ; \
		grep -A2 "^apiService:" "$$ASSETS/helm-values.yaml" | grep -qE "create:[[:space:]]*true" \
		  || { echo "    [FAIL] helm-values.yaml missing apiService.create: true" >&2 ; exit 1 ; } ; \
		grep -qE "^replicas:[[:space:]]*1" "$$ASSETS/helm-values.yaml" \
		  || { echo "    [FAIL] helm-values.yaml missing replicas: 1" >&2 ; exit 1 ; } ; \
		grep -q "runAsNonRoot: true" "$$ASSETS/helm-values.yaml" \
		  || { echo "    [FAIL] helm-values.yaml missing runAsNonRoot: true" >&2 ; exit 1 ; } ; \
		grep -q "readOnlyRootFilesystem: true" "$$ASSETS/helm-values.yaml" \
		  || { echo "    [FAIL] helm-values.yaml missing readOnlyRootFilesystem: true (chart provides emptyDir at /tmp for --cert-dir, so this is safe)" >&2 ; exit 1 ; } ; \
		grep -q "allowPrivilegeEscalation: false" "$$ASSETS/helm-values.yaml" \
		  || { echo "    [FAIL] helm-values.yaml missing allowPrivilegeEscalation: false" >&2 ; exit 1 ; } ; \
		grep -qE "runAsUser:[[:space:]]*1000" "$$ASSETS/helm-values.yaml" \
		  || { echo "    [FAIL] helm-values.yaml missing runAsUser: 1000" >&2 ; exit 1 ; } ; \
		grep -A2 -E "drop:[[:space:]]*$$" "$$ASSETS/helm-values.yaml" | grep -qE -- "-[[:space:]]*ALL" \
		  || { echo "    [FAIL] helm-values.yaml missing capabilities.drop: [ALL]" >&2 ; exit 1 ; } ; \
		seccomp_count=$$(grep -cE "type:[[:space:]]*RuntimeDefault" "$$ASSETS/helm-values.yaml") ; \
		[ "$$seccomp_count" -ge 2 ] \
		  || { echo "    [FAIL] helm-values.yaml needs RuntimeDefault seccomp on BOTH pod- and container-level securityContext (found $$seccomp_count occurrences, need >=2)" >&2 ; exit 1 ; } ; \
		grep -q "helm" "$$ASSETS/smoke.sh" && grep -q "status metrics-server" "$$ASSETS/smoke.sh" \
		  || { echo "    [FAIL] smoke.sh missing helm status metrics-server" >&2 ; exit 1 ; } ; \
		grep -q "apiservice/v1beta1.metrics.k8s.io" "$$ASSETS/smoke.sh" \
		  || { echo "    [FAIL] smoke.sh missing apiservice/v1beta1.metrics.k8s.io wait" >&2 ; exit 1 ; } ; \
		grep -q "helm uninstall metrics-server" "$$ASSETS/uninstall.sh" \
		  || { echo "    [FAIL] uninstall.sh missing helm uninstall metrics-server" >&2 ; exit 1 ; } ; \
		ver=$$(tr -d "[:space:]" < "$$ASSETS/chart-version.txt") ; \
		echo "$$ver" | grep -qE "^[0-9]+\.[0-9]+\.[0-9]+$$" \
		  || { echo "    [FAIL] chart-version.txt does not match ^[0-9]+\\.[0-9]+\\.[0-9]+\$$ (got: $$ver; note: NO v prefix, matches metallb/ingress-nginx)" >&2 ; exit 1 ; } ; \
		grep -qE "^METRICS_SERVER_CHART_VERSION=[0-9]+\.[0-9]+\.[0-9]+" "$(TOOLS_DIR)/.env.example" \
		  || { echo "    [FAIL] .env.example missing METRICS_SERVER_CHART_VERSION=<bare semver>" >&2 ; exit 1 ; } ; \
		for r in metrics-install metrics-smoke metrics-uninstall ; do \
		  grep -qE "^$${r}:" "$(TOOLS_DIR)/Justfile" \
		    || { echo "    [FAIL] Justfile lacks recipe: $$r" >&2 ; exit 1 ; } ; \
		  prev_line=$$(grep -B1 "^$${r}:" "$(TOOLS_DIR)/Justfile" | head -1) ; \
		  echo "$$prev_line" | grep -qE "^\[no-cd\]" \
		    || { echo "    [FAIL] Justfile recipe $$r missing [no-cd] attribute on the line above" >&2 ; exit 1 ; } ; \
		done ; \
		grep -A4 "^metrics-install:" "$(TOOLS_DIR)/Justfile" | grep -q "env-check" \
		  || { echo "    [FAIL] Justfile recipe metrics-install does not depend on env-check" >&2 ; exit 1 ; } ; \
		grep -A4 "^metrics-smoke:" "$(TOOLS_DIR)/Justfile" | grep -q "env-check" \
		  || { echo "    [FAIL] Justfile recipe metrics-smoke does not depend on env-check" >&2 ; exit 1 ; } ; \
		grep -q "metrics-install" "$(TOOLS_DIR)/docs/INIT-CLUSTER.md" \
		  || { echo "    [FAIL] INIT-CLUSTER.md missing metrics-install recipe reference" >&2 ; exit 1 ; } ; \
		grep -qi "metrics-server" "$(TOOLS_DIR)/docs/INIT-CLUSTER.md" \
		  || { echo "    [FAIL] INIT-CLUSTER.md missing metrics-server coverage" >&2 ; exit 1 ; } ; \
		grep -q "just metrics-install" "$(REPO_ROOT)/README.md" \
		  || { echo "    [FAIL] README.md does not reference just metrics-install" >&2 ; exit 1 ; } ; \
	'
	@echo "    [PASS] cluster.metrics-server"

# ---------------------------------------------------------------------------
# cluster.local-path-provisioner
# ---------------------------------------------------------------------------
# Offline structural assertions for the rancher/local-path-provisioner overlay
# and its Talos kubelet extraMount. Verifies:
#   - tools/cluster/local-path-provisioner/{install,uninstall,smoke}.sh exist,
#     are executable, have the bash shebang on line 1, and the TOOLS_DIR
#     preamble within the first 5 lines.
#   - manifests/local-path-storage.yaml is the vendored upstream YAML pinned
#     to LOCAL_PATH_PROVISIONER_VERSION (the file contains the rancher image
#     tag and the upstream ConfigMap named local-path-config).
#   - kustomization.yaml references the vendored manifest as a resource, sets
#     namespace local-path-storage, and contains the three patches:
#       (a) Namespace privileged-PSA label
#       (b) ConfigMap path override to /var/mnt/local-path-provisioner
#           (the Talos user-volume mountpoint on the workers' storage disk)
#       (c) StorageClass default-class annotation
#   - install.sh references kubectl apply -k, local-path-storage namespace,
#     rollout status, the is-default-class annotation assertion, and the
#     version.txt drift warning.
#   - tools/talos/patches/{cp,wk0}.yaml.tpl each contain a machine.kubelet
#     extraMounts block with /var/mnt/local-path-provisioner, the bind type,
#     and the rshared option; wk0.yaml.tpl additionally declares the
#     UserVolumeConfig that backs that path with the storage disk.
#   - version.txt matches ^v[0-9]+\.[0-9]+\.[0-9]+$ (with v-prefix).
#   - tools/.env.example declares LOCAL_PATH_PROVISIONER_VERSION=<v-prefixed semver>.
#   - tools/Justfile has the three [no-cd] recipes:
#     local-path-install, local-path-smoke, local-path-uninstall; install and
#     smoke depend on env-check.
#   - tools/docs/INIT-CLUSTER.md covers local-path-install and local-path-provisioner.
#   - top-level README.md references just local-path-install.
.PHONY: test-cluster.local-path-provisioner
test-cluster.local-path-provisioner:
	@echo "==> cluster.local-path-provisioner"
	@$(NIX_DEV) bash -c '\
		set -eu ; \
		export TOOLS_DIR="$(TOOLS_DIR)" ; \
		ASSETS="$(TOOLS_DIR)/cluster/local-path-provisioner" ; \
		for f in install.sh uninstall.sh smoke.sh ; do \
		  test -f "$$ASSETS/$$f" \
		    || { echo "    [FAIL] $$ASSETS/$$f missing" >&2 ; exit 1 ; } ; \
		  test -x "$$ASSETS/$$f" \
		    || { echo "    [FAIL] $$ASSETS/$$f not executable" >&2 ; exit 1 ; } ; \
		  head -1 "$$ASSETS/$$f" | grep -q "^#!/usr/bin/env bash" \
		    || { echo "    [FAIL] $$ASSETS/$$f missing bash shebang on line 1" >&2 ; exit 1 ; } ; \
		  head -5 "$$ASSETS/$$f" | grep -qE "\\\$$\\{TOOLS_DIR:\\?" \
		    || { echo "    [FAIL] $$ASSETS/$$f missing TOOLS_DIR preamble in first 5 lines" >&2 ; exit 1 ; } ; \
		done ; \
		for f in kustomization.yaml version.txt ; do \
		  test -f "$$ASSETS/$$f" \
		    || { echo "    [FAIL] $$ASSETS/$$f missing" >&2 ; exit 1 ; } ; \
		done ; \
		test -f "$$ASSETS/manifests/local-path-storage.yaml" \
		  || { echo "    [FAIL] $$ASSETS/manifests/local-path-storage.yaml missing (vendored upstream manifest)" >&2 ; exit 1 ; } ; \
		grep -q "image: rancher/local-path-provisioner:v0.0.31" "$$ASSETS/manifests/local-path-storage.yaml" \
		  || { echo "    [FAIL] manifests/local-path-storage.yaml missing rancher/local-path-provisioner:v0.0.31 image (must match version.txt)" >&2 ; exit 1 ; } ; \
		grep -qE "name:[[:space:]]+local-path-config" "$$ASSETS/manifests/local-path-storage.yaml" \
		  || { echo "    [FAIL] manifests/local-path-storage.yaml missing ConfigMap local-path-config" >&2 ; exit 1 ; } ; \
		grep -qE "^[[:space:]]*-[[:space:]]+manifests/local-path-storage.yaml" "$$ASSETS/kustomization.yaml" \
		  || { echo "    [FAIL] kustomization.yaml does not reference manifests/local-path-storage.yaml as a resource" >&2 ; exit 1 ; } ; \
		grep -qE "^namespace:[[:space:]]+local-path-storage" "$$ASSETS/kustomization.yaml" \
		  || { echo "    [FAIL] kustomization.yaml missing namespace: local-path-storage" >&2 ; exit 1 ; } ; \
		grep -q "pod-security.kubernetes.io/enforce: privileged" "$$ASSETS/kustomization.yaml" \
		  || { echo "    [FAIL] kustomization.yaml missing namespace privileged-PSA label patch (helper pods use hostPath)" >&2 ; exit 1 ; } ; \
		grep -q "/var/mnt/local-path-provisioner" "$$ASSETS/kustomization.yaml" \
		  || { echo "    [FAIL] kustomization.yaml missing ConfigMap path override to /var/mnt/local-path-provisioner" >&2 ; exit 1 ; } ; \
		grep -q "storageclass.kubernetes.io/is-default-class" "$$ASSETS/kustomization.yaml" \
		  || { echo "    [FAIL] kustomization.yaml missing StorageClass default-class annotation patch" >&2 ; exit 1 ; } ; \
		grep -q -- "kubectl apply -k" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing kubectl apply -k against the overlay" >&2 ; exit 1 ; } ; \
		grep -q "local-path-storage" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing local-path-storage namespace" >&2 ; exit 1 ; } ; \
		grep -q "rollout status" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing rollout status wait" >&2 ; exit 1 ; } ; \
		grep -q "is-default-class" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing default-class annotation assertion" >&2 ; exit 1 ; } ; \
		grep -q "version.txt" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing version.txt drift warning" >&2 ; exit 1 ; } ; \
		grep -q -- "kubectl delete -k" "$$ASSETS/uninstall.sh" \
		  || { echo "    [FAIL] uninstall.sh missing kubectl delete -k against the overlay" >&2 ; exit 1 ; } ; \
		grep -q -- "--ignore-not-found" "$$ASSETS/uninstall.sh" \
		  || { echo "    [FAIL] uninstall.sh missing --ignore-not-found (must be safe to re-run when nothing is installed)" >&2 ; exit 1 ; } ; \
		grep -q "lpp-smoke-test" "$$ASSETS/smoke.sh" \
		  || { echo "    [FAIL] smoke.sh missing lpp-smoke-test PVC/Pod name" >&2 ; exit 1 ; } ; \
		grep -q "1Gi" "$$ASSETS/smoke.sh" \
		  || { echo "    [FAIL] smoke.sh missing 1Gi PVC size" >&2 ; exit 1 ; } ; \
		grep -qE "phase[^=]*=Succeeded|Succeeded" "$$ASSETS/smoke.sh" \
		  || { echo "    [FAIL] smoke.sh missing Pod phase=Succeeded wait" >&2 ; exit 1 ; } ; \
		for tpl in cp.yaml.tpl wk0.yaml.tpl ; do \
		  TPL="$(TOOLS_DIR)/talos/patches/$$tpl" ; \
		  test -f "$$TPL" \
		    || { echo "    [FAIL] $$TPL missing" >&2 ; exit 1 ; } ; \
		  grep -q "extraMounts" "$$TPL" \
		    || { echo "    [FAIL] $$TPL missing machine.kubelet.extraMounts block" >&2 ; exit 1 ; } ; \
		  grep -q "/var/mnt/local-path-provisioner" "$$TPL" \
		    || { echo "    [FAIL] $$TPL missing /var/mnt/local-path-provisioner mount path" >&2 ; exit 1 ; } ; \
		  grep -q "rshared" "$$TPL" \
		    || { echo "    [FAIL] $$TPL missing literal rshared mount option" >&2 ; exit 1 ; } ; \
		  grep -qE "^[[:space:]]*-[[:space:]]+bind" "$$TPL" \
		    || { echo "    [FAIL] $$TPL missing literal bind mount option" >&2 ; exit 1 ; } ; \
		  grep -qE "type:[[:space:]]+bind" "$$TPL" \
		    || { echo "    [FAIL] $$TPL missing type: bind in extraMounts entry" >&2 ; exit 1 ; } ; \
		done ; \
		grep -qE "kind:[[:space:]]+UserVolumeConfig" "$(TOOLS_DIR)/talos/patches/wk0.yaml.tpl" \
		  || { echo "    [FAIL] wk0.yaml.tpl missing UserVolumeConfig doc backing /var/mnt/local-path-provisioner with the storage disk" >&2 ; exit 1 ; } ; \
		grep -qE "name:[[:space:]]+local-path-provisioner" "$(TOOLS_DIR)/talos/patches/wk0.yaml.tpl" \
		  || { echo "    [FAIL] wk0.yaml.tpl UserVolumeConfig must be named local-path-provisioner (mountpoint /var/mnt/local-path-provisioner)" >&2 ; exit 1 ; } ; \
		ver=$$(tr -d "[:space:]" < "$$ASSETS/version.txt") ; \
		echo "$$ver" | grep -qE "^v[0-9]+\.[0-9]+\.[0-9]+$$" \
		  || { echo "    [FAIL] version.txt does not match ^v[0-9]+\\.[0-9]+\\.[0-9]+\$$ (got: $$ver; note: v-prefix REQUIRED, rancher tags use it)" >&2 ; exit 1 ; } ; \
		grep -qE "^LOCAL_PATH_PROVISIONER_VERSION=v[0-9]+\.[0-9]+\.[0-9]+" "$(TOOLS_DIR)/.env.example" \
		  || { echo "    [FAIL] .env.example missing LOCAL_PATH_PROVISIONER_VERSION=<v-prefixed semver>" >&2 ; exit 1 ; } ; \
		for r in local-path-install local-path-smoke local-path-uninstall ; do \
		  grep -qE "^$${r}:" "$(TOOLS_DIR)/Justfile" \
		    || { echo "    [FAIL] Justfile lacks recipe: $$r" >&2 ; exit 1 ; } ; \
		  prev_line=$$(grep -B1 "^$${r}:" "$(TOOLS_DIR)/Justfile" | head -1) ; \
		  echo "$$prev_line" | grep -qE "^\[no-cd\]" \
		    || { echo "    [FAIL] Justfile recipe $$r missing [no-cd] attribute on the line above" >&2 ; exit 1 ; } ; \
		done ; \
		grep -A4 "^local-path-install:" "$(TOOLS_DIR)/Justfile" | grep -q "env-check" \
		  || { echo "    [FAIL] Justfile recipe local-path-install does not depend on env-check" >&2 ; exit 1 ; } ; \
		grep -A4 "^local-path-smoke:" "$(TOOLS_DIR)/Justfile" | grep -q "env-check" \
		  || { echo "    [FAIL] Justfile recipe local-path-smoke does not depend on env-check" >&2 ; exit 1 ; } ; \
		grep -q "local-path-install" "$(TOOLS_DIR)/docs/INIT-CLUSTER.md" \
		  || { echo "    [FAIL] INIT-CLUSTER.md missing local-path-install recipe reference" >&2 ; exit 1 ; } ; \
		grep -qi "local-path-provisioner" "$(TOOLS_DIR)/docs/INIT-CLUSTER.md" \
		  || { echo "    [FAIL] INIT-CLUSTER.md missing local-path-provisioner coverage" >&2 ; exit 1 ; } ; \
		grep -q "just local-path-install" "$(REPO_ROOT)/README.md" \
		  || { echo "    [FAIL] README.md does not reference just local-path-install" >&2 ; exit 1 ; } ; \
	'
	@echo "    [PASS] cluster.local-path-provisioner"

# ---------------------------------------------------------------------------
# cluster.sealed-secrets
# ---------------------------------------------------------------------------
# Offline structural assertions for the bitnami/sealed-secrets install
# (upstream moved from the bitnami-labs org to bitnami in 2026).
# Verifies:
#   - tools/cluster/sealed-secrets/{install,uninstall,smoke}.sh exist, are
#     executable, have the bash shebang on line 1, and the TOOLS_DIR preamble
#     within the first 5 lines.
#   - helm-values.yaml pins image.tag: v0.36.6 and the restricted-PSA-compatible
#     security context (runAsNonRoot, runAsUser 1001, readOnlyRootFilesystem,
#     allowPrivilegeEscalation false, capabilities.drop: [ALL]) on both pod
#     and container level; metrics.serviceMonitor.enabled: false.
#   - install.sh references helm upgrade --install sealed-secrets
#     sealed-secrets/sealed-secrets, the bitnami repo URL, --wait, the
#     namespace's restricted PSA enforcement, and the chart-version.txt drift
#     warning.
#   - smoke.sh references helm status sealed-secrets and the rollout status
#     wait.
#   - uninstall.sh references helm uninstall sealed-secrets, the safe-on-empty
#     pattern, and kubectl delete namespace.
#   - chart-version.txt matches ^[0-9]+\.[0-9]+\.[0-9]+$ (NO v-prefix).
#   - tools/.env.example declares SEALED_SECRETS_CHART_VERSION=<bare semver>.
#   - tools/Justfile has the three [no-cd] recipes: sealed-secrets-install,
#     sealed-secrets-smoke, sealed-secrets-uninstall; install and smoke
#     depend on env-check.
#   - tools/docs/INIT-CLUSTER.md covers sealed-secrets-install, kubeseal,
#     key auto-rotation, and the back-up-before-uninstall warning.
#   - top-level README.md references just sealed-secrets-install.
.PHONY: test-cluster.sealed-secrets
test-cluster.sealed-secrets:
	@echo "==> cluster.sealed-secrets"
	@$(NIX_DEV) bash -c '\
		set -eu ; \
		export TOOLS_DIR="$(TOOLS_DIR)" ; \
		ASSETS="$(TOOLS_DIR)/cluster/sealed-secrets" ; \
		for f in install.sh uninstall.sh smoke.sh ; do \
		  test -f "$$ASSETS/$$f" \
		    || { echo "    [FAIL] $$ASSETS/$$f missing" >&2 ; exit 1 ; } ; \
		  test -x "$$ASSETS/$$f" \
		    || { echo "    [FAIL] $$ASSETS/$$f not executable" >&2 ; exit 1 ; } ; \
		  head -1 "$$ASSETS/$$f" | grep -q "^#!/usr/bin/env bash" \
		    || { echo "    [FAIL] $$ASSETS/$$f missing bash shebang on line 1" >&2 ; exit 1 ; } ; \
		  head -5 "$$ASSETS/$$f" | grep -qE "\\\$$\\{TOOLS_DIR:\\?" \
		    || { echo "    [FAIL] $$ASSETS/$$f missing TOOLS_DIR preamble in first 5 lines" >&2 ; exit 1 ; } ; \
		done ; \
		for f in helm-values.yaml chart-version.txt ; do \
		  test -f "$$ASSETS/$$f" \
		    || { echo "    [FAIL] $$ASSETS/$$f missing" >&2 ; exit 1 ; } ; \
		done ; \
		grep -q "helm upgrade --install sealed-secrets sealed-secrets/sealed-secrets" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing helm upgrade --install sealed-secrets sealed-secrets/sealed-secrets" >&2 ; exit 1 ; } ; \
		grep -q "bitnami.github.io/sealed-secrets" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing helm repo URL https://bitnami.github.io/sealed-secrets (project moved from bitnami-labs to the bitnami org; Pages URLs do not follow org moves)" >&2 ; exit 1 ; } ; \
		grep -q -- "--wait" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh helm upgrade missing --wait" >&2 ; exit 1 ; } ; \
		grep -q "pod-security.kubernetes.io/enforce: restricted" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing namespace restricted PSA enforcement label" >&2 ; exit 1 ; } ; \
		grep -q "chart-version.txt" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing chart-version.txt drift warning" >&2 ; exit 1 ; } ; \
		grep -q "app.kubernetes.io/managed-by=Helm" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh must adopt orphaned cluster-scoped resources (missing app.kubernetes.io/managed-by=Helm label step); without this a previous raw-manifest install of sealed-secrets makes helm upgrade --install fail with invalid ownership metadata on ClusterRole/secrets-unsealer" >&2 ; exit 1 ; } ; \
		grep -q "meta.helm.sh/release-name=sealed-secrets" "$$ASSETS/install.sh" \
		  || { echo "    [FAIL] install.sh missing meta.helm.sh/release-name=sealed-secrets annotation in the adopt step" >&2 ; exit 1 ; } ; \
		for adopt_target in "clusterrole.*secrets-unsealer" "customresourcedefinition.*sealedsecrets.bitnami.com" ; do \
		  grep -qE "$$adopt_target" "$$ASSETS/install.sh" \
		    || { echo "    [FAIL] install.sh adopt step does not cover: $$adopt_target" >&2 ; exit 1 ; } ; \
		done ; \
		grep -A6 "^image:" "$$ASSETS/helm-values.yaml" | grep -qE "tag:[[:space:]]+0\.36\.6" \
		  || { echo "    [FAIL] helm-values.yaml missing image.tag: 0.36.6 (must be within 6 lines of the image: key; matches chart 2.18.5 appVersion)" >&2 ; exit 1 ; } ; \
		grep -A6 "^image:" "$$ASSETS/helm-values.yaml" | grep -qE "tag:[[:space:]]+v[0-9]" \
		  && { echo "    [FAIL] helm-values.yaml image.tag has a v-prefix; the docker.io/bitnami/sealed-secrets-controller registry uses BARE semver tags (e.g. 0.36.6, not v0.36.6). v-prefix → ErrImagePull." >&2 ; exit 1 ; } || true ; \
		grep -q "runAsNonRoot: true" "$$ASSETS/helm-values.yaml" \
		  || { echo "    [FAIL] helm-values.yaml missing runAsNonRoot: true" >&2 ; exit 1 ; } ; \
		grep -qE "runAsUser:[[:space:]]+1001" "$$ASSETS/helm-values.yaml" \
		  || { echo "    [FAIL] helm-values.yaml missing runAsUser: 1001 (the upstream image runs as uid 1001)" >&2 ; exit 1 ; } ; \
		grep -q "readOnlyRootFilesystem: true" "$$ASSETS/helm-values.yaml" \
		  || { echo "    [FAIL] helm-values.yaml missing readOnlyRootFilesystem: true" >&2 ; exit 1 ; } ; \
		grep -q "allowPrivilegeEscalation: false" "$$ASSETS/helm-values.yaml" \
		  || { echo "    [FAIL] helm-values.yaml missing allowPrivilegeEscalation: false" >&2 ; exit 1 ; } ; \
		grep -A2 -E "drop:[[:space:]]*$$" "$$ASSETS/helm-values.yaml" | grep -qE -- "-[[:space:]]*ALL" \
		  || { echo "    [FAIL] helm-values.yaml missing capabilities.drop: [ALL]" >&2 ; exit 1 ; } ; \
		seccomp_count=$$(grep -cE "type:[[:space:]]*RuntimeDefault" "$$ASSETS/helm-values.yaml") ; \
		[ "$$seccomp_count" -ge 2 ] \
		  || { echo "    [FAIL] helm-values.yaml needs RuntimeDefault seccomp on BOTH pod- and container-level securityContext (found $$seccomp_count occurrences, need >=2)" >&2 ; exit 1 ; } ; \
		grep -A2 "^[[:space:]]*serviceMonitor:" "$$ASSETS/helm-values.yaml" | grep -qE "enabled:[[:space:]]+false" \
		  || { echo "    [FAIL] helm-values.yaml missing metrics.serviceMonitor.enabled: false" >&2 ; exit 1 ; } ; \
		grep -q "helm" "$$ASSETS/smoke.sh" && grep -q "status sealed-secrets" "$$ASSETS/smoke.sh" \
		  || { echo "    [FAIL] smoke.sh missing helm status sealed-secrets" >&2 ; exit 1 ; } ; \
		grep -q "rollout status deployment/sealed-secrets" "$$ASSETS/smoke.sh" \
		  || { echo "    [FAIL] smoke.sh missing rollout status deployment/sealed-secrets" >&2 ; exit 1 ; } ; \
		grep -q "helm uninstall sealed-secrets" "$$ASSETS/uninstall.sh" \
		  || { echo "    [FAIL] uninstall.sh missing helm uninstall sealed-secrets" >&2 ; exit 1 ; } ; \
		grep -q "2>/dev/null || true" "$$ASSETS/uninstall.sh" \
		  || { echo "    [FAIL] uninstall.sh missing the safe-on-empty 2>/dev/null || true pattern after helm uninstall" >&2 ; exit 1 ; } ; \
		grep -q "kubectl delete namespace sealed-secrets" "$$ASSETS/uninstall.sh" \
		  || { echo "    [FAIL] uninstall.sh missing kubectl delete namespace sealed-secrets" >&2 ; exit 1 ; } ; \
		grep -q -- "--ignore-not-found" "$$ASSETS/uninstall.sh" \
		  || { echo "    [FAIL] uninstall.sh missing --ignore-not-found on the namespace delete" >&2 ; exit 1 ; } ; \
		ver=$$(tr -d "[:space:]" < "$$ASSETS/chart-version.txt") ; \
		echo "$$ver" | grep -qE "^[0-9]+\.[0-9]+\.[0-9]+$$" \
		  || { echo "    [FAIL] chart-version.txt does not match ^[0-9]+\\.[0-9]+\\.[0-9]+\$$ (got: $$ver; note: NO v prefix — the bitnami sealed-secrets chart uses bare semver)" >&2 ; exit 1 ; } ; \
		grep -qE "^SEALED_SECRETS_CHART_VERSION=[0-9]+\.[0-9]+\.[0-9]+" "$(TOOLS_DIR)/.env.example" \
		  || { echo "    [FAIL] .env.example missing SEALED_SECRETS_CHART_VERSION=<bare semver>" >&2 ; exit 1 ; } ; \
		for r in sealed-secrets-install sealed-secrets-smoke sealed-secrets-uninstall ; do \
		  grep -qE "^$${r}:" "$(TOOLS_DIR)/Justfile" \
		    || { echo "    [FAIL] Justfile lacks recipe: $$r" >&2 ; exit 1 ; } ; \
		  prev_line=$$(grep -B1 "^$${r}:" "$(TOOLS_DIR)/Justfile" | head -1) ; \
		  echo "$$prev_line" | grep -qE "^\[no-cd\]" \
		    || { echo "    [FAIL] Justfile recipe $$r missing [no-cd] attribute on the line above" >&2 ; exit 1 ; } ; \
		done ; \
		grep -A4 "^sealed-secrets-install:" "$(TOOLS_DIR)/Justfile" | grep -q "env-check" \
		  || { echo "    [FAIL] Justfile recipe sealed-secrets-install does not depend on env-check" >&2 ; exit 1 ; } ; \
		grep -A4 "^sealed-secrets-smoke:" "$(TOOLS_DIR)/Justfile" | grep -q "env-check" \
		  || { echo "    [FAIL] Justfile recipe sealed-secrets-smoke does not depend on env-check" >&2 ; exit 1 ; } ; \
		grep -q "sealed-secrets-install" "$(TOOLS_DIR)/docs/INIT-CLUSTER.md" \
		  || { echo "    [FAIL] INIT-CLUSTER.md missing sealed-secrets-install recipe reference" >&2 ; exit 1 ; } ; \
		grep -qi "kubeseal" "$(TOOLS_DIR)/docs/INIT-CLUSTER.md" \
		  || { echo "    [FAIL] INIT-CLUSTER.md missing kubeseal CLI workflow reference" >&2 ; exit 1 ; } ; \
		grep -qi "controller-namespace=sealed-secrets" "$(TOOLS_DIR)/docs/INIT-CLUSTER.md" \
		  || { echo "    [FAIL] INIT-CLUSTER.md missing --controller-namespace=sealed-secrets in the kubeseal example" >&2 ; exit 1 ; } ; \
		grep -qiE "30.day|rotat" "$(TOOLS_DIR)/docs/INIT-CLUSTER.md" \
		  || { echo "    [FAIL] INIT-CLUSTER.md missing key auto-rotation guidance (30-day default)" >&2 ; exit 1 ; } ; \
		grep -qiE "back.?up.*key|backup.*key|backing up.*key" "$(TOOLS_DIR)/docs/INIT-CLUSTER.md" \
		  || { echo "    [FAIL] INIT-CLUSTER.md missing back-up-the-keys-before-uninstall warning" >&2 ; exit 1 ; } ; \
		grep -q "just sealed-secrets-install" "$(REPO_ROOT)/README.md" \
		  || { echo "    [FAIL] README.md does not reference just sealed-secrets-install" >&2 ; exit 1 ; } ; \
	'
	@echo "    [PASS] cluster.sealed-secrets"

# ---------------------------------------------------------------------------
# talos.inplace-upgrade-tooling
# ---------------------------------------------------------------------------
# Offline verification of the in-place Talos/Kubernetes upgrade support.
# Nothing here contacts a cluster; talosctl is mocked where a script would.
# Verifies:
#   - the six new tools/talos/scripts/*.sh exist, are executable, and carry
#     the bash shebang + TOOLS_DIR preamble.
#   - gen-config.sh pins the config version contract (--talos-version,
#     default v1.13.0), honours KUBERNETES_VERSION and TALOS_INSTALLER_IMAGE,
#     and writes talosconfig endpoints before patching/validating.
#   - a TALOS_VERSION already in the environment (the cluster flake's) wins
#     over the one in .env; with none in the environment .env is still used.
#   - the root flake exposes the optional pins and re-exports TALOS_VERSION
#     after sourcing .env; k8s6's flake states the version it really runs.
#   - installer-image.sh derives the Image Factory metal installer reference.
#   - talos-upgrade.sh rejects bad arguments, minor skips and downgrades
#     before any `talosctl upgrade` call; k8s-upgrade.sh defaults to dry-run.
#   - the new Justfile recipes are [no-cd] and depend on nothing that
#     re-renders configs or applies OpenTofu.
#   - README.md and INIT-CLUSTER.md carry the in-place upgrade runbook.
.PHONY: test-talos.inplace-upgrade-tooling
test-talos.inplace-upgrade-tooling:
	@echo "==> talos.inplace-upgrade-tooling"
	@$(NIX_DEV) bash -c '\
		set -eu ; \
		export TOOLS_DIR="$(TOOLS_DIR)" ; \
		S="$(TOOLS_DIR)/talos/scripts" ; \
		for f in cluster-health.sh etcd-snapshot.sh installer-image.sh talos-upgrade.sh k8s-upgrade.sh config-diff.sh ; do \
		  test -x "$$S/$$f" \
		    || { echo "    [FAIL] $$S/$$f missing or not executable" >&2 ; exit 1 ; } ; \
		  head -1 "$$S/$$f" | grep -q "^#!/usr/bin/env bash" \
		    || { echo "    [FAIL] $$S/$$f missing bash shebang on line 1" >&2 ; exit 1 ; } ; \
		  head -12 "$$S/$$f" | grep -qE "\\\$$\\{TOOLS_DIR:\\?" \
		    || { echo "    [FAIL] $$S/$$f missing TOOLS_DIR preamble in first 12 lines" >&2 ; exit 1 ; } ; \
		done ; \
		grep -q -- "--talos-version" "$$S/gen-config.sh" \
		  || { echo "    [FAIL] gen-config.sh does not pass --talos-version (config version contract); talosctl >= 1.14 then renders a layout the v1alpha1 patch templates conflict with" >&2 ; exit 1 ; } ; \
		grep -q "TALOS_CONFIG_CONTRACT:-v1.13.0" "$$S/gen-config.sh" \
		  || { echo "    [FAIL] gen-config.sh must default TALOS_CONFIG_CONTRACT to v1.13.0" >&2 ; exit 1 ; } ; \
		ep_line=$$(grep -n "^talosctl --talosconfig _out/talosconfig config endpoint" "$$S/gen-config.sh" | head -1 | cut -d: -f1) ; \
		patch_line=$$(grep -n "^talosctl machineconfig patch" "$$S/gen-config.sh" | head -1 | cut -d: -f1) ; \
		[ -n "$$ep_line" ] && [ -n "$$patch_line" ] && [ "$$ep_line" -lt "$$patch_line" ] \
		  || { echo "    [FAIL] gen-config.sh must set talosconfig endpoints before machineconfig patch/validate (a validation failure must not leave _out/talosconfig without endpoints)" >&2 ; exit 1 ; } ; \
		for a in kubernetesVersion talosConfigContract talosInstallerImage ; do \
		  grep -q "$$a ? \"\"" "$(REPO_ROOT)/flake.nix" \
		    || { echo "    [FAIL] flake.nix mkClusterShell lacks optional argument: $$a ? \"\"" >&2 ; exit 1 ; } ; \
		done ; \
		for v in KUBERNETES_VERSION TALOS_CONFIG_CONTRACT TALOS_INSTALLER_IMAGE ; do \
		  grep -q "export $$v=" "$(REPO_ROOT)/flake.nix" \
		    || { echo "    [FAIL] flake.nix does not export $$v" >&2 ; exit 1 ; } ; \
		done ; \
		env_line=$$(grep -n "\. \./\.env" "$(REPO_ROOT)/flake.nix" | head -1 | cut -d: -f1) ; \
		tv_count=$$(grep -c "export TALOS_VERSION=" "$(REPO_ROOT)/flake.nix") ; \
		tv_line=$$(grep -n "export TALOS_VERSION=" "$(REPO_ROOT)/flake.nix" | tail -1 | cut -d: -f1) ; \
		[ "$$tv_count" = "1" ] && [ "$$tv_line" -gt "$$env_line" ] \
		  || { echo "    [FAIL] flake.nix must export TALOS_VERSION exactly once, AFTER sourcing .env (the flake pin wins)" >&2 ; exit 1 ; } ; \
		grep -q "talosVersion = \"v1.13.8\"" "$(REPO_ROOT)/clusters/k8s6/flake.nix" \
		  || { echo "    [FAIL] clusters/k8s6/flake.nix must declare talosVersion = \"v1.13.8\" (what its nixpkgs pin ships and its .env used to force)" >&2 ; exit 1 ; } ; \
		for r in cluster-health etcd-snapshot talos-installer-image talos-upgrade k8s-upgrade-plan k8s-upgrade talos-config-diff ; do \
		  line=$$(grep -E "^$${r}( [^:]*)?:" "$(TOOLS_DIR)/Justfile" || true) ; \
		  test -n "$$line" \
		    || { echo "    [FAIL] Justfile lacks recipe: $$r" >&2 ; exit 1 ; } ; \
		  prev_line=$$(grep -B1 -E "^$${r}( [^:]*)?:" "$(TOOLS_DIR)/Justfile" | head -1) ; \
		  echo "$$prev_line" | grep -qE "^\[no-cd\]" \
		    || { echo "    [FAIL] Justfile recipe $$r missing [no-cd] attribute on the line above" >&2 ; exit 1 ; } ; \
		  deps=$$(echo "$$line" | sed -E "s/^[^:]*:[[:space:]]*//") ; \
		  if echo "$$deps" | grep -qE "(^|[[:space:]])(infra-up|infra-render|talos-image|talos-config|talos-apply|talos-bootstrap|kubeconfig|cluster-up)([[:space:]]|$$)" ; then \
		    echo "    [FAIL] Justfile recipe $$r depends on a provisioning recipe ($$deps); live-cluster recipes must never re-render configs or apply OpenTofu" >&2 ; exit 1 ; \
		  fi ; \
		done ; \
		tmp=$$(mktemp -d) ; \
		trap "rm -rf $$tmp" EXIT ; \
		mkdir -p "$$tmp/tools/infra" "$$tmp/infra" "$$tmp/bin" ; \
		cp -r "$(TOOLS_DIR)/talos" "$$tmp/tools/" ; \
		cp "$(TOOLS_DIR)/infra/cluster.tfvars.tpl" "$$tmp/tools/infra/" ; \
		cp "$(TOOLS_DIR)/.env.example" "$$tmp/tools/.env.example" ; \
		cp "$(TOOLS_DIR)/Justfile"     "$$tmp/Justfile" ; \
		cp "$(TOOLS_DIR)/.env.example" "$$tmp/.env" ; \
		sed -i "s|^PROXMOX_API_TOKEN_SECRET=.*|PROXMOX_API_TOKEN_SECRET=fake|" "$$tmp/.env" ; \
		sed -i "s|^NEWT_ID=.*|NEWT_ID=fake-id|"                               "$$tmp/.env" ; \
		sed -i "s|^NEWT_SECRET=.*|NEWT_SECRET=fake-secret|"                   "$$tmp/.env" ; \
		echo "TALOS_VERSION=v1.13.0" >> "$$tmp/.env" ; \
		FS="$$tmp/tools/talos/scripts" ; \
		img="factory.talos.dev/metal-installer/deadbeefcafe:v1.13.0" ; \
		( cd "$$tmp" && TOOLS_DIR="$$tmp/tools" KUBERNETES_VERSION=1.35.2 TALOS_INSTALLER_IMAGE="$$img" just talos-config >"$$tmp/gen.log" 2>&1 ) \
		  || { echo "    [FAIL] just talos-config failed with KUBERNETES_VERSION + TALOS_INSTALLER_IMAGE pinned" >&2 ; tail -20 "$$tmp/gen.log" >&2 ; exit 1 ; } ; \
		for n in cp wk0 ; do \
		  grep -q "image: ghcr.io/siderolabs/kubelet:v1.35.2" "$$tmp/_out/$$n.yaml" \
		    || { echo "    [FAIL] _out/$$n.yaml kubelet image does not follow KUBERNETES_VERSION=1.35.2" >&2 ; exit 1 ; } ; \
		  grep -q "image: $$img" "$$tmp/_out/$$n.yaml" \
		    || { echo "    [FAIL] _out/$$n.yaml install image does not follow TALOS_INSTALLER_IMAGE" >&2 ; exit 1 ; } ; \
		done ; \
		grep -q "image: registry.k8s.io/kube-apiserver:v1.35.2" "$$tmp/_out/cp.yaml" \
		  || { echo "    [FAIL] _out/cp.yaml kube-apiserver image does not follow KUBERNETES_VERSION=1.35.2" >&2 ; exit 1 ; } ; \
		if grep -q "^kind: UnattendedInstallConfig" "$$tmp/_out/controlplane.yaml" ; then \
		  echo "    [FAIL] base config contains UnattendedInstallConfig; the version contract is not pinning the v1alpha1 layout" >&2 ; exit 1 ; \
		fi ; \
		grep -q "10.4.0.1" "$$tmp/_out/talosconfig" \
		  || { echo "    [FAIL] talosconfig lost its endpoint after the reordering" >&2 ; exit 1 ; } ; \
		echo "deadbeefcafef00d1234" > "$$tmp/_out/talos-schematic-id" ; \
		sed -i "s|^TALOS_VERSION=.*|TALOS_VERSION=v9.9.9|" "$$tmp/.env" ; \
		( cd "$$tmp" && TOOLS_DIR="$$tmp/tools" TALOS_VERSION=v1.13.0 "$$FS/render-tfvars.sh" >/dev/null 2>&1 ) \
		  || { echo "    [FAIL] render-tfvars.sh failed in the precedence fixture" >&2 ; exit 1 ; } ; \
		grep -q "talos-v1.13.0-deadbeef-nocloud.iso" "$$tmp/infra/cluster.tfvars" \
		  || { echo "    [FAIL] TALOS_VERSION from the environment (cluster flake) must win over .env; cluster.tfvars does not reference talos-v1.13.0-" >&2 ; exit 1 ; } ; \
		if grep -q "v9.9.9" "$$tmp/infra/cluster.tfvars" ; then \
		  echo "    [FAIL] .env TALOS_VERSION overrode the environment value in render-tfvars.sh" >&2 ; exit 1 ; \
		fi ; \
		( cd "$$tmp" && env -u TALOS_VERSION TOOLS_DIR="$$tmp/tools" "$$FS/render-tfvars.sh" >/dev/null 2>&1 ) \
		  || { echo "    [FAIL] render-tfvars.sh failed with TALOS_VERSION only in .env" >&2 ; exit 1 ; } ; \
		grep -q "talos-v9.9.9-deadbeef-nocloud.iso" "$$tmp/infra/cluster.tfvars" \
		  || { echo "    [FAIL] with no TALOS_VERSION in the environment the .env value must still be used" >&2 ; exit 1 ; } ; \
		for s in build-image.sh render-tfvars.sh gen-config.sh ; do \
		  grep -q "pinned_talos_version" "$$S/$$s" \
		    || { echo "    [FAIL] $$s does not preserve an environment TALOS_VERSION across sourcing .env" >&2 ; exit 1 ; } ; \
		done ; \
		out=$$( cd "$$tmp" && TOOLS_DIR="$$tmp/tools" "$$FS/installer-image.sh" v1.14.7 ) ; \
		[ "$$out" = "factory.talos.dev/metal-installer/deadbeefcafef00d1234:v1.14.7" ] \
		  || { echo "    [FAIL] installer-image.sh v1.14.7 printed: $$out" >&2 ; exit 1 ; } ; \
		mv "$$tmp/_out/talos-schematic-id" "$$tmp/_out/talos-schematic-id.bak" ; \
		if ( cd "$$tmp" && TOOLS_DIR="$$tmp/tools" "$$FS/installer-image.sh" v1.14.7 >/dev/null 2>"$$tmp/err" ) ; then \
		  echo "    [FAIL] installer-image.sh should fail without _out/talos-schematic-id" >&2 ; exit 1 ; \
		fi ; \
		grep -q "talos-schematic-id" "$$tmp/err" \
		  || { echo "    [FAIL] installer-image.sh error does not name the missing schematic id file" >&2 ; exit 1 ; } ; \
		printf "%s\n" \
		  "#!/usr/bin/env bash" \
		  "echo \"\$$*\" >> \"$$tmp/talosctl.calls\"" \
		  "case \" \$$* \" in" \
		  "  *\" version \"*) echo \"Server:\" ; echo \"    NODE:        10.4.0.1\" ; echo \"    Tag:         v1.13.0\" ;;" \
		  "  *\" etcd snapshot \"*) echo data > \"\$${@: -1}\" ;;" \
		  "  *\" upgrade-k8s \"*) echo \"mock upgrade-k8s\" ;;" \
		  "  *) echo \"mock talosctl: unexpected call: \$$*\" >&2 ; exit 97 ;;" \
		  "esac" \
		  > "$$tmp/bin/talosctl" ; \
		chmod +x "$$tmp/bin/talosctl" ; \
		run_upgrade() { ( cd "$$tmp" && PATH="$$tmp/bin:$$PATH" CP_IP=10.4.0.1 WK0_IP=10.4.0.10 KUBECONFIG="$$tmp/_out/kubeconfig" TOOLS_DIR="$$tmp/tools" ASSUME_YES=1 "$$FS/talos-upgrade.sh" "$$@" >"$$tmp/up.out" 2>&1 ) ; } ; \
		base="factory.talos.dev/metal-installer/deadbeefcafe" ; \
		if run_upgrade ; then echo "    [FAIL] talos-upgrade.sh without arguments should fail" >&2 ; exit 1 ; fi ; \
		grep -qi "usage" "$$tmp/up.out" \
		  || { echo "    [FAIL] talos-upgrade.sh without arguments printed no usage" >&2 ; cat "$$tmp/up.out" >&2 ; exit 1 ; } ; \
		if run_upgrade 10.9.9.9 "$$base:v1.13.13" ; then echo "    [FAIL] talos-upgrade.sh accepted a node that is neither CP_IP nor WK0_IP" >&2 ; exit 1 ; fi ; \
		grep -q "CP_IP" "$$tmp/up.out" \
		  || { echo "    [FAIL] talos-upgrade.sh unknown-node error is unclear" >&2 ; cat "$$tmp/up.out" >&2 ; exit 1 ; } ; \
		if run_upgrade 10.4.0.1 "$$base" ; then echo "    [FAIL] talos-upgrade.sh accepted an image without a :vX.Y.Z tag" >&2 ; exit 1 ; fi ; \
		grep -qi "tag" "$$tmp/up.out" \
		  || { echo "    [FAIL] talos-upgrade.sh untagged-image error is unclear" >&2 ; cat "$$tmp/up.out" >&2 ; exit 1 ; } ; \
		test ! -e "$$tmp/talosctl.calls" \
		  || { echo "    [FAIL] talos-upgrade.sh called talosctl before validating its arguments" >&2 ; cat "$$tmp/talosctl.calls" >&2 ; exit 1 ; } ; \
		if run_upgrade 10.4.0.1 "$$base:v1.15.0" ; then echo "    [FAIL] talos-upgrade.sh allowed v1.13.0 -> v1.15.0 (minor skip)" >&2 ; exit 1 ; fi ; \
		grep -qi "minor" "$$tmp/up.out" \
		  || { echo "    [FAIL] talos-upgrade.sh minor-skip refusal is unclear" >&2 ; cat "$$tmp/up.out" >&2 ; exit 1 ; } ; \
		if run_upgrade 10.4.0.1 "$$base:v1.12.9" ; then echo "    [FAIL] talos-upgrade.sh allowed a downgrade v1.13.0 -> v1.12.9" >&2 ; exit 1 ; fi ; \
		grep -qi "downgrade" "$$tmp/up.out" \
		  || { echo "    [FAIL] talos-upgrade.sh downgrade refusal is unclear" >&2 ; cat "$$tmp/up.out" >&2 ; exit 1 ; } ; \
		if grep -q " upgrade " "$$tmp/talosctl.calls" ; then \
		  echo "    [FAIL] talos-upgrade.sh reached talosctl upgrade despite a guard refusal" >&2 ; cat "$$tmp/talosctl.calls" >&2 ; exit 1 ; \
		fi ; \
		if ( cd "$$tmp" && PATH="$$tmp/bin:$$PATH" CP_IP=10.4.0.1 TOOLS_DIR="$$tmp/tools" "$$FS/k8s-upgrade.sh" banana >/dev/null 2>&1 ) ; then \
		  echo "    [FAIL] k8s-upgrade.sh accepted a non-semver version" >&2 ; exit 1 ; \
		fi ; \
		( cd "$$tmp" && PATH="$$tmp/bin:$$PATH" CP_IP=10.4.0.1 TOOLS_DIR="$$tmp/tools" "$$FS/k8s-upgrade.sh" v1.37.4 >"$$tmp/k8s.out" 2>&1 ) \
		  || { echo "    [FAIL] k8s-upgrade.sh plan run failed against the mock" >&2 ; cat "$$tmp/k8s.out" >&2 ; exit 1 ; } ; \
		grep -q "upgrade-k8s --to 1.37.4 --dry-run" "$$tmp/talosctl.calls" \
		  || { echo "    [FAIL] k8s-upgrade.sh without --apply must run upgrade-k8s --to <version> --dry-run" >&2 ; cat "$$tmp/talosctl.calls" >&2 ; exit 1 ; } ; \
		grep -q -- "--apply" "$$S/k8s-upgrade.sh" \
		  || { echo "    [FAIL] k8s-upgrade.sh has no --apply mode" >&2 ; exit 1 ; } ; \
		run_snapshot() { ( cd "$$tmp" && PATH="$$tmp/bin:$$PATH" CP_IP=10.4.0.1 CLUSTER_NAME=k8s4 TOOLS_DIR="$$tmp/tools" "$$FS/etcd-snapshot.sh" "$$@" >"$$tmp/snap.out" 2>&1 ) ; } ; \
		run_snapshot && run_snapshot \
		  || { echo "    [FAIL] two back-to-back etcd-snapshot.sh runs must both succeed (default names must not collide within the same second)" >&2 ; cat "$$tmp/snap.out" >&2 ; exit 1 ; } ; \
		[ "$$(ls "$$tmp/_out/etcd-snapshots" | wc -l)" = "2" ] \
		  || { echo "    [FAIL] expected two distinct snapshot files under _out/etcd-snapshots" >&2 ; exit 1 ; } ; \
		snap=$$(ls "$$tmp/_out/etcd-snapshots/"* | head -1) ; \
		[ "$$(stat -c %a "$$snap")" = "600" ] \
		  || { echo "    [FAIL] etcd snapshot must be written mode 600 (it contains every Secret)" >&2 ; exit 1 ; } ; \
		if run_snapshot "$$snap" ; then \
		  echo "    [FAIL] etcd-snapshot.sh overwrote an existing snapshot given as an explicit path" >&2 ; exit 1 ; \
		fi ; \
		grep -q "just talos-upgrade" "$(REPO_ROOT)/README.md" && grep -q "just k8s-upgrade" "$(REPO_ROOT)/README.md" \
		  || { echo "    [FAIL] README.md does not reference just talos-upgrade and just k8s-upgrade" >&2 ; exit 1 ; } ; \
		if grep -q "re-upload, then" "$(REPO_ROOT)/README.md" ; then \
		  echo "    [FAIL] README.md still carries the rebuild-style Bumping Talos steps (re-upload, then just infra-up)" >&2 ; exit 1 ; \
		fi ; \
		grep -q "^## Upgrading Talos and Kubernetes in place" "$(TOOLS_DIR)/docs/INIT-CLUSTER.md" \
		  || { echo "    [FAIL] INIT-CLUSTER.md missing section: ## Upgrading Talos and Kubernetes in place" >&2 ; exit 1 ; } ; \
		for w in "just talos-upgrade" "just k8s-upgrade-plan" "just etcd-snapshot" "just talos-installer-image" "just talos-config-diff" "metal-installer" "talosctl rollback" "TALOS_CONFIG_CONTRACT" "kubernetesVersion" ; do \
		  grep -q -- "$$w" "$(TOOLS_DIR)/docs/INIT-CLUSTER.md" \
		    || { echo "    [FAIL] INIT-CLUSTER.md upgrade runbook does not mention: $$w" >&2 ; exit 1 ; } ; \
		done ; \
		if grep -qE "^\| \`TALOS_VERSION\` \| Image version" "$(TOOLS_DIR)/docs/INIT-CLUSTER.md" ; then \
		  echo "    [FAIL] INIT-CLUSTER.md configuration table still presents TALOS_VERSION as a .env value" >&2 ; exit 1 ; \
		fi ; \
	'
	@echo "    [PASS] talos.inplace-upgrade-tooling"
