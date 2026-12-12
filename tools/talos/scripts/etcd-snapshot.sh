#!/usr/bin/env bash
# Take an etcd snapshot from the control plane. Does not change the cluster.
#
# Usage: etcd-snapshot.sh [path]
# Default path: _out/etcd-snapshots/etcd-<cluster>-<UTC timestamp>.db
#
# The snapshot contains every Secret in the cluster. It is written mode 600
# under the gitignored _out/. Copy it off this machine before an upgrade.
set -euo pipefail

: "${TOOLS_DIR:?TOOLS_DIR not set; run inside the cluster nix develop shell}"
: "${CP_IP:?CP_IP must be set}"

TALOSCONFIG_PATH="${TALOSCONFIG_PATH:-$PWD/_out/talosconfig}"

if [ ! -f "${TALOSCONFIG_PATH}" ]; then
  echo "!!! ${TALOSCONFIG_PATH} not found" >&2
  exit 1
fi

out="${1:-}"
if [ -z "${out}" ]; then
  dir="${ETCD_SNAPSHOT_DIR:-$PWD/_out/etcd-snapshots}"
  base="${dir}/etcd-${CLUSTER_NAME:-cluster}-$(date -u +%Y%m%dT%H%M%SZ)"
  out="${base}.db"
  # Two snapshots in the same second (e.g. back-to-back recipes) must not
  # collide; an explicitly given path is never renamed, only refused below.
  n=1
  while [ -e "${out}" ]; do
    out="${base}-${n}.db"
    n=$(( n + 1 ))
  done
fi

if [ -e "${out}" ]; then
  echo "!!! ${out} already exists; refusing to overwrite a snapshot" >&2
  exit 1
fi

umask 077
mkdir -p "$(dirname "${out}")"

echo ">>> etcd snapshot from cp (${CP_IP}) -> ${out}"
talosctl --talosconfig "${TALOSCONFIG_PATH}" -n "${CP_IP}" etcd snapshot "${out}"

if [ ! -s "${out}" ]; then
  echo "!!! snapshot file is missing or empty: ${out}" >&2
  exit 1
fi

echo ">>> snapshot written: ${out} ($(du -h "${out}" | cut -f1))"
echo "    Restore path: talosctl bootstrap --recover-from=<snapshot> on a wiped control plane."
