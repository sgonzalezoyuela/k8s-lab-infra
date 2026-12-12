# a3c-lab

Monorepo for one or more Talos-on-Proxmox Kubernetes clusters.

The repo is split into:

- `tools/` — shared library: scripts, OpenTofu module, Justfile, Makefile,
  patches, schematic, and operator docs. Version-agnostic. Same code drives
  every cluster.
- `clusters/<name>/` — one workspace per cluster. Owns its `.env`, generated
  artifacts (`_out/`), secrets, `.ai/` (patagon backlog), OpenTofu state, and
  a `flake.nix` that **pins this cluster's Talos version** by pinning
  `nixpkgs` to a revision that ships the matching `talosctl`.
- `clusters/_scaffold/` — template copied by `just new-cluster <name>` to
  spin up cluster #N.

## Workflow (existing cluster)

```bash
cd clusters/k8s4
nix develop                  # banner shows: cluster k8s4 (talos v1.13.0)
just env-check
just talos-image             # build/upload Talos NoCloud ISO
just talos-config            # render per-node Talos machine configs
just snippets-cmd            # prints the scp command for the snippets
# (run the printed scp lines once, manually)
just infra-up                # tofu apply, creates VMs against this cluster's state
just talos-bootstrap
just kubeconfig
kubectl get nodes

# Phase 2 (opt-in): each step below is independent of `just cluster-up`.
# MetalLB comes first (everything else benefits from working LoadBalancer IPs).
just metallb-install
just metallb-smoke
# Add the host route once so your workstation can reach LB IPs:
#   sudo ip route add ${METALLB_RANGE} via ${CP_IP}

# Then cert-manager with the atricore-ca ClusterIssuer.
# Requires secrets/ca.crt + secrets/ca.key.
just cert-manager-install
just cert-manager-smoke

# newt (Pangolin tunnel client) — independent of metallb/cert-manager and
# NOT part of `just cluster-up`. Before running, edit .env to replace
# NEWT_ID=REPLACE-ME-FROM-PANGOLIN-UI and NEWT_SECRET=REPLACE-ME-FROM-PANGOLIN-UI
# with the real values shown in your Pangolin site UI; install.sh refuses
# placeholders.
just newt-install
just newt-smoke

# ingress-nginx — depends on cert-manager (for the wildcard default cert)
# AND MetalLB (for the pinned LoadBalancer IP). NOT part of `just cluster-up`.
# Before running, ensure INGRESS_LB_IP is inside METALLB_RANGE and free.
# Point your DNS A/AAAA records (e.g. app.k8s4.lab.atricore.io) at INGRESS_LB_IP,
# and reach the LB IP from your workstation via the host route above.
just ingress-install     # ingress controller (depends on cert-manager + metallb)
just ingress-smoke

# metrics-server — cluster CPU/memory metrics for `kubectl top` and HPA.
# Independent of all other Phase-2 services and NOT part of `just cluster-up`.
just metrics-install     # cluster metrics (kubectl top, HPA); independent of other phase-2 services
just metrics-smoke

# local-path-provisioner — node-local dynamic storage with /var-backed PVs,
# installed as the cluster's default StorageClass. Requires a fresh Talos
# config (the kubelet extraMount lives in tools/talos/patches/*); existing
# clusters need a rebuild to pick it up. Independent of all other Phase-2
# services and NOT part of `just cluster-up`.
just local-path-install  # rancher/local-path-provisioner; default StorageClass
just local-path-smoke

# sealed-secrets — bitnami/sealed-secrets controller; turns Git into the
# source of truth for Kubernetes Secrets by sealing them under an in-cluster
# private key (commit the sealed YAML, the controller unseals on apply).
# Independent of all other Phase-2 services and NOT part of `just cluster-up`.
just sealed-secrets-install
just sealed-secrets-smoke
```

The cluster's `nix develop` shell exports:

- `TOOLS_DIR=<repo>/tools` (every script and recipe finds its assets here)
- `JUST_JUSTFILE=$TOOLS_DIR/Justfile` (`just` works from inside the cluster)
- `TALOS_VERSION` (from the flake's `talosVersion`; matches the talosctl in
  `$PATH`), plus `KUBERNETES_VERSION`, `TALOS_CONFIG_CONTRACT` and
  `TALOS_INSTALLER_IMAGE` when the flake pins them
- `KUBECONFIG`, `TALOSCONFIG` (point at this cluster's `_out/`)
- `make` aliased to `make -f $TOOLS_DIR/Makefile` for structural tests

### App-project shell access

From an application project outside this repo, use the repository-provided
command to enter the k8s4 tool environment without moving your prompt out of
the app directory:

```bash
cd /wa/my-app
cluster-shell k8s4
pwd                    # still /wa/my-app
kubectl get nodes      # uses clusters/k8s4/_out/kubeconfig
```

If `tools/scripts/` is not on your `PATH`, call it directly or add your own
shell alias/wrapper. A short cluster alias is optional:

```bash
alias ka3c4='cluster-shell k8s4'
```

Cluster maintenance recipes still require deliberately working from the cluster
directory so `just` runs the cluster tools Justfile against cluster-local files:

```bash
cd clusters/k8s4
nix develop
just env-check
```

## Workflow (new cluster)

```bash
cd clusters/k8s4         # any cluster will do, since `just` is shared
just new-cluster k8s5    # scaffolds clusters/k8s5/
cd ../k8s5
$EDITOR flake.nix        # bump nixpkgs rev + talosVersion if needed
$EDITOR .env             # cluster-specific values
nix develop
just init-config         # prompts for PROXMOX_API_TOKEN_SECRET
just env-check
just cluster-up
```

Each cluster's `nix develop` shell will use the talosctl version that its own
`flake.nix` nixpkgs pin ships. Two clusters can therefore run different Talos
versions in parallel without interfering.

## Upgrading Talos and Kubernetes

Version pins live in `clusters/<name>/flake.nix` (tracked in git), not in
`.env`: the nixpkgs revision (which `talosctl` you get), `talosVersion`, and
optionally `kubernetesVersion`, `talosConfigContract`, `talosInstallerImage`.
A `TALOS_VERSION` left in `.env` is ignored with a warning.

### Live cluster (in place)

A running cluster is upgraded through the Talos API, one node at a time.
Nothing is rebuilt: no ISO, no snippets, no OpenTofu.

```bash
cd clusters/<name> && nix develop
just cluster-health                       # read-only gate
just etcd-snapshot                        # _out/etcd-snapshots/, copy it elsewhere

# Talos: control plane first, then the worker. One minor at a time, and
# through the latest patch of the current minor first.
just talos-upgrade "$CP_IP"  <installer-image>
just talos-upgrade "$WK0_IP" <installer-image>

# Kubernetes: only after Talos supports the target minor.
just k8s-upgrade-plan <version>           # dry run
just k8s-upgrade <version>
```

`<installer-image>` is `ghcr.io/siderolabs/installer:vX.Y.Z` up to Talos
1.13 and `$(just talos-installer-image vX.Y.Z)` (Image Factory, this
cluster's schematic) from 1.14 on. The full runbook, including rollback and
when to bump the flake, is in `tools/docs/INIT-CLUSTER.md` under "Upgrading
Talos and Kubernetes in place".

Do not run `just infra-up`, `just talos-bootstrap`, `just kubeconfig` or
`just cluster-up` to upgrade a live cluster: they apply OpenTofu with
`-auto-approve` and re-render machine configs from the current templates.

### Before first bootstrap

For a cluster that has no VMs yet, edit the pins in
`clusters/<name>/flake.nix`, run `nix flake update --flake clusters/<name>`,
re-enter `nix develop`, and follow the normal `just cluster-up` flow.

## Documentation

- `tools/docs/INIT-CLUSTER.md` — full operator guide (Proxmox prerequisites,
  ACL setup, snippet upload, troubleshooting, file map).
- Per-cluster patagon backlogs live under `clusters/<name>/.ai/`.
- The tooling backlog (refactors of `tools/` itself) lives at the repo root
  in `tools/.ai/`.

## Repo layout

```
a3c-lab/
├── flake.nix                 # exports lib.<system>.mkClusterShell
├── tools/                    # reusable library
│   ├── Justfile
│   ├── Makefile              # structural tests; run from `cd tools && nix develop`
│   ├── package.json
│   ├── .env.example
│   ├── infra/                # OpenTofu MODULE (no state)
│   ├── talos/{schematic.yaml,patches/,scripts/}
│   ├── docs/INIT-CLUSTER.md
│   └── scripts/{cluster-shell,cluster-shell.sh,new-cluster.sh}
└── clusters/
    ├── _scaffold/            # template for new clusters
    └── k8s4/
        ├── flake.nix         # pins nixpkgs → talosctl, declares clusterName/talosVersion
        ├── .env              # gitignored
        ├── _out/             # gitignored: PKI, kubeconfig, …
        ├── secrets/          # gitignored except README.md
        ├── .ai/              # patagon backlog for THIS cluster
        ├── Makefile          # `make smoke`
        └── infra/            # local state + thin wrapper module
```
