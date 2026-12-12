#!/usr/bin/env bash
# Read-only health gate for a running cluster. Run on its own
# (`just cluster-health`) and as the gate around every upgrade step.
#
# Exit 1 when a Talos API does not answer, a Kubernetes node is missing,
# not Ready or still cordoned, or etcd status cannot be read. Pods that are
# not Running/Succeeded are only listed: right after a reboot some are
# legitimately still starting.
set -euo pipefail

: "${TOOLS_DIR:?TOOLS_DIR not set; run inside the cluster nix develop shell}"
: "${CP_IP:?CP_IP must be set}"
: "${WK0_IP:?WK0_IP must be set}"
: "${KUBECONFIG:?KUBECONFIG must be set (provided by the flake)}"

TALOSCONFIG_PATH="${TALOSCONFIG_PATH:-$PWD/_out/talosconfig}"
EXPECTED_NODES="${EXPECTED_NODES:-2}"

if [ ! -f "${TALOSCONFIG_PATH}" ]; then
  echo "!!! ${TALOSCONFIG_PATH} not found" >&2
  exit 1
fi

t() { talosctl --talosconfig "${TALOSCONFIG_PATH}" "$@"; }
k() { kubectl --kubeconfig "${KUBECONFIG}" --request-timeout=20s "$@"; }

fail=0

echo ">>> Talos API"
for node in "${CP_IP}" "${WK0_IP}"; do
  tag="$(t -n "${node}" version --short 2>/dev/null | awk '$1=="Tag:"{print $2; exit}' || true)"
  if [ -n "${tag}" ]; then
    echo "    ${node}: ${tag}"
  else
    echo "!!! ${node}: Talos API not answering" >&2
    fail=1
  fi
done

echo ">>> Kubernetes nodes"
# One line per node: <name> <Ready status> <unschedulable or empty>
nodes="$(k get nodes -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.status.conditions[?(@.type=="Ready")].status}{" "}{.spec.unschedulable}{"\n"}{end}' 2>/dev/null || true)"
total=0
while read -r name ready unschedulable; do
  [ -z "${name}" ] && continue
  total=$(( total + 1 ))
  echo "    ${name}: Ready=${ready}${unschedulable:+ cordoned}"
  if [ "${ready}" != "True" ]; then
    echo "!!! node ${name} is not Ready" >&2
    fail=1
  fi
  if [ "${unschedulable}" = "true" ]; then
    echo "!!! node ${name} is cordoned (kubectl uncordon ${name} once it is healthy)" >&2
    fail=1
  fi
done <<<"${nodes}"
if [ "${total}" -lt "${EXPECTED_NODES}" ]; then
  echo "!!! expected ${EXPECTED_NODES} Kubernetes nodes, found ${total}" >&2
  fail=1
fi

echo ">>> etcd"
if ! t -n "${CP_IP}" etcd status; then
  echo "!!! etcd status failed on ${CP_IP}" >&2
  fail=1
fi

echo ">>> pods not Running/Succeeded"
pods="$(k get pods -A --no-headers --field-selector=status.phase!=Running,status.phase!=Succeeded 2>/dev/null || true)"
if [ -n "${pods}" ]; then
  printf '%s\n' "${pods}" | sed 's/^/    /'
  echo "warn: the pods above are not Running; check them before continuing" >&2
else
  echo "    none"
fi

if [ "${fail}" -ne 0 ]; then
  echo "!!! cluster health gate FAILED" >&2
  exit 1
fi
echo ">>> cluster health gate passed"
