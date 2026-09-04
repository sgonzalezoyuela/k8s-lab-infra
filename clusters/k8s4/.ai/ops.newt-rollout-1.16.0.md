# Companion: ops.newt-rollout-1.16.0

## Why

`cluster.newt-upgrade-1.16.0` changes the git-tracked pins; nothing runs in
the cluster until the operator edits the gitignored `clusters/k8s4/.env`
and runs `just newt-install`. That roll uses `strategy: Recreate`, so the
Pangolin site goes dark for the duration of stop → image pull → auth →
connect. It is a scheduled operator action, not a side effect of a commit
— hence its own feature in the `ops` module.

## Baseline (captured 2026-09-04)

| Item | Value |
|---|---|
| Deployment image | `fosrl/newt:1.12.3` |
| Running pod | `newt-569dd68999-299l2` (Running, 1 restart 23d ago, age 26d, node wk0) |
| Stale pods | 3 × `Completed` (`newt-569dd68999-{vbwnd,ww8sk,zmlq5}`) from the same ReplicaSet — cosmetic leftovers |
| Pangolin server | `Server version: 1.21.1` (from pod logs) |
| Endpoint | `PANGOLIN_ENDPOINT=https://ingress.grex.com.ar` |
| Known benign ERROR | `Failed to save config: open /.config/newt-client/config.json: no such file or directory` |
| Symptom motivating the bump | recurring `Periodic ping failed (N consecutive failures) … i/o timeout` bursts |

## Preconditions

- `cluster.newt-upgrade-1.16.0` is implemented in the working tree
  (`tools/cluster/newt/image-tag.txt` reads `1.16.0`, `deployment.yaml.tpl`
  carries `DISABLE_SSH`).
- You are in `clusters/k8s4` inside `nix develop` (banner shows
  `KUBECONFIG=…/clusters/k8s4/_out/kubeconfig`).
- `just env-check` passes.
- Whoever depends on the Pangolin-published k8s4 resources can tolerate
  roughly one minute of downtime.

## Procedure

1. **Pins (gitignored, hand-edited, never committed)**
   - `clusters/k8s4/.env`: `NEWT_IMAGE_TAG=1.16.0`
   - `clusters/k8s6/.env`: `NEWT_IMAGE_TAG=1.16.0` — consistency only; newt is
     not installed on k8s6 (`NEWT_ID`/`NEWT_SECRET` are still `REPLACE-ME`).
   - `git status --porcelain` must not list any `.env`.
2. **Offline guard**: `cd ../../tools && nix develop --command make test-cluster.newt && cd -`
3. **Roll**: `just newt-install`
   - Expect NO `warn: .env NEWT_IMAGE_TAG=… differs from …image-tag.txt`
     (both are 1.16.0).
   - Expect `deployment.apps/newt configured` and `rollout status` to return
     within its 2-minute budget. First pull of `fosrl/newt:1.16.0` on wk0 is
     ~35 MB.
4. **Smoke**: `just newt-smoke` → exit 0.
5. **Log verification** (new pod):
   ```
   kubectl -n newt logs deploy/newt | grep -E "Newt version|Server version|Connecting to endpoint|CLIENTS WILL NOT WORK|auth daemon|ERROR|WARN"
   ```
   | Must see | Must NOT see | Benign |
   |---|---|---|
   | `Newt version 1.16.0` | `CLIENTS WILL NOT WORK ON THIS VERSION OF NEWT` (Pangolin < 1.13) | `Failed to save config: open /.config/newt-client/config.json` (read-only root) |
   | `Server version: 1.21.1` (or higher) | `Did not start on site auth daemon` (means `DISABLE_SSH` did not reach the pod) | `Warning: Failed to create config directory` (stdout, same root cause) |
   | `Connecting to endpoint: ingress.grex.com.ar` | `Failed to connect`, status `401` / `403` | `Error checking for updates` (GitHub egress; harmless) |
6. **Spec verification**:
   ```
   kubectl -n newt get deploy newt -o jsonpath='{.spec.template.spec.containers[0].image}{"\n"}{.spec.template.spec.containers[0].env}{"\n"}'
   ```
   → `fosrl/newt:1.16.0` and an env entry `DISABLE_SSH` = `true`.
7. **End-to-end**: open one Pangolin-published resource backed by k8s4 from
   outside the lab network. Name it in the Outcome section.
8. **Stability window**: after ≥ 10 minutes, `kubectl -n newt get pods`
   shows exactly one pod, `Running`, `RESTARTS 0`.
9. **Cosmetic cleanup**:
   `kubectl -n newt delete pod --field-selector=status.phase==Succeeded`
   removes the three stale `Completed` pods.

## Rollback

1. `clusters/k8s4/.env`: `NEWT_IMAGE_TAG=1.12.3`
2. `just newt-install` — `install.sh` prints the drift `warn:` (expected:
   `image-tag.txt` is 1.16.0); Recreate rolls back.
3. `just newt-smoke`.
4. If the rollback is permanent, revert the `cluster.newt-upgrade-1.16.0`
   commit and record the upstream issue in the Outcome section.

No persistent state exists on either side that a rollback needs to undo
(the pod is stateless; Pangolin keeps the site record keyed by `NEWT_ID`).

## What the harness can and cannot verify

`patagon_check` runs `npm test` (tools structural suite + k8s4 offline
smoke). It proves the repo is consistent; it cannot see the cluster.
Steps 3–9 are operator-observed. Record them below.

## Outcome

_(filled in by the operator during the roll)_

| Item | Value |
|---|---|
| Roll timestamp | |
| Observed outage (old pod's last log line → new pod's `Connecting to endpoint:`) | |
| End-to-end resource checked | |
| Unexpected log lines (not in the expected/benign tables) | |
| Rollback needed? | |
