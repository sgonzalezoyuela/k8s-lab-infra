# Companion: cluster.newt-upgrade-1.16.0

## Why

`fosrl/newt` has been pinned at `1.12.3` since the recipe landed (May 2026);
upstream is at `1.16.0` (19 Aug 2026) — four minor releases behind. Beyond
staying current, two things in this cluster argue for the bump now:

- k8s4's newt pod logs show recurring `Periodic ping failed … failed to read
  ICMP packet: i/o timeout` bursts (Aug 11, Aug 29–31, Sep 1, Sep 4). The
  1.12.4 (data-plane reconnect), 1.14.0 (dead/half-open control websocket
  detection via read deadline + protocol ping) and 1.16.0 (preserve pending
  WireGuard registration chain) fixes target exactly that failure mode.
- 1.13.0 shipped dependency security updates.

This feature is **repo-side only**: pins, one hardening env var, the
structural test, and docs. The live roll on k8s4 is
`ops.newt-rollout-1.16.0`, kept separate because it is a brief-outage
operation driven by a gitignored `.env`, not a commit.

## Compatibility verification (1.16.0 source, tag `0e415f0`)

Read before deciding anything. Each row is something the current hardened
pod spec depends on.

| Concern | 1.16.0 finding | Consequence |
|---|---|---|
| Smoke canary `Connecting to endpoint:` | `newt/connect.go` → `logger.Info("Connecting to endpoint: %s", host)` still emitted after `newt/wg/connect` | `smoke.sh` probe unchanged |
| Minimum Pangolin server | `newt/handlers.go` OnConnect logs `CLIENTS WILL NOT WORK … UPDATE THE SERVER TO 1.13 OR HIGHER OR DOWNGRADE NEWT` when the token response carries no server version | k8s4 pod logs show `Server version: 1.21.1` → OK. Must-not-see line after the roll |
| Env var contract | `config.go` layer 2 still reads `PANGOLIN_ENDPOINT`, `NEWT_ID`, `NEWT_SECRET`, `LOG_LEVEL` (and `DISABLE_SSH`, parsed as `== "true"`) | `secret.yaml.tpl` / `deployment.yaml.tpl` env names unchanged |
| Non-root (uid 65532) + `readOnlyRootFilesystem` | `config.go resolveConfigFilePath` → `MkdirAll $HOME/.config/newt-client` (HOME unset → `/.config`) prints a `Warning:` to stdout; `websocket/config.go saveConfig` → `WriteFile` fails → `logger.Error("Failed to save config …")`. Both non-fatal; the `Failed to save config` ERROR is already in today's 1.12.3 logs | No `emptyDir` needed; noise is benign (see decisions) |
| SSH auth daemon / native SSH (on by default since 1.13) | `newt/newt.go Init` → `startAuthDaemon` → `newt/authdaemon.go` returns an error when `Geteuid() != 0` → `logger.Warn("Did not start on site auth daemon")`. Non-fatal. With `DisableSSH` the call is skipped entirely | Set `DISABLE_SSH=true` to make intent explicit and silence the WARN |
| Auto-update (since 1.13) | `Dockerfile` sets `ENV NEWT_SYSTEM_SUBSTRATE="CONTAINER"`; `updates.CheckAndSelfUpdate` returns `ErrAutoUpdateUnsupportedInOfficialContainer` (Debug). Startup `updates.CheckForUpdate` still does one HTTPS GET to GitHub and logs `Error checking for updates` if egress blocks it | Nothing to do; the pin stays authoritative |
| Fallback self-signed cert (new in 1.16.0) | `netstack2/http_handler.go generateSelfSignedCert` is in-memory (`sync.Once`), never written to disk | Works under read-only root |
| Container image | `Dockerfile` identical between 1.12.3 and 1.16.0 (alpine 3.23, `EXPOSE 2112`, no `USER` directive — we keep `runAsUser: 65532`); `entrypoint.sh` is a trivial `exec "$@"` wrapper | No securityContext change |
| Data path | netstack (userspace) remains the default; `--native-main` / `USE_NATIVE_MAIN_INTERFACE` (1.14) is opt-in and would need `NET_ADMIN` + `/dev/net/tun` | Restricted PSA still correct |
| Tag format | Only `1.16.x` release is `1.16.0`; Docker Hub tag is bare semver | `image-tag.txt` guard `^[0-9]+\.[0-9]+\.[0-9]+$` satisfied; `1.16` or `v1.16.0` would fail `test-cluster.newt` |

## Decisions (locked-in)

| Decision | Value | Rationale |
|---|---|---|
| Target tag | `1.16.0` | Latest stable; only 1.16.x published; passes the bare-semver structural guard. |
| `DISABLE_SSH` | `"true"` in `deployment.yaml.tpl` `env` | newt >= 1.13 tries to start an on-site SSH auth daemon by default; it needs root, which this pod never has. Making it explicit documents that the pod is a tunnel client only and removes a misleading startup WARN. Zero effect on tunneling. If a Pangolin SSH browser gateway for this site is ever wanted, it needs root and a different pod shape → its own feature. |
| `emptyDir` for `/tmp` / `HOME` | **No** | Nothing in 1.16.0 needs a writable FS for correct operation. Giving it one would make newt persist `NEWT_ID`/`NEWT_SECRET` to `config.json` (mode 0644) inside the pod for no benefit. Stateless stays stateless; the `Failed to save config` line is documented as benign. |
| Strategy / replicas / PSA / securityContext | Unchanged (`Recreate`, 1, `restricted`, non-root, RO root, drop ALL) | Verified compatible above. |
| Smoke probe | Unchanged literal | Re-verified in source; only the comment is updated. |
| Where the pin lives | Same three places: `tools/cluster/newt/image-tag.txt`, `tools/.env.example`, each `clusters/<name>/.env` | `.env` wins; `install.sh` warns on drift. Only the first two are git-tracked and belong to this feature. |

## Files touched

```
tools/cluster/newt/image-tag.txt         1.12.3 → 1.16.0 (single line, no whitespace)
tools/.env.example                       NEWT_IMAGE_TAG=1.16.0 (comment block unchanged)
tools/cluster/newt/deployment.yaml.tpl   + env DISABLE_SSH="true" (with rationale comment), right after LOG_LEVEL
tools/cluster/newt/smoke.sh              comment: probe re-verified in 1.16.0 (newt/connect.go); literal unchanged
tools/Makefile                           test-cluster.newt: + DISABLE_SSH assertion (see below)
tools/docs/INIT-CLUSTER.md               NEWT_IMAGE_TAG row example → 1.16.0
                                         security-model / template description: mention DISABLE_SSH=true
                                         + "### Upgrading newt" directly after "### Rotation"
clusters/k8s4/.ai/cluster.newt-pangolin-client.md
                                         1.12.3 / "1.12.x" references reworded to the current pin
                                         + one-line note: bumped to 1.16.0 by this feature, verified against Pangolin 1.21.1
```

Not touched: `README.md` (no version reference), `namespace.yaml`,
`secret.yaml.tpl`, `install.sh`, `uninstall.sh`, `clusters/*/.env`
(gitignored — rollout feature).

## Structural test addition

Same style as the neighbouring `drop: ALL` check in `test-cluster.newt`:

```make
grep -A1 -E "name:[[:space:]]*DISABLE_SSH" "$$ASSETS/deployment.yaml.tpl" | grep -qE 'value:[[:space:]]*"true"' \
  || { echo "    [FAIL] deployment.yaml.tpl missing env DISABLE_SSH=\"true\" (newt >=1.13 auth daemon must stay off; pod is non-root)" >&2 ; exit 1 ; } ; \
```

TDD: add the assertion first, watch `make test-cluster.newt` fail, then
edit the template.

## "Upgrading newt" doc outline (INIT-CLUSTER.md)

1. Check the upstream release notes and, for anything touching the pod
   contract, the source: the `Connecting to endpoint:` probe, env var
   names, root / writable-FS requirements.
2. Bump the three pin locations; `.env` per cluster is hand-edited
   (gitignored).
3. Offline: `cd tools && nix develop --command make test-cluster.newt`.
4. Roll: `just newt-install` (Recreate → brief tunnel outage while the old
   pod stops, the node pulls the new image, and the new pod
   re-authenticates), then `just newt-smoke`.
5. Verify logs: expect `Newt version <tag>`, `Server version: <x.y.z>`,
   `Connecting to endpoint:`; must NOT see `CLIENTS WILL NOT WORK`
   (Pangolin server < 1.13 with newt >= 1.13). Benign:
   `Failed to save config: open /.config/newt-client/config.json`
   (read-only root, by design).
6. Rollback: set the previous tag in `.env`, `just newt-install`, smoke.
   `install.sh` will `warn:` about drift vs `image-tag.txt` — expected
   during a rollback.

## Risks and mitigations

| Risk | Mitigation |
|---|---|
| A 1.13–1.16 behaviour not covered above breaks the pod | Smoke is the canary; rollback is one `.env` edit + `just newt-install` (no persistent state). |
| Pangolin server later downgraded / replaced by < 1.13 | `CLIENTS WILL NOT WORK` WARN documented as must-not-see; the tunnel itself still comes up (clients feature only). |
| Structural test on `DISABLE_SSH` bites a future template refactor | Assertion is grep-simple and states its reason in the `[FAIL]` message. |
| Someone edits only `image-tag.txt` or only `.env.example` | `test-cluster.newt` checks both are bare semver (not equality); `install.sh` warns at roll time. Same trade-off as every other component pin here. |

## Out of scope

- The live rollout on k8s4 / the `.env` edits → `ops.newt-rollout-1.16.0`.
- Enabling the Prometheus exporter (`NEWT_METRICS_PROMETHEUS_ENABLED`) or a
  `Service` for `:2112`.
- SSH browser gateway / native SSH / `--native-main` (all need root or
  `NET_ADMIN`; contradict the restricted-PSA design).
- Pangolin server upgrades (not in this repo).
- `clusters/_scaffold/.env.example` lacking the four `NEWT_*` keys —
  pre-existing drift unrelated to the bump; separate hygiene item.
