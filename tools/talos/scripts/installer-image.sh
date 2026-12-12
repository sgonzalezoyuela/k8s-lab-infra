#!/usr/bin/env bash
# Print the Image Factory installer image for this cluster's schematic.
#
# Usage:  installer-image.sh [version]        (default: $TALOS_VERSION)
# Output: factory.talos.dev/<platform>-installer/<schematic-id>:<version>
set -euo pipefail

: "${TOOLS_DIR:?TOOLS_DIR not set; run inside the cluster nix develop shell}"

# The platform defaults to `metal`. Nodes boot the NoCloud ISO once and then
# run whatever image `machine.install.image` wrote to disk, which has always
# been the metal one; switching a running node to `nocloud-installer` would
# make Talos read the Proxmox cloud-init drive on every boot.

SCHEMATIC_ID_FILE="$PWD/_out/talos-schematic-id"
platform="${TALOS_INSTALLER_PLATFORM:-metal}"
version="${1:-${TALOS_VERSION:-}}"

if ! [[ "${version}" =~ ^v[0-9]+\.[0-9]+\.[0-9]+([-+.][0-9A-Za-z.-]+)?$ ]]; then
  echo "usage: installer-image.sh [vX.Y.Z]   (got: '${version}'; default is \$TALOS_VERSION)" >&2
  exit 2
fi

if [ ! -s "${SCHEMATIC_ID_FILE}" ]; then
  echo "!!! ${SCHEMATIC_ID_FILE} not found or empty." >&2
  echo "    It is written by 'just talos-image' (the id for tools/talos/schematic.yaml)." >&2
  exit 1
fi

schematic_id="$(tr -d '[:space:]' < "${SCHEMATIC_ID_FILE}")"

printf 'factory.talos.dev/%s-installer/%s:%s\n' "${platform}" "${schematic_id}" "${version}"
