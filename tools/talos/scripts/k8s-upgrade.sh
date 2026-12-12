#!/usr/bin/env bash
# Upgrade Kubernetes on a live cluster with `talosctl upgrade-k8s`.
#
# Usage: k8s-upgrade.sh <version> [--apply]
#
# Without --apply this is a dry run: it checks compatibility, lists API
# resources affected by the new version and prints the plan. With --apply:
# health gate -> etcd snapshot -> confirmation -> upgrade -> wait Ready.
set -euo pipefail

: "${TOOLS_DIR:?TOOLS_DIR not set; run inside the cluster nix develop shell}"
: "${CP_IP:?CP_IP must be set}"

SCRIPTS="$TOOLS_DIR/talos/scripts"
TALOSCONFIG_PATH="${TALOSCONFIG_PATH:-$PWD/_out/talosconfig}"

usage() {
  cat >&2 <<EOF
usage: k8s-upgrade.sh <version> [--apply]

  version   Kubernetes version X.Y.Z (a leading v is accepted)
  --apply   perform the upgrade; without it only the dry run is executed

The talosctl in use must know the target version: use the talosctl of the
Talos release the cluster runs, and upgrade Talos before Kubernetes when the
target Kubernetes minor is not supported by the running Talos.

environment:
  ASSUME_YES=1         skip the confirmation prompt
  SKIP_HEALTH_GATE=1   skip the pre-upgrade health gate
EOF
}

if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then
  usage
  exit 2
fi
version="$1"
mode="${2:-}"

if ! [[ "${version}" =~ ^v?[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "!!! version must be X.Y.Z (got: ${version})" >&2
  usage
  exit 2
fi
if [ -n "${mode}" ] && [ "${mode}" != "--apply" ]; then
  echo "!!! unknown argument: ${mode}" >&2
  usage
  exit 2
fi
to="${version#v}"

if [ ! -f "${TALOSCONFIG_PATH}" ]; then
  echo "!!! ${TALOSCONFIG_PATH} not found" >&2
  exit 1
fi

t() { talosctl --talosconfig "${TALOSCONFIG_PATH}" "$@"; }

if [ "${mode}" != "--apply" ]; then
  echo ">>> dry run: Kubernetes -> ${to} (no component is changed; the new images are pre-pulled onto the nodes)"
  t -n "${CP_IP}" upgrade-k8s --to "${to}" --dry-run
  echo ">>> dry run finished. Apply with: just k8s-upgrade ${to}"
  exit 0
fi

if [ "${SKIP_HEALTH_GATE:-0}" = "1" ]; then
  echo "warn: SKIP_HEALTH_GATE=1, not checking cluster health before the upgrade" >&2
else
  "${SCRIPTS}/cluster-health.sh"
fi

"${SCRIPTS}/etcd-snapshot.sh"

if [ "${ASSUME_YES:-0}" != "1" ]; then
  if [ ! -t 0 ]; then
    echo "!!! not a terminal; set ASSUME_YES=1 to upgrade non-interactively" >&2
    exit 1
  fi
  echo
  echo "About to upgrade Kubernetes to ${to} on every node (control plane first, then kubelets)."
  read -r -p "Type the version to proceed: " answer
  if [ "${answer#v}" != "${to}" ]; then
    echo "aborted" >&2
    exit 1
  fi
fi

echo ">>> talosctl upgrade-k8s --to ${to}"
t -n "${CP_IP}" upgrade-k8s --to "${to}"

"${SCRIPTS}/wait-nodes-ready.sh"

"${SCRIPTS}/cluster-health.sh" \
  || echo "warn: post-upgrade health gate failed; re-run 'just cluster-health'" >&2
