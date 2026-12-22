# AGENTS.md

This file provides guidance to agents when working with code in this repository.

## Project Overview

CK-X Simulator — a Kubernetes certification (CKA/CKAD/CKS) practice environment. Two Node.js services plus Docker infrastructure:

- **`app/`** — Express + Socket.IO web app; proxies VNC and SSH terminal to browser
- **`facilitator/`** — Express API; manages exam lifecycle via Redis and SSH commands to `jumphost`
- Infrastructure: Docker Compose services (`remote-desktop`, `jumphost`, `k8s-api-server`, `remote-terminal`, `redis`, `nginx`)

## Commands

All commands must be run from their respective subdirectory — there is no root-level package.json.

```bash
# facilitator
cd facilitator && npm start          # production
cd facilitator && npm run dev        # nodemon watch

# app
cd app && npm start
cd app && npm run dev
```

### Tests (facilitator only)

Jest 29.7.0 is in `facilitator/devDependencies` and `npm test` runs it:

```bash
cd facilitator && npm install
npm test                                        # all tests (same as npx jest)
npx jest tests/jumphostService.test.js          # single test file
npx jest -t "should update exam status"         # single test by name
```

Test files live in `facilitator/tests/` (flat, not mirroring `src/`). Mocks use `jest.mock()` at the top level. Jest prints a "worker process has failed to exit gracefully" warning after the run; the suites still pass.

## Asset Structure (critical for exam creation)

Exam assets live at `facilitator/assets/exams/<category>/<id>/`:
- `config.json` — required; must have `lab`, `workerNodes`, `answers` (relative path from `process.cwd()`), `questions` (filename relative to asset dir)
- `assessment.json` — questions array with `verification` steps, each referencing a `verificationScriptFile`
- `scripts/validation/` — verification scripts are executed on the **jumphost** at `/tmp/exam-assets/scripts/validation/<filename>`
- `assets.tar.gz` — downloaded by clients via `/api/v1/exams/:examId/assets`

`createExam` reads `config.json` synchronously via `fs.readFileSync(path.join(process.cwd(), examData.assetPath, 'config.json'))` — `assetPath` in the POST body must be relative to the working directory of the facilitator process (i.e., `facilitator/`).

## Cluster Engines (k3d and KIND)

Each lab picks its engine in `config.json`; labs without `engine` use k3d, so older labs are unchanged.

- **k3d** (default): one k3s cluster `cluster` with `workerNodes` agents, created by `kind-cluster/scripts/env-setup`. No SSH into nodes, no kubelet/systemd, no etcd (k3s uses SQLite).
- **KIND** (`"engine": "kind"` plus a `clusters` array): kubeadm clusters created in parallel by `kind-cluster/scripts/env-setup-kind` inside `k8s-api-server` (container `kind-cluster`). Nodes default to `kindest/node:v1.37.0`; `version: "v1.36.4"` is also supported, with `upgradeTarget: "v1.37.0"` placing offline kubeadm, kubelet and kubectl in `/opt/k8s-v1.37.0/`. `controlPlanes: 3` creates an HA control plane. `etcdctl` and `etcdutl` are installed on every control-plane node, named `cka-*-control-plane`, including numbered nodes. Calico v3.33.1 and addons are vendored in `kind-cluster/addons/` (see its README). Flow: facilitator `validateExamConfig` -> `prepare-exam-env <n> <examId> kind <clustersB64>` on the jumphost -> `env-setup-kind <clustersB64>`.
- KIND kubeconfigs are written to the shared `kube-config` volume: `/home/candidate/.kube/<cluster>.kubeconfig` per cluster and the merged `/home/candidate/.kube/kubeconfig` (context name = cluster name, current context = first cluster).
- `env-cleanup` deletes k3d and every kind cluster; it keeps the pinned `kindest/node` image, the registry mirrors and their cache.
- Schema, naming rules and script conventions for KIND labs: `docs/how-to-add-new-labs.md` ("KIND multi-cluster labs").

### `ckx-node` (jumphost helper, KIND only)

Jumphost node SSH aliases match `cka-*-control-plane*`, including HA nodes such as `cka-c3-control-plane2`.

`ckx-node <node> ...` runs a command inside a KIND node container (`ssh k8s-api-server docker exec -i <node> bash -l`), keeps the exit code and rejects invalid node names. Three modes:

- one argument: the string is passed to the node's shell as is (`;`, `|`, `&&`, `$VAR` work): `ckx-node cka-c2-worker 'systemctl is-active kubelet && echo ok'`
- two or more arguments: each argument is kept exactly (`printf %q`), like `docker exec` argv: `ckx-node cka-c2-worker systemctl is-enabled kubelet`
- no command: stdin is the script: `ckx-node cka-c2-control-plane < script.sh` or a heredoc

Use `ckx-node` in setup and validation scripts. `ssh <cluster>` and `ssh <node>` aliases in the jumphost `~/.ssh/config` set `RemoteCommand`, so they are interactive only (`ssh cka-c1 <cmd>` is refused).

## Designing CKA Labs

Before designing or reviewing a CKA lab, read `docs/cka-exam-blueprint.md`: real exam format, the five domains with official weights, competency IDs (`TS-1`, `CA-3`, ...) to put first in each question's `concepts`, points-per-domain ranges, fault-injection rules and the coverage of existing CKA labs (update that coverage section when a CKA lab changes).

## Verifying a Lab

A lab is done only after a live run through the facilitator API (`POST /api/v1/exams`, `/evaluate`, `/terminate`), not just static checks:

1. Per question: every verification step FAILs before solving, still FAILs after re-running its setup script (idempotency), and PASSes after following `answers.md`.
2. Whole exam: untouched exam grades 0/100, fully solved exam grades 100/100.
3. Terminate and confirm no k3d/kind cluster is left (`docker exec kind-cluster kind get clusters`).

Before starting a KIND lab on Windows, check free commit memory (`Get-CimInstance Win32_OperatingSystem`, `FreeVirtualMemory`) and keep at least 12 GB free; see `docs/development-setup.md` for memory and warm-up figures. If Docker's VM dies, stop and report instead of retrying.

The harness used for these runs lives in `.spike/integration/` (`harness/api.sh`, `qflow.sh`, per-exam `solve-q*.sh`). It is internal: do not commit `.spike/`, `.agents/` or `.bob/`.

## Code Style & Patterns

**Services always return a result object, never throw to callers:**
```js
return { success: true, data: { ... } }
return { success: false, error: 'Short label', message: 'Detail' }
```
Controllers map `result.error` string values to HTTP status codes manually (e.g. `'Not Found'` → 404, `'Exam already exists'` → 409).

**Async operations are fire-and-forget:** `setupExamEnvironment` and `evaluateExam` are kicked off without `await` in controllers; status is polled via Redis.

**Logging:** Always use `logger` from `facilitator/src/utils/logger.js` (Winston). Never use `console.log` except the one leftover debug line in `jumphostService.js`.

**Redis TTL bug:** All `setEx` calls pass `ttl = 3600000` (milliseconds) but `setEx` expects seconds — effective TTL is ~1000 hours. Do not "fix" this without understanding downstream impact.

**Route typo:** Assessment routes are mounted at `/api/v1/assements` (missing 's') — do not correct without updating clients.

**Verification scripts** run on jumphost with `KUBECONFIG=/home/candidate/.kube/kubeconfig` prepended; pass/fail determined solely by `exitCode === 0`.

**MetricService** is a singleton class instance exported from `facilitator/src/services/metricService.js`. Set `TRACK_METRICS=false` env var to disable telemetry in development.

## Environment Variables

| Variable | Default | Notes |
|---|---|---|
| `SSH_HOST` | `jumphost` (facilitator) / `remote-terminal` (app) | Different defaults per service |
| `VNC_PASSWORD` | `bakku-the-wizard` | Hardcoded fallback in `app/server.js` |
| `REDIS_HOST` | `localhost` | `redis` in docker-compose |
| `TRACK_METRICS` | `true` | Set `false` to suppress external telemetry |
| `NODE_ENV` | `development` | `prod` in docker-compose (not `production`) |

## Docker / Deployment

```bash
docker compose up --build   # full stack on port 30080
```

Only nginx is exposed externally (port 30080). All other services communicate over the internal `ckx-network` bridge. The `kube-config` volume is shared between `jumphost` and `k8s-api-server`.
