# Code quality, bugs, testing, and operations

## Validation performed

- Parsed **58 JavaScript files** with `node --check` using Node.js v24.20.0: no syntax errors reported.
- `npm run` shows only `start` and `dev`; no test, lint, format, build, or coverage scripts.
- No test files, CI workflow, application Dockerfile, or populated migration were found.
- The server was not started, and no database/API integrations were called.
- Syntax parsing does not resolve runtime imports or prove server startup/functionality.

## Significant issues

| Severity | Confidence | Evidence and behavior | Why it matters / safe verification | Recommendation |
|---|---|---|---|---|
| Critical | Confirmed | Public register accepts `admin`; see security report and `auth.controller.js:16-35`. | Privilege escalation. Reproduce only in isolated test DB. | Block public admin role immediately. |
| High | Confirmed | Public admin approval and rejection routes (`admin.route.js:15-17`) perform several dependent DB/email operations; generated password is returned (`admin.controller.js:54-108`). | Unauthorized account creation, partial rows on failure, credential exposure. Test with dummy DB only. | Protect routes, transactional writes, one-time invite/reset. |
| High | Confirmed | Stripe raw parser is downstream of `express.json` (`server.js:78`, `payment.route.js:11`). | Signature checks require raw payload and can fail consistently. Verify with Stripe test mode only. | Mount a route-specific raw parser before JSON parsing. |
| High | Confirmed | `register` logs whole request body (`auth.controller.js:75`) to `user_actions` (`utils/logger.js:54-63`). | Persists plaintext passwords in audit DB. | Redact/allowlist and purge affected data after a controlled review. |
| High | Confirmed | Several user-specific routes have no auth/owner guard; others allow cross-account update/deletion. | Private data exposure and unauthorized mutations. | Centralize principal/ownership checks and add API tests. |
| High | Confirmed | Checkout session metadata/user selection is client-controlled; no route auth. | Misattributed subscription and payment manipulation. | Derive user from JWT and map plans to server-side Stripe price IDs. |
| High | Confirmed | `models/courseModel.js:19-20,38-39` joins `courses.institution_id` to `users.id`; create path treats it as institutions.id. | Wrong creator metadata and broken ownership display. | Establish schema then join through institutions to users. |
| High | Confirmed | `controllers/course.controller.js:52-63`, `controllers/feedback.controller.js:6-24`, and `controllers/institution.controller.js:7-26` call `req.user.userId` from public GET handlers after writing the response. | Anonymous requests can hit an exception after response headers are sent; catch handlers may attempt a second response, causing an Express error/connection problem. Reproduce only with a local request and inspect server-side behavior. | Remove user-action logging from public handlers or make actor optional; test unauthenticated list/detail requests. |
| High | Confirmed | `server.js:106-110` places urlencoded parser after routes and terminal handlers. | Form-encoded body won't be parsed for routed handlers. | Register required body parsers before all routes. |
| High | Strongly suspected | Stripe webhook writes `session.expires_at` as `current_period_end` (`payment.controller.js:88-90`). | Checkout session expiration is not subscription billing-period end. | Fetch/use Stripe subscription period end and test webhook event mappings. |
| High | Confirmed | Webhook DB update errors are swallowed (`payment.controller.js:67-128`) and response is still success. | Stripe won't retry, so local subscription state can remain stale. | Return non-2xx on transient persistence failure; add idempotent event tracking. |
| Medium | Confirmed | `GET /api/users/me` is after `/:id` (`user.routes.js:20-29`). | Intended handler is unreachable. Verify route matching in isolated HTTP test. | Move literal route before parameter route and test. |
| Medium | Confirmed | `PUT /api/institutions/update` follows `PUT /:id`; both intended to call same handler, first route has validators not followed by validationResult. | Explicit path is shadowed; validation chains currently do not reject input. | Remove/reorder duplicate and call validation middleware. |
| Medium | Confirmed | `refreshAccessToken` route verifies access token first, but handler expects refresh cookie. | Refresh-cookie-only flow fails before handler. | Design refresh endpoint around refresh cookie only; independently verify refresh JWT and DB state. |
| Medium | Confirmed | OAuth claim is `id`; JWT middleware consumes `userId`; callback token travels in query string. | OAuth-issued token cannot populate expected principal, and URL leaks bearer credential. | Consistent subject claim and secure code/cookie exchange. |
| Medium | Confirmed | Feedback/roadmap/profile writes and admin approval span multiple queries without transactions. | Partial state on mid-flow DB errors. | Use transactions for multi-row operations; include rollback tests. |
| Medium | Confirmed | Saved roadmap detail read uses one query per step (`roadmap.controller.js:267-287`). | N+1 query growth on longer roadmaps. | Batch-load detail rows or join and group. |
| Medium | Confirmed | AI inputs and model outputs have minimal size/shape validation; no timeout/rate control. | Cost abuse, slow requests, invalid writes. | Add auth, quotas, payload limits, timeout, schema validation, retry policy where appropriate. |
| Medium | Confirmed | `sendTemplateEmail` catches and swallows send errors (`utils/sendEmail.js:78-83`). | Caller may report success despite failed mail. | Return explicit delivery result or throw controlled error; do not silently present success. |
| Medium | Confirmed | `models/subscriptionModel.js` imports nonexistent default `User` and calls `.define` on mysql2 pool. | Importing this module fails; dormant now but misleading as an available model. | Remove from active architecture or implement a single persistence approach after schema decision. |
| Low | Confirmed | `app.js` references undeclared `app`; it is not the declared entry point. | Running/importing that file fails at evaluation. | Remove only after confirming no external script relies on it, or make ownership explicit. |
| Low | Confirmed | `config/cloudinary.js` performs an external demo upload on import. | Accidental remote side effect if module is ever imported. | Convert to pure config and move demo to an explicit manual tool, or retire after confirming usage. |
| Low | Confirmed | Logger imports DB pool and silently catches action-log errors; no centralized structured request IDs. | Logging reliability and traceability are weak. | Separate operational logging from audit persistence; add correlation IDs and alerting. |
| Low | Confirmed | No pagination on user/course/institution/feedback/log/admin listings. | Response cost grows with data volume; PII exposure magnifies impact. | Add role-aware pagination and projection. |

## Other consistency concerns

- `body-parser` and `mysql` are imported in `server.js` but unused; body-parser is not a direct dependency in `package.json`.
- `roleMiddlware.js` is misspelled; names differ between `SessionAuth.js` and `authMiddleware.js`.
- `course.controller.js` calls `req.user.userId` in public GET handlers after sending response. Since no auth middleware sets `req.user`, these calls throw; `catch` may attempt to send a second response. Same pattern appears in public feedback/institution reads. This is a confirmed runtime defect in the audit logging path for those public GETs.
- `config/cloudinary.js` and `utils/uploadToCloudinary.js` duplicate configuration and have different purposes.
- `models/userModel.js` exports no default despite subscription model default import.
- In `career.controller.js`, invalid AI JSON returns HTTP 200 with `{type:"text"}` while the success contract uses `{type:"reactflow"}`.
- `analytics` uses `feedbacks.rating` and route returns `averageRating` as a string from `toFixed`, while empty/no-rating value is null; consumer contract unknown.
- `roadmap.controller.js` assumes user properties that account/profile creation does not populate. No live schema or test establishes that these fields exist.
- `userProfileModel.updateUserProfile` does not update `age`, although profile creation stores it; profile CRUD is not field-symmetric.

## Tests and quality tooling

| Capability | Repository evidence |
|---|---|
| Unit/integration/API tests | None found. |
| Test runner | No `test` script or runner dependency. |
| Coverage | No coverage tooling or report. |
| Lint/format/type-check | No scripts/configs found. JavaScript only; no static type checker. |
| Build | No build script; app runs source directly. |
| Startup | `npm start` / `npm run dev`. |
| Docker | Compose starts only MySQL; no app container. |
| CI/CD | No workflow/config found in the inspected workspace. |
| Health/monitoring | Startup performs `SELECT 1`; no HTTP health endpoint or monitoring agent found. |
| Logs | Winston console + rotating daily files (20MB, 30 days) and MySQL `user_actions`; current dated logs not inspected. |

## Operations and safe validation

The database is a hard startup dependency. There is no retry/backoff or explicit shutdown of the MySQL pool/session. Compose exposes MySQL only on loopback and stores data in named volume `dreamroute_mysql_data`; it is persistent, so destructive scripts must not be run against it. No production deployment configuration is present.

Use disposable local infrastructure and synthetic data to verify behavior. Do not run the seeder against any database with valuable data. A syntax parse is not an endpoint or schema test; the first useful integration test suite should cover signup roles, login/refresh/logout, object ownership, roadmap generation persistence, and a Stripe test webhook.
