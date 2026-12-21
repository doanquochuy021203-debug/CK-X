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

The `facilitator/package.json` has no test runner configured (`"test": "echo ... && exit 1"`). Tests use Jest but it is **not listed as a dependency** — install it before running:

```bash
cd facilitator && npm install --save-dev jest
npx jest                                        # all tests
npx jest tests/jumphostService.test.js          # single test file
npx jest -t "should update exam status"         # single test by name
```

Test files live in `facilitator/tests/` (flat, not mirroring `src/`). Mocks use `jest.mock()` at the top level.

## Asset Structure (critical for exam creation)

Exam assets live at `facilitator/assets/exams/<category>/<id>/`:
- `config.json` — required; must have `lab`, `workerNodes`, `answers` (relative path from `process.cwd()`), `questions` (filename relative to asset dir)
- `assessment.json` — questions array with `verification` steps, each referencing a `verificationScriptFile`
- `scripts/validation/` — verification scripts are executed on the **jumphost** at `/tmp/exam-assets/scripts/validation/<filename>`
- `assets.tar.gz` — downloaded by clients via `/api/v1/exams/:examId/assets`

`createExam` reads `config.json` synchronously via `fs.readFileSync(path.join(process.cwd(), examData.assetPath, 'config.json'))` — `assetPath` in the POST body must be relative to the working directory of the facilitator process (i.e., `facilitator/`).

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
