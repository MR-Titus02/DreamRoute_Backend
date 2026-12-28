# Development recovery roadmap

This plan avoids a rewrite. First establish a trustworthy schema and safe baseline, then repair access control and core contracts before adding product features.

## Stage 1: Understand and stabilize

| Priority | Task | Why / relevant files | Dependencies | Acceptance criteria | Safe verification |
|---|---|---|---|---|---|
| P0 | Preserve and review current worktree changes | `server.js`, `config/db.js`, `.gitignore`, `.env.example`, `docker-compose.yml` currently have uncommitted/untracked changes. | None | Owner can explain/reconcile existing edits; audit docs remain separate from those changes. | `git diff` / status review; do not reset or overwrite. |
| P0 | Recover authoritative DB schema and migration history | No SQL migration/DDL found; every runtime path depends on unknown columns/keys. | Access to trusted dev DB/repository history | Versioned schema covers every referenced table/column, nullability, keys, indexes and constraints. | Restore into a disposable MySQL instance and compare SQL paths; never use production for experiments. |
| P0 | Define supported runtime configuration | `.env.example`, `config/db.js`, `server.js`, all `process.env` consumers. | Schema and intended environments identified | Every consumed variable is documented; startup fails clearly for required secrets; no production-default secrets. | Validate missing-variable startup in isolated process without calling providers. |
| P1 | Add startup/readiness baseline | `server.js`, `config/db.js` | DB schema | A documented readiness check reports HTTP and DB state; graceful shutdown closes pool. | Run against disposable DB and verify ready/unready states. |
| P1 | Establish repeatable code/test commands | `package.json`; no current test/lint scripts. | Choose test runner conventions | A CI/local command can run tests from clean checkout; no test hits live providers. | Run all tests against in-memory/fake provider or disposable DB. |

## Stage 2: Fix critical security and correctness issues

| Priority | Task | Why / relevant files | Dependencies | Acceptance criteria | Safe verification |
|---|---|---|---|---|---|
| P0 | Prevent public admin registration | `middlewares/validateInputs.js`, `controllers/auth.controller.js`, auth routes | Product decision on initial admin bootstrap | Public registration cannot assign privileged roles; admin provisioning is explicit and audited. | Test admin role rejection and approved provisioning in disposable DB. |
| P0 | Protect institution request admin actions | `routes/admin.route.js`, `controllers/admin.controller.js` | Admin identity source | List/approve/reject require admin; passwords never returned; approval is transactional and invite/reset based. | Anonymous/user roles receive 401/403; admin flow succeeds in isolated DB. |
| P0 | Remove sensitive request bodies from audit logs | `controllers/auth.controller.js`, `utils/logger.js` | Decide audit retention/remediation | Password/token fields are not logged; old exposed records are handled securely. | Register synthetic account and inspect only test DB record for redaction. |
| P0 | Enforce user/object ownership consistently | `routes/roadmap.route.js`, `career.route.js`, `progress.routes.js`, `analytics.route.js`, `feedback.routes.js`, `institution.routes.js`, `loginLogs.routes.js`, `payment.route.js`, `user.routes.js` | Consistent auth principal/JWT shape | Every user-specific operation uses authenticated identity; admins have documented policy; object ID tampering fails. | Cross-account API test matrix with two test users. |
| P0 | Repair Stripe request and event handling | `server.js`, `routes/payment.route.js`, `controllers/payment.controller.js` | Stripe test account and schema | Raw body signature passes; price/plan resolved server-side; authenticated checkout; period end uses subscription data; transient DB failures return retryable response; events idempotent. | Stripe test mode/CLI against disposable DB. |
| P1 | Secure Groq credential and proxy | `controllers/groq.controller.js` | Rotate provider key if real | No key in repository; endpoint auth/rate limit/model allowlist/body limits/timeouts. | Static check for secrets and mock provider test; do not use live quota. |
| P1 | Fix auth flows and cookie policy | `auth.controller.js`, `auth.routes.js`, `authMiddleware.js`, `routes/google.js`, `server.js` | Decide cookie vs bearer contract and frontend coordination | Refresh endpoint verifies refresh credential itself; logout clears matching cookie; OAuth claim/exchange is consistent and URL contains no bearer token; reset/login have validation and abuse controls. | Unit tests and local HTTPS/browser cookie test using synthetic accounts. |
| P1 | Correct production session/CORS configuration | `server.js`, `.env.example` | Deployment hostnames known | Explicit origin allowlist, secure cookie, strong secret, persistent store or removed unused session dependency. | Verify preflight and cookie behavior against dev/staging domain. |

## Stage 3: Restore core functionality and data consistency

| Priority | Task | Why / relevant files | Dependencies | Acceptance criteria | Safe verification |
|---|---|---|---|---|---|
| P0 | Decide one canonical roadmap model/API | `controllers/roadmap.controller.js`, `career.controller.js`, both route files, related tables | Frontend contract and product decision | One documented source of truth, compatible response contract, no conflicting persistence. | Contract tests for generate/read/progress and migration against disposable data. |
| P0 | Align profile fields with roadmap inputs | `models/userProfileModel.js`, `controllers/roadmap.controller.js`, `career.controller.js`, `userModel.js` | Canonical profile schema | Every generated input is populated from the profile model; absent fields return validation errors rather than undefined prompt values. | Synthetic profile-to-roadmap integration test with mocked AI response. |
| P1 | Fix course-institution relationships and projections | `models/courseModel.js`, `course.controller.js`, `institutionModel.js` | Verified DB keys | Course `institution_id` references one documented key; catalog output returns correct institution/user metadata. | DB integration test using two institutions and course rows. |
| P1 | Reconcile subscription model to actual persistence | `models/subscriptionModel.js`, payment controller, `config/db.js` | Decide raw SQL vs Sequelize | One working, importable model approach; DDL and code use same names and unique keys. | Import/module test and webhook persistence test. |
| P1 | Fix public handler audit-log assumptions | Course, feedback, institution controllers; `utils/logger.js` | Decide whether read auditing is required | Public GETs do not access missing `req.user` or attempt double responses. | Public route tests and response assertion. |
| P1 | Restore route contract and validation | `routes/user.routes.js`, `institution.routes.js`, feedback routes, controllers, `requests.rest` | Frontend request contract | Literal routes precede dynamic routes; validation middleware runs; body field names match agreed contract. | Endpoint tests for valid and invalid input. |
| P1 | Add transactions and integrity handling | Admin approval, profile/roadmap creation, feedback update/delete, payment persistence | Verified schema | Multi-write operations commit atomically; failures roll back and return meaningful errors. | Fault-injection tests in disposable DB. |

## Stage 4: Improve maintainability and operational readiness

| Priority | Task | Why / relevant files | Dependencies | Acceptance criteria | Safe verification |
|---|---|---|---|---|---|
| P1 | Build API test matrix and auth regression suite | All route files/controllers | Test runner and disposable DB | Anonymous, owner, other-user, institution, admin cases covered; no real credentials. | CI executes tests without external API calls. |
| P1 | Add schema migrations and fixtures | `supabase/migrations/` or chosen migration directory; retire destructive seeder | Schema recovered | Fresh DB can be created from committed migrations; fixtures are isolated and repeatable. | Apply migrations to newly created disposable DB and verify schema. |
| P2 | Add centralized validation, error shape, and request IDs | middleware/controllers | Agree API response contract | Consistent client errors; no stack traces/secrets; all writes validated. | Contract tests and log redaction checks. |
| P2 | Add pagination, field projection, and query batching | catalog/list/log/roadmap routes | API contracts | Bounded result sizes; no per-step N+1 reads. | Query-count and pagination tests. |
| P2 | Consolidate logging and action auditing | `utils/logger.js`, controller log calls | Data-retention/privacy policy | Operational logs have correlation IDs; audit records allowlisted and failures surfaced. | Synthetic request through logger and inspect redaction. |
| P2 | Remove or wire dormant modules deliberately | `app.js`, `config/aiClient.js`, `config/cloudinary.js`, `subscriptionModel.js`, unused handlers | Usage confirmation/history | Every retained module has one defined purpose; no import-time external side effects. | Static import graph check and unit tests. |
| P2 | Add container/deployment/monitoring documentation | `docker-compose.yml`, `server.js`, environment docs | Deployment target | Deployment config defines app, secrets, health check, HTTPS, persistent sessions/logs, backups. | Staging deployment smoke test; no production-data mutation. |

## Stage 5: Resume feature development

### Essential before new features

1. Complete Stage 1 schema/config baseline.
2. Resolve all P0 authorization and credential findings.
3. Establish core API contract tests and a stable canonical roadmap model.
4. Confirm existing frontend expectations; frontend was not included in this audit.

### Optional improvements after baseline

- Add explicit user-course view tracking if that feature is intended; current analytics reads `user_courses_viewed` but this workspace has no write path.
- Add activity updates if `user_activity.last_active` is intended; no writer was found.
- Add asynchronous jobs/queues only if roadmap/AI latency requires it; none currently exists.
- Add image upload only after defining file-size/type limits, multipart middleware, authorization, cleanup, and route behavior.
- Add email verification, refresh-token rotation, and account revocation only after deciding the account/session contract.

## First three actions

1. Review the dirty worktree changes and recover a trusted, sanitized MySQL schema/migration source.
2. Immediately remove the public admin signup and secure the public institution-request approval endpoints; review/rotate the Groq credential privately.
3. Add focused auth/authorization and schema-backed integration tests, including a Stripe test webhook after correcting raw-body ordering.

