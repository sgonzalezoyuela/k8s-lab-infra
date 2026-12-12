#!/usr/bin/env bash
# Generate Talos machine configs (controlplane + worker) with per-node patches.
#
# Idempotence guarantees:
#   - _out/secrets.yaml is generated ONCE (first run only). Subsequent runs
#     reuse it, so cluster PKI is preserved across .env edits.
#   - Base configs (_out/{controlplane,worker,talosconfig}.yaml) are always
#     re-rendered via `--with-secrets _out/secrets.yaml --force`, picking up
#     the (possibly updated) CP_IP for the cluster endpoint URL while keeping
#     the existing PKI.
#   - Per-node patches and final per-node configs are always re-rendered.
set -euo pipefail

: "${TOOLS_DIR:?TOOLS_DIR not set; run inside the cluster nix develop shell}"

# Inputs from the shared tools library:
PATCHES_DIR="$TOOLS_DIR/talos/patches"
# Outputs go to $PWD/_out (cluster directory).

# ---------------------------------------------------------------------------
# 1. Source .env (so the script works when invoked outside `just`).
#    Version pins are owned by the cluster flake: values already in the
#    environment win over stale copies in .env.
# ---------------------------------------------------------------------------
pinned_talos_version="${TALOS_VERSION:-}"
pinned_kubernetes_version="${KUBERNETES_VERSION:-}"
pinned_config_contract="${TALOS_CONFIG_CONTRACT:-}"
pinned_installer_image="${TALOS_INSTALLER_IMAGE:-}"
if [ -f .env ]; then
  # shellcheck disable=SC1091
  set -a; . ./.env; set +a
fi
if [ -n "$pinned_talos_version" ]; then export TALOS_VERSION="$pinned_talos_version"; fi
if [ -n "$pinned_kubernetes_version" ]; then export KUBERNETES_VERSION="$pinned_kubernetes_version"; fi
if [ -n "$pinned_config_contract" ]; then export TALOS_CONFIG_CONTRACT="$pinned_config_contract"; fi
if [ -n "$pinned_installer_image" ]; then export TALOS_INSTALLER_IMAGE="$pinned_installer_image"; fi

# Config version contract. The patch templates under talos/patches/ are
# written against the v1alpha1 layout (.machine.install, .machine.network,
# .machine.kubelet). talosctl >= 1.14 generates the multi-document layout by
# default, which those patches conflict with, so the contract is pinned.
# Clusters upgraded in place keep the layout they were created with.
TALOS_CONFIG_CONTRACT="${TALOS_CONFIG_CONTRACT:-v1.13.0}"

# ---------------------------------------------------------------------------
# 2. Assert required environment variables.
# ---------------------------------------------------------------------------
required_vars=(
  CLUSTER_NAME
  CP_IP
  WK0_IP
  CP_HOSTNAME
  WK0_HOSTNAME
  NETWORK_CIDR
  NETWORK_GATEWAY
  NETWORK_DNS
)

missing=()
for v in "${required_vars[@]}"; do
  if [ -z "${!v:-}" ]; then
    missing+=("$v")
  fi
done
if [ ${#missing[@]} -gt 0 ]; then
  echo "gen-config.sh: missing required env vars: ${missing[*]}" >&2
  exit 1
fi

# ---------------------------------------------------------------------------
# 3. Prepare output dirs.
# ---------------------------------------------------------------------------
mkdir -p _out _out/patches

# ---------------------------------------------------------------------------
# 4. Generate cluster secrets ONCE (PKI must be stable across reruns).
# ---------------------------------------------------------------------------
if [ ! -f _out/secrets.yaml ]; then
  echo "==> generating cluster secrets (one-time): _out/secrets.yaml"
  talosctl gen secrets -o _out/secrets.yaml
  chmod 600 _out/secrets.yaml
else
  echo "==> reusing existing _out/secrets.yaml"
fi

# ---------------------------------------------------------------------------
# 5. (Re)render base configs from existing secrets.
#    --force overwrites controlplane.yaml/worker.yaml/talosconfig but
#    --with-secrets ensures the EXISTING PKI is reused.
# ---------------------------------------------------------------------------
gen_args=(
  --output-dir _out
  --with-secrets _out/secrets.yaml
  --talos-version "${TALOS_CONFIG_CONTRACT}"
  --force
)
# Optional pins. Unset = talosctl's default for its own version.
if [ -n "${KUBERNETES_VERSION:-}" ]; then
  gen_args+=(--kubernetes-version "${KUBERNETES_VERSION#v}")
fi
if [ -n "${TALOS_INSTALLER_IMAGE:-}" ]; then
  gen_args+=(--install-image "${TALOS_INSTALLER_IMAGE}")
fi

echo "==> rendering base configs from secrets (contract ${TALOS_CONFIG_CONTRACT}, kubernetes ${KUBERNETES_VERSION:-talosctl default}, installer ${TALOS_INSTALLER_IMAGE:-talosctl default})"
talosctl gen config "${CLUSTER_NAME}" "https://${CP_IP}:6443" "${gen_args[@]}"
chmod 600 _out/talosconfig

# Endpoints (CP only) and nodes (CP + WK0) go into talosconfig right away:
# `gen config --force` just replaced the file, and a failure in the patch or
# validate steps below must not leave it without endpoints.
echo "==> patching talosconfig with endpoints/nodes"
talosctl --talosconfig _out/talosconfig config endpoint "${CP_IP}"
talosctl --talosconfig _out/talosconfig config node     "${CP_IP}" "${WK0_IP}"

# ---------------------------------------------------------------------------
# 6. Render per-node patches (explicit envsubst allowlist).
# ---------------------------------------------------------------------------
echo "==> rendering per-node patches"
allowlist='${CP_HOSTNAME} ${CP_IP} ${WK0_HOSTNAME} ${WK0_IP} ${NETWORK_CIDR} ${NETWORK_GATEWAY} ${NETWORK_DNS}'
envsubst "$allowlist" < "$PATCHES_DIR/cp.yaml.tpl"  > _out/patches/cp.yaml
envsubst "$allowlist" < "$PATCHES_DIR/wk0.yaml.tpl" > _out/patches/wk0.yaml

# The base controlplane.yaml/worker.yaml ship with a `HostnameConfig` doc
# (auto: stable) that *conflicts* with `machine.network.hostname` set in the
# v1alpha1 doc above (validator: "static hostname is already set in v1alpha1
# config"). Append a strategic-merge "$patch: delete" doc to drop that
# HostnameConfig so v1alpha1's static hostname is the single source of truth.
# We append literally here (rather than in the template) because envsubst
# would otherwise consume the leading `$` of `$patch`.
for node in cp wk0; do
  cat >> "_out/patches/${node}.yaml" <<'EOF'
---
apiVersion: v1alpha1
kind: HostnameConfig
$patch: delete
EOF
done

# ---------------------------------------------------------------------------
# 6b. Optional: trust an operator-supplied CA on every node.
#
# When TALOS_TRUSTED_CA_PATH is set (path relative to the cluster dir, or
# absolute) and points at a PEM cert/bundle, append a TrustedRootsConfig
# document (Talos >= v1.8) to each per-node patch. Talos adds these roots to
# the host trust store used by Talos services and containerd (e.g. pulling
# images from a registry fronted by this CA). Clusters that leave the var
# unset are unaffected. Appended here (after envsubst, like the HostnameConfig
# doc above) so the PEM is copied verbatim and never run through envsubst.
# ---------------------------------------------------------------------------
if [ -n "${TALOS_TRUSTED_CA_PATH:-}" ]; then
  if [ ! -f "$TALOS_TRUSTED_CA_PATH" ]; then
    echo "gen-config.sh: TALOS_TRUSTED_CA_PATH set but file not found: $TALOS_TRUSTED_CA_PATH" >&2
    exit 1
  fi
  echo "==> adding operator CA to Talos trusted roots: $TALOS_TRUSTED_CA_PATH"
  for node in cp wk0; do
    {
      echo '---'
      echo 'apiVersion: v1alpha1'
      echo 'kind: TrustedRootsConfig'
      echo 'name: operator-trusted-ca'
      echo 'certificates: |-'
      sed 's/^/    /' "$TALOS_TRUSTED_CA_PATH"
    } >> "_out/patches/${node}.yaml"
  done
fi

# ---------------------------------------------------------------------------
# 7. Apply patches to base configs to produce final per-node machine configs.
# ---------------------------------------------------------------------------
echo "==> applying patches"
talosctl machineconfig patch _out/controlplane.yaml \
  --patch @_out/patches/cp.yaml -o _out/cp.yaml
talosctl machineconfig patch _out/worker.yaml \
  --patch @_out/patches/wk0.yaml -o _out/wk0.yaml

# ---------------------------------------------------------------------------
# 8. Validate final configs against the metal install mode.
# ---------------------------------------------------------------------------
echo "==> validating"
talosctl validate --config _out/cp.yaml  --mode metal
talosctl validate --config _out/wk0.yaml --mode metal

echo "==> done. Outputs in _out/"
