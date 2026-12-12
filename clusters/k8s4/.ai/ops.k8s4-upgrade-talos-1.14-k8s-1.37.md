# Companion: ops.k8s4-upgrade-talos-1.14-k8s-1.37

## Why

k8s4 has run Talos v1.13.0 / Kubernetes v1.36.0 since it was built. Talos
1.14 is the current stable line and the first that supports Kubernetes 1.37.
`talos.inplace-upgrade-tooling` added the recipes; this feature is the roll
itself, which is a scheduled operator action with user-visible outages.

## Targets (confirmed by the operator 2026-12-12)

| | From | To |
|---|---|---|
| Talos | v1.13.0 | v1.13.13, then v1.14.7 |
| Kubernetes | v1.36.0 | v1.37.4 |
| etcd (follows Talos) | 3.6.9 | 3.6.14, then 3.7.4 |
| Installed image | plain metal installer, no extensions | repo schematic `53513e54…` on `metal-installer` (qemu-guest-agent, iscsi-tools, util-linux-tools) |

Talos v1.14.7 rather than v1.14.8 because nixpkgs `aa994752…` ships
talosctl 1.14.7 and the repo keeps `talosVersion` equal to the talosctl
version. Kubernetes v1.37.4 is the latest 1.37 patch; Talos 1.14 supports
1.33 to 1.37 (its own default is 1.37.1).

## Baseline (captured 2026-12-12, before hop 1)

| Item | Value |
|---|---|
| Nodes | `cp` 10.4.0.1 (VM 100, Proxmox node `pve`), `wk0` 10.4.0.10 (VM 102, node `emcc`) |
| Health | all pods Running, no PodDisruptionBudgets, etcd single member 13 MB |
| Extensions | none on either node; `talos.platform=metal` |
| Repo vs live config | one diff on both nodes: live has `kubelet.extraArgs.rotate-server-certificates: "true"` |
| Storage | local-path PVs under `/var/local-path-provisioner` on wk0's OS disk (rayuela-prod 20Gi, rayuela-dev 5Gi, two retained odoo-prod 20Gi); `sdb` unused |
| Deprecated API use | only core `v1` Endpoints (not scheduled for removal) |
| Proxmox | both VMs boot disk-first with the ISO ejected; whole Proxmox cluster cold-booted 2026-12-10 and k8s4 came back unattended |

## Rules for this roll

- Only the recipes named below. Not `just infra-up`, `just talos-bootstrap`,
  `just kubeconfig`, `just cluster-up` (OpenTofu state is stale against
  Proxmox: cp recorded on `emcc`, ISO and boot order, wk0 disk 40G).
- Not `just talos-config` and no `apply-config`: the shared templates carry
  a storage layout (`/var/mnt/local-path-provisioner` + user volume) that
  k8s4 does not run, and lack `rotate-server-certificates`.
- After the roll only `*-smoke` recipes, no `*-install` (newt and
  local-path pins in `tools/` are ahead of what k8s4 runs).
- Control plane first, then wk0. Do not start the next node until the
  previous run ended with `cluster health gate passed`.
- If a run stops with an error, do not retry blindly; capture the output.

## Outage per reboot

| Node | Effect | Expected |
|---|---|---|
| cp | Kubernetes API down; LoadBalancer range unreachable where routed via `CP_IP` | a few minutes (hop 1 took about 2) |
| wk0 | every application pod down (local PVs pin them to wk0), newt tunnel down | a few minutes (hop 1 took about 2) |

## Procedure

All commands from `clusters/k8s4` inside `nix develop`.

### Step 1 — hop 1 to v1.13.13 (DONE 2026-12-12)

```bash
just cluster-health
just talos-upgrade "$CP_IP"  ghcr.io/siderolabs/installer:v1.13.13
just talos-upgrade "$WK0_IP" ghcr.io/siderolabs/installer:v1.13.13
```

### Step 2 — hop 2 to v1.14.7

Run from the shell that still has talosctl 1.13.0 (do NOT bump the flake
first). Needs no space on the workstation.

Before starting:

1. Copy the newest file in `_out/etcd-snapshots/` off the workstation.
2. Recommended: Proxmox snapshots of both VMs. This hop moves etcd from 3.6
   to 3.7, so `talosctl rollback` is not a rollback for the control plane.
   ```
   # on node pve:   qm snapshot 100 pre-talos-1-14
   # on node emcc:  qm snapshot 102 pre-talos-1-14
   ```

```bash
just cluster-health
IMG="$(just talos-installer-image v1.14.7)"
echo "$IMG"   # factory.talos.dev/metal-installer/53513e54bb39202f35694412577a6bc53d484744d35a126e5d42ef34785c0d83:v1.14.7

just talos-upgrade "$CP_IP"  "$IMG"
just talos-upgrade "$WK0_IP" "$IMG"
```

Expect after each run: `<ip> reports Talos v1.14.7`, an extensions table
with `schematic`, `qemu-guest-agent`, `iscsi-tools`, `util-linux-tools`, and
`cluster health gate passed`. After the control plane, the etcd line shows
protocol 3.7.x.

The talosctl client is 1.13.0 talking to 1.14 nodes for the post-checks.
If a post-check prints a client/server compatibility error while
`kubectl get nodes -o wide` shows the node Ready on `Talos (v1.14.7)`, the
upgrade itself succeeded; note it in Outcome and continue.

Verify the platform did not change:

```bash
talosctl -n "$CP_IP"  read /proc/cmdline | tr ' ' '\n' | grep talos.platform   # talos.platform=metal
talosctl -n "$WK0_IP" read /proc/cmdline | tr ' ' '\n' | grep talos.platform
```

### Step 3 — bump the cluster flake (repo change, no cluster impact)

Precondition: several GB free on the workstation (the new nixpkgs revision
brings a new toolchain closure; the disk had 1.2G free on 2026-12-12).

`clusters/k8s4/flake.nix`:

```nix
inputs.nixpkgs.url = "github:NixOS/nixpkgs/aa994752b26810444f71141fd14eb427c0748824";
...
talosVersion = "v1.14.7";
kubernetesVersion = "1.37.4";
talosInstallerImage = "factory.talos.dev/metal-installer/53513e54bb39202f35694412577a6bc53d484744d35a126e5d42ef34785c0d83:v1.14.7";
```

`talosConfigContract` stays unset (default `v1.13.0`): the nodes keep the
v1alpha1 layout they were created with.

```bash
exit                                    # leave the old shell
sed -i '/^TALOS_VERSION=/d' .env        # gitignored; the flake owns the pin now
nix flake lock                          # rewrites flake.lock for the new nixpkgs
nix develop                             # banner: talos v1.14.7, talosctl-1.14.7, no warn: lines
talosctl version --short                # client v1.14.7, both servers v1.14.7
just cluster-health
```

### Step 4 — Kubernetes to v1.37.4

```bash
just k8s-upgrade-plan 1.37.4            # dry run; read the resource warnings
just k8s-upgrade 1.37.4                 # type 1.37.4 when prompted
kubectl get nodes -o wide               # v1.37.4 on both
kubectl version
```

No node reboots. Control-plane static pods restart one component at a time
(short API blips), then each kubelet restarts; pods keep running.
`upgrade-k8s` also re-applies the Talos-managed manifests (kube-proxy,
CoreDNS, flannel) at the versions Talos 1.14.7 ships.

### Step 5 — verify

```bash
just cluster-health
kubectl get csr | grep -i pending || true      # kubelet serving certs: expect none pending
kubectl get pv
for n in "$CP_IP" "$WK0_IP"; do
  talosctl -n "$n" get mc v1alpha1 -o jsonpath='{.spec}' \
    | yq -N 'select(.machine != null) | {"extraArgs": .machine.kubelet.extraArgs, "mounts": [.machine.kubelet.extraMounts[].destination]}'
done                                            # rotate-server-certificates + /var/local-path-provisioner on both

just metallb-smoke
just cert-manager-smoke
just ingress-smoke
just metrics-smoke
just local-path-smoke
just sealed-secrets-smoke
just newt-smoke
```

Then open one Pangolin-published k8s4 resource from outside the lab.

## Rollback

| Situation | Action |
|---|---|
| New Talos image fails to boot | Talos falls back to the previous image by itself; `talos-upgrade` then reports the old version. Read `talosctl -n <ip> dmesg` before retrying. |
| wk0 on v1.14.7 misbehaves | `talosctl rollback -n 10.4.0.10` returns it to v1.13.13. |
| cp on v1.14.7 misbehaves | Restore the Proxmox snapshot of VM 100, or rebuild etcd from the pre-hop snapshot (`talosctl bootstrap --recover-from=<file>` on a wiped control plane). Not `talosctl rollback`. |
| Kubernetes 1.37.4 misbehaves | `talosctl upgrade-k8s` does not downgrade a minor. Restore from the etcd/VM snapshot taken before step 4. |
| Flake bump breaks the shell | `git checkout clusters/k8s4/flake.nix clusters/k8s4/flake.lock`; the cluster is unaffected. |

## What the harness can and cannot verify

`patagon_check` runs `npm test` (tools structural suite + k8s4 offline
smoke). It proves the repo is consistent after the flake bump; it cannot
see the cluster. Everything else is operator-observed and recorded below.

## Follow-ups (not part of this feature)

- Codify `rotate-server-certificates` and kubelet-serving-cert-approver in
  the repo; decide k8s4's storage layout; then make `just talos-config-diff`
  come back empty and refresh the Proxmox snippets.
- Reconcile OpenTofu state with Proxmox (cp on `pve`, ISO, boot order, wk0
  disk 40G).
- Add-on charts (cert-manager v1.16.2 is old); `ops.newt-rollout-1.16.0`.
- Talos 1.15 once it is GA; 1.14 leaves community support at that point.

## Outcome

| Step | When (UTC) | Result | Observed outage / notes |
|---|---|---|---|
| Baseline health gate | 2026-12-12 ~15:00 | passed: both nodes v1.13.0, Ready, etcd 3.6.9, no non-running pods | manual snapshot `etcd-k8s4-20261212T150055Z.db` |
| Hop 1 cp -> v1.13.13 | 2026-12-12 ~15:02 | done | pre-upgrade snapshot `…T150215Z.db` |
| Hop 1 wk0 -> v1.13.13 | 2026-12-12 ~15:04 | done; `kubectl get nodes -o wide` shows `Talos (v1.13.13)`, kernel 6.18.65, containerd 2.2.10, Kubernetes v1.36.0 on both | pre-upgrade snapshot `…T150438Z.db`; outage per node not recorded |
| Hop 2 cp -> v1.14.7 | 2026-12-12 ~15:09 | done | pre-upgrade snapshot `…T150940Z.db` |
| Hop 2 wk0 -> v1.14.7 | 2026-12-12 ~15:11 | done; `kubectl get nodes -o wide` shows `Talos (v1.14.7)`, containerd 2.3.7, Kubernetes v1.36.0 on both; `talos.platform=metal` on both | pre-upgrade snapshot `…T151123Z.db`; extensions table and etcd protocol not captured yet; outage per node not recorded |
| Flake bump | 2026-12-12 | `flake.nix` + `flake.lock` edited (nixpkgs `aa994752…`, talosVersion v1.14.7, kubernetesVersion 1.37.4, talosInstallerImage); new shell builds with talosctl 1.14.7 / kubectl 1.37.3; offline cluster smoke passes | uncommitted; `.env` still carries `TALOS_VERSION=v1.13.0` (shell warns, flake wins) until the operator removes it |
| Kubernetes -> v1.37.4 | 2026-12-12 | dry run clean (compatible, no removed flags or API versions); applied; `kubectl version` server v1.37.4; kube-system pods all Running (flannel v0.28.11 with nftables, CoreDNS v1.14.7, kube-proxy); `flannel-vxlan-offload/smoke.sh` OK (Metrics API Available); `just cluster-health` passed with etcd protocol 3.7.4, no non-running pods | kube-controller-manager and kube-scheduler each restarted once when the apiserver was replaced (expected); kubelet versions per node (`kubectl get nodes`) not captured yet |
| Post-upgrade checks | 2026-12-12 | `kubectl get nodes -o wide`: v1.37.4 / `Talos (v1.14.7)` / containerd 2.3.7 on both; `talosctl get extensions`: qemu-guest-agent 11.1.1, iscsi-tools v0.2.0, util-linux-tools 2.42.2 and schematic `53513e54…` on both; PVs unchanged (rayuela-dev and rayuela-prod Bound, the two retained odoo-prod volumes Released as before); no pending CSRs | live machine config confirmed on both nodes afterwards: `rotate-server-certificates: "true"` and the `/var/local-path-provisioner` kubelet mount are intact; `TALOS_VERSION` removed from `.env` |
| Smokes + end-to-end resource | 2026-12-12 | metallb, cert-manager, ingress-nginx, metrics-server, local-path-provisioner, sealed-secrets and newt smokes all OK | local-path smoke prints a PodSecurity `restricted` warning for its probe pod (warn-level only; pod ran). Operator reached a Pangolin-published k8s4 resource after the roll (resource not named) |
| Unexpected output | — | none | the dry run pre-pulls images onto the nodes (wording in the tooling corrected); per-node outage durations were not measured |
| Rollback needed? | — | no | Proxmox snapshots (if taken) and the pre-1.37 etcd snapshots in `_out/etcd-snapshots/` can be removed |
