# Companion: talos.inplace-upgrade-tooling

## Why

The only documented way to change a cluster's Talos version was the README
section "Bumping Talos for a cluster": rebuild the ISO, re-render machine
configs, re-upload snippets, `just infra-up`. That is a first-boot flow. On a
live cluster it re-applies OpenTofu with `-auto-approve` and re-renders
machine configs from templates that may have moved on since the cluster was
built. Talos and Kubernetes are upgraded in place through the Talos API
(`talosctl upgrade`, `talosctl upgrade-k8s`); the repo had no recipes for it.

Three defects surfaced while planning the k8s4 upgrade (2026-12-12):

| Defect | Evidence |
|---|---|
| `gen-config.sh` breaks under talosctl >= 1.14 | talosctl 1.14 generates the multi-document layout by default. The v1alpha1 patch templates then conflict: `UnattendedInstallConfig config is incompatible with v1alpha1 config (.machine.install)`, `.machine.network.nameservers is already set`, `kubelet config is already set`. The script had already overwritten `_out/talosconfig`, which was left without endpoints. With `--talos-version v1.13.0` it renders and validates in the single-document layout live clusters use. |
| Nodes never got the schematic's extensions | Rendered configs install `ghcr.io/siderolabs/installer:<ver>` (talosctl default). The Image Factory ISO is only the boot medium; the installed OS is the plain metal image (`talosctl get extensions` empty, `talos.platform=metal`). From Talos 1.14 the ghcr installer is no longer published. |
| `TALOS_VERSION` had two sources | The cluster flake exports it, then the shellHook and every script source `.env`, which wins. k8s6: flake `v1.13.0`, effective `v1.13.8`. |

## Design

### Version pins live in the cluster flake (tracked in git)

`mkClusterShell` gains three optional arguments, exported only when non-empty:

| Flake argument | Env var | Consumed by | Unset means |
|---|---|---|---|
| `kubernetesVersion` | `KUBERNETES_VERSION` | `gen-config.sh` (`--kubernetes-version`) | talosctl default |
| `talosConfigContract` | `TALOS_CONFIG_CONTRACT` | `gen-config.sh` (`--talos-version`) | `v1.13.0` (default lives in the script) |
| `talosInstallerImage` | `TALOS_INSTALLER_IMAGE` | `gen-config.sh` (`--install-image`) | talosctl default |

They are deliberately NOT added to `tools/.env.example`: the cluster smoke
test requires every `.env.example` key to be non-empty in each cluster's
gitignored `.env`, and version pins belong in git.

The contract default sits in `gen-config.sh` next to the reason: the patch
templates under `tools/talos/patches/` are written against the v1alpha1
layout. Moving a cluster to the 1.14 document layout means rewriting those
templates; that is a separate feature.

### TALOS_VERSION precedence

- `flake.nix` shellHook: after sourcing `.env`, warn if `.env` carried a
  different `TALOS_VERSION`, then re-export the flake's value.
- `build-image.sh`, `render-tfvars.sh`, `gen-config.sh`: remember a
  `TALOS_VERSION` (and the other flake pins) already in the environment,
  source `.env`, restore. When the environment has none (test fixtures, the
  tools-maintainer shell) the `.env` value is still used.
- `clusters/k8s6/flake.nix`: `talosVersion = "v1.13.8"` so its effective
  version does not silently change from v1.13.8 to v1.13.0.

### Scripts (`tools/talos/scripts/`)

| Script | Recipe | Behaviour |
|---|---|---|
| `cluster-health.sh` | `just cluster-health` | Read-only gate. Fails when a Talos API is unreachable, a node is not Ready, or etcd status fails. Lists non-running pods as a warning. |
| `etcd-snapshot.sh [path]` | `just etcd-snapshot [path]` | `talosctl etcd snapshot` to `_out/etcd-snapshots/etcd-<cluster>-<UTC>.db` (mode 600), refuses to overwrite. |
| `installer-image.sh [version]` | `just talos-installer-image [version]` | Prints `factory.talos.dev/${TALOS_INSTALLER_PLATFORM:-metal}-installer/<schematic-id>:<version>`. |
| `talos-upgrade.sh <node-ip> <image>` | `just talos-upgrade <node-ip> <image>` | Validates args, refuses minor skips and downgrades, health gate, etcd snapshot, confirmation, `talosctl upgrade`, waits for the new version and for nodes Ready. One node per invocation. |
| `k8s-upgrade.sh <version> [--apply]` | `just k8s-upgrade-plan <version>` / `just k8s-upgrade <version>` | `talosctl upgrade-k8s --to`; dry-run unless `--apply`; apply runs the gate, a snapshot and a confirmation first. |
| `config-diff.sh` | `just talos-config-diff` | `talosctl apply-config --dry-run` of `_out/{cp,wk0}.yaml` against the live nodes. Read-only. |

Escape hatches (env): `SKIP_HEALTH_GATE=1`, `ASSUME_YES=1`,
`TALOS_UPGRADE_ALLOW_DOWNGRADE=1`.

Why `metal-installer`: nodes boot the NoCloud ISO once, then run the image
written by `machine.install.image`, which has always been the metal one.
Switching a running node to `nocloud-installer` would make Talos start
reading the Proxmox cloud-init drive on every boot.

None of the new recipes depends on `infra-up`, `talos-config`,
`talos-bootstrap` or `kubeconfig`. `kubeconfig` and `talos-bootstrap` still
depend on `infra-up` (unchanged here); the runbook says not to run them
against a live cluster.

## Files touched

- `flake.nix` (mkClusterShell args, shellHook precedence)
- `clusters/k8s6/flake.nix`, `clusters/_scaffold/flake.nix`
- `tools/talos/scripts/{gen-config,build-image,render-tfvars}.sh`
- `tools/talos/scripts/{cluster-health,etcd-snapshot,installer-image,talos-upgrade,k8s-upgrade,config-diff}.sh` (new)
- `tools/Justfile`, `tools/Makefile`
- `README.md`, `tools/docs/INIT-CLUSTER.md`
- `clusters/k8s4/.ai/architecture.md` (out-of-scope note)

## Test (`make test-talos.inplace-upgrade-tooling`)

Offline. Fixture renders with pinned Kubernetes version and installer image,
the `.env`-vs-environment precedence proof through `render-tfvars.sh`,
argument validation, and the minor-skip/downgrade guards with a mocked
`talosctl` that records its calls (the log must contain no `upgrade`).
The structural suite runs under the root flake's talosctl (1.13.0 today), so
the contract assertion is only meaningful once that pin moves to 1.14; the
1.14.7 behaviour was verified by hand in a throwaway fixture.

## What the harness cannot verify

Everything that talks to a cluster: the health gate, the snapshot, the
upgrade itself. Those are exercised by the k8s4 roll (follow-up ops feature).

## Out of scope

- Bumping `clusters/k8s4/flake.nix` and rolling k8s4 (ops feature).
- Removing the `infra-up` dependency from `kubeconfig` / `talos-bootstrap`.
- Reconciling k8s4 repo/live drift: storage layout
  (`/var/local-path-provisioner` live vs `/var/mnt/...` in templates),
  `rotate-server-certificates`, OpenTofu state (cp on node `pve`, ejected
  ISO, boot order, wk0 disk 40G).
- Migrating the patch templates to the Talos 1.14 document layout.
