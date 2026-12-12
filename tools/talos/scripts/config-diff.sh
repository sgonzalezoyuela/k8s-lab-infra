#!/usr/bin/env bash
# Show what applying the rendered machine configs would change on the live
# nodes (`talosctl apply-config --dry-run`). Nothing is applied.
#
# Compares _out/cp.yaml and _out/wk0.yaml as they are on disk; it does NOT
# re-render them. The diff can include secrets from the machine config.
set -euo pipefail

: "${TOOLS_DIR:?TOOLS_DIR not set; run inside the cluster nix develop shell}"
: "${CP_IP:?CP_IP must be set}"
: "${WK0_IP:?WK0_IP must be set}"

TALOSCONFIG_PATH="${TALOSCONFIG_PATH:-$PWD/_out/talosconfig}"

if [ ! -f "${TALOSCONFIG_PATH}" ]; then
  echo "!!! ${TALOSCONFIG_PATH} not found" >&2
  exit 1
fi

for pair in "cp:${CP_IP}" "wk0:${WK0_IP}"; do
  name="${pair%%:*}"
  ip="${pair#*:}"
  file="_out/${name}.yaml"
  if [ ! -f "${file}" ]; then
    echo "!!! ${file} not found" >&2
    exit 1
  fi
  echo ">>> ${name} (${ip}) <- ${file}"
  talosctl --talosconfig "${TALOSCONFIG_PATH}" -n "${ip}" apply-config --dry-run -f "${file}"
  echo
done
