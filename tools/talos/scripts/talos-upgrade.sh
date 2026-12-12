#!/usr/bin/env bash
# Upgrade Talos on ONE node of a live cluster, in place (A/B image scheme).
#
# Usage: talos-upgrade.sh <node-ip> <installer-image>
#
# Sequence: validate arguments -> version guard -> health gate -> etcd
# snapshot -> confirmation -> talosctl upgrade (drains and reboots the node)
# -> wait for the new version and for all nodes Ready.
set -euo pipefail

: "${TOOLS_DIR:?TOOLS_DIR not set; run inside the cluster nix develop shell}"
: "${CP_IP:?CP_IP must be set}"
: "${WK0_IP:?WK0_IP must be set}"

SCRIPTS="$TOOLS_DIR/talos/scripts"
TALOSCONFIG_PATH="${TALOSCONFIG_PATH:-$PWD/_out/talosconfig}"
TIMEOUT="${TIMEOUT:-600}"            # seconds to wait for the new version
POLL_INTERVAL="${POLL_INTERVAL:-7}"  # seconds

usage() {
  cat >&2 <<EOF
usage: talos-upgrade.sh <node-ip> <installer-image>

  node-ip           CP_IP (${CP_IP}) or WK0_IP (${WK0_IP}); one node per run
  installer-image   image reference with a :vX.Y.Z tag, for example
                      ghcr.io/siderolabs/installer:v1.13.13        (Talos <= 1.13)
                      \$(just talos-installer-image v1.14.7)        (Image Factory)

environment:
  ASSUME_YES=1                      skip the confirmation prompt
  SKIP_HEALTH_GATE=1                skip the pre-upgrade health gate
  TALOS_UPGRADE_ALLOW_DOWNGRADE=1   allow a target older than the running version
EOF
}

# ---------------------------------------------------------------------------
# 1. Validate arguments (no cluster access yet).
# ---------------------------------------------------------------------------
if [ "$#" -ne 2 ]; then
  usage
  exit 2
fi
node="$1"
image="$2"

case "${node}" in
  "${CP_IP}")  role="control plane" ;;
  "${WK0_IP}") role="worker" ;;
  *)
    echo "!!! ${node} is neither CP_IP (${CP_IP}) nor WK0_IP (${WK0_IP})" >&2
    exit 2
    ;;
esac

if ! [[ "${image}" =~ ^[^[:space:]@]+:(v[0-9]+\.[0-9]+\.[0-9]+([-+.][0-9A-Za-z.-]+)?)$ ]]; then
  echo "!!! installer image must end in a :vX.Y.Z tag (got: ${image})" >&2
  exit 2
fi
target="${BASH_REMATCH[1]}"

if [ ! -f "${TALOSCONFIG_PATH}" ]; then
  echo "!!! ${TALOSCONFIG_PATH} not found" >&2
  exit 1
fi

t() { talosctl --talosconfig "${TALOSCONFIG_PATH}" "$@"; }
server_tag() { t -n "$1" version --short 2>/dev/null | awk '$1=="Tag:"{print $2; exit}'; }
# "v1.13.0-rc.1" -> "1 13 0"
split_version() {
  local v="${1#v}"
  v="${v%%[-+]*}"
  echo "${v//./ }"
}

# ---------------------------------------------------------------------------
# 2. Version guard: one minor at a time, no accidental downgrade.
# ---------------------------------------------------------------------------
current="$(server_tag "${node}" || true)"
if [ -z "${current}" ]; then
  echo "!!! cannot read the running Talos version from ${node}" >&2
  exit 1
fi

read -r cur_major cur_minor cur_patch <<<"$(split_version "${current}")"
read -r tgt_major tgt_minor tgt_patch <<<"$(split_version "${target}")"

echo ">>> ${role} ${node}: Talos ${current} -> ${target}"
echo "    image: ${image}"

if [ "${tgt_major}" -ne "${cur_major}" ]; then
  echo "!!! major version change (${current} -> ${target}) is not supported by this recipe" >&2
  exit 1
fi
if [ "${tgt_minor}" -gt $(( cur_minor + 1 )) ]; then
  echo "!!! ${current} -> ${target} skips a minor release." >&2
  echo "    Talos only tests upgrades between adjacent minors: go to the latest" >&2
  echo "    v${cur_major}.$(( cur_minor + 1 )).x first." >&2
  exit 1
fi
if [ "${tgt_minor}" -lt "${cur_minor}" ] \
   || { [ "${tgt_minor}" -eq "${cur_minor}" ] && [ "${tgt_patch}" -lt "${cur_patch}" ]; }; then
  if [ "${TALOS_UPGRADE_ALLOW_DOWNGRADE:-0}" != "1" ]; then
    echo "!!! ${current} -> ${target} is a downgrade; set TALOS_UPGRADE_ALLOW_DOWNGRADE=1 if intended" >&2
    exit 1
  fi
  echo "warn: downgrade allowed by TALOS_UPGRADE_ALLOW_DOWNGRADE=1" >&2
fi
if [ "${tgt_minor}" -eq $(( cur_minor + 1 )) ]; then
  echo "    note: minor upgrade. ${current} should already be the latest v${cur_major}.${cur_minor}.x patch."
fi
if [ "${current}" = "${target}" ]; then
  echo "    note: same version; this re-installs it (use to change the schematic/extensions)."
fi

# ---------------------------------------------------------------------------
# 3. Health gate, etcd snapshot, confirmation.
# ---------------------------------------------------------------------------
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
  echo "About to drain and reboot the ${role} (${node}) into Talos ${target}."
  read -r -p "Type the node IP to proceed: " answer
  if [ "${answer}" != "${node}" ]; then
    echo "aborted" >&2
    exit 1
  fi
fi

# ---------------------------------------------------------------------------
# 4. Upgrade. talosctl waits for the node to come back by default.
# ---------------------------------------------------------------------------
echo ">>> talosctl upgrade -n ${node}"
t upgrade -n "${node}" --image "${image}"

# ---------------------------------------------------------------------------
# 5. Verify: the node reports the target version, then every node is Ready.
# ---------------------------------------------------------------------------
deadline=$(( $(date +%s) + TIMEOUT ))
while :; do
  now="$(server_tag "${node}" || true)"
  if [ "${now}" = "${target}" ]; then
    echo ">>> ${node} reports Talos ${now}"
    break
  fi
  if [ "$(date +%s)" -ge "${deadline}" ]; then
    echo "!!! ${node} reports '${now:-no answer}' after ${TIMEOUT}s, expected ${target}" >&2
    echo "    If it still reports ${current}, the new image failed to boot and Talos" >&2
    echo "    fell back to the previous one. Inspect: talosctl -n ${node} dmesg" >&2
    exit 1
  fi
  echo "    ${node} reports '${now:-no answer}', waiting for ${target}"
  sleep "${POLL_INTERVAL}"
done

"${SCRIPTS}/wait-nodes-ready.sh"

echo ">>> extensions on ${node}"
t -n "${node}" get extensions || true

"${SCRIPTS}/cluster-health.sh" \
  || echo "warn: post-upgrade health gate failed; re-run 'just cluster-health' before the next node" >&2
