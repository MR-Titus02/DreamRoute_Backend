# Authentication and security review

## Authentication flows as implemented

### Email/password registration and login

1. `/api/auth/register` runs `validateRegister` and `validateRequest` (`routes/auth.routes.js:14`).
2. Validation requires an email, password of at least eight characters, a name, and a role in `student | institution | admin` (`middlewares/validateInputs.js:3-8`).
3. `register` checks email duplication, bcrypt-hashes the password, inserts a row, signs a 45-minute access JWT and a seven-day refresh JWT, stores refresh token in `users.refresh_token`, and sets an HttpOnly cookie (`controllers/auth.controller.js:16-76`).
4. The same response also serializes the refresh token into `refreshAccessToken`, defeating the cookie's protection from browser JavaScript. It logs the entire registration body to `user_actions`.
5. Login applies the express-rate-limit middleware (5 requests per IP per 15 minutes), looks up email, bcrypt-compares the password, derives an institution ID for institution accounts, signs access/refresh JWTs, stores the refresh token, logs attempt, sets cookie and returns both tokens (`auth.controller.js:86-185`).

The public role selection creates a confirmed privilege escalation: a caller can register with `admin`; there is no admin approval or server-side role restriction.

### JWT verification and refresh

- `verifyToken` accepts `Authorization: Bearer ...` or cookie `token`, verifies with `JWT_SECRET`, then maps claims into `{ userId, role, institution_id }` (`middlewares/authMiddleware.js:4-25`).
- Regular login/register JWTs use claim `userId`, so fit this middleware.
- Google/GitHub callback JWTs use claim `id`, not `userId` (`routes/google.js:25-38,64-74`), so protected APIs receive an undefined `req.user.userId` for those tokens.
- The refresh endpoint has `verifyToken` middleware (`routes/auth.routes.js:17`), which does not read the refresh cookie `refreshToken`; the controller does (`auth.controller.js:191-208`). This makes cookie-only refresh unreachable.
- Logout revokes the stored refresh token but requires a valid access token; access tokens remain usable until expiry. The cookie clear options differ from creation.

### Password reset

`forgotPassword` generates 32 random bytes, stores a SHA-256 digest with a 15-minute expiry, and emails a link (`auth.controller.js:258-288`). `resetPassword` hashes the supplied password and clears reset fields (`auth.controller.js:291-318`). Neither endpoint has input validation or a dedicated rate limiter. Unknown emails return a distinct 404.

### OAuth

Passport strategies use Google and GitHub credentials from the environment and find-or-create an account by provider email (`config/passport.js:10-47,58-97`). New accounts have `password: null`. Callback routes sign JWTs and place token and account details in the redirect URL query string. This risks token exposure through browser history, referrer information, proxies, and URL logs. Provider behavior (e.g. missing/unverified GitHub email) is unverified.

## Authorization model and notable gaps

Authorization is decentralized and inconsistent: JWT middleware, role checks, an owner/admin middleware, and Passport session middleware coexist. Many private-data routes do not use any of them.

### Confirmed high-priority security findings

| Severity / confidence | Evidence | Why it matters | Safe verification | Recommended response |
|---|---|---|---|---|
| **Critical — Confirmed** | `middlewares/validateInputs.js:6`; `routes/auth.routes.js:14`; `controllers/auth.controller.js:16-35` | Public registration explicitly permits `admin`, enabling unauthenticated administrator creation. | In an isolated disposable database, submit valid registration with role `admin`, then confirm the returned token has admin role. Do not test on production. | Remove privileged roles from public signup; grant roles only through an authenticated admin workflow; invalidate any improperly created admin accounts. **Fix before any exposure.** |
| **High — Confirmed** | `routes/admin.route.js:15-17`; `controllers/admin.controller.js:54-108` | Anyone can read applications, approve or reject them, create institution users, and receive a generated plaintext password in the response. | In isolated test env, invoke the endpoints without auth and observe access. | Apply admin auth/role checks to all request-management routes; stop returning password, use a one-time reset/invite flow; wrap multi-write approval in transaction. **Fix before exposure.** |
| **High — Confirmed** | `server.js:78,103`; `routes/payment.route.js:11`; `controllers/payment.controller.js:44-61` | JSON parsing precedes route raw parser; Stripe signature verification needs exact raw payload. Webhook events likely fail verification. | Use Stripe CLI/test-mode signed webhook against local test deployment and inspect raw bytes/400 response. No live request was made. | Register raw parser before global JSON parsing for only the webhook path; verify exact payload behavior. |
| **High — Confirmed** | `controllers/auth.controller.js:75`; `utils/logger.js:54-63` | Registration logs `JSON.stringify(req.body)` to `user_actions`, including plaintext submitted password. | Use a synthetic test account in an isolated DB and inspect the resulting row, then remove the test data. | Log allowlisted metadata only; remove/secure existing exposed log data and rotate affected credentials where applicable. |
| **High — Confirmed** | `routes/roadmap.route.js:5,7`; `routes/career.route.js:10,13`; `routes/progress.routes.js:5-6`; `routes/analytics.route.js:6`; `routes/loginLogs.routes.js:19` | Public endpoints accept user IDs or expose private analytics; progress permits writes by arbitrary user ID; authenticated login-log reads have no owner/admin check. | In isolated environment, compare access as anonymous, different user, and owner. | Authenticate endpoints and derive identity from verified principal; enforce owner/admin checks on target IDs. |
| **High — Confirmed** | `routes/payment.route.js:10`; `controllers/payment.controller.js:6-41` | Unauthenticated caller controls `userId`, `priceId`, and `plan`; checkout can be associated with another account and client-selected plan metadata. | Stripe test mode only: create session with mismatched user IDs and inspect metadata; do not use live prices/payments. | Require auth, derive user ID from principal, map allowed plan IDs server-side, validate metadata. |
| **High — Confirmed** | `routes/feedback.routes.js:18-19`; `controllers/feedback.controller.js:41-65` | Any authenticated account can update/delete any feedback ID. | Test with synthetic users/feedback in isolated DB. | Check feedback ownership or explicit admin role before mutation. |
| **High — Confirmed** | `routes/institution.routes.js:35`; `controllers/institution.controller.js:49-65` | Any authenticated user can delete any institution by ID. | Test with synthetic institution and unrelated account in isolated DB. | Enforce institution owner or admin authorization. |
| **High — Confirmed** | `routes/loginLogs.routes.js:19`; `controllers/loginLogs.controller.js:34-43` | Any authenticated user can retrieve another user's IP and user-agent history. | Test with two synthetic accounts. | Apply owner/admin policy; minimize retention and returned fields. |
| **High — Confirmed** | `controllers/admin.controller.js:67-72,97-104` | Approval creates a temporary password with `Math.random()`, then emails it and returns it in the API response. It is a short-lived credential with non-cryptographic generation and multiple exposure channels. | Use only a disposable request/account; do not exercise this on a real institution. | Replace with a cryptographically secure one-time activation/reset flow; never return or email a reusable password. |
| **High — Strongly suspected** | `controllers/groq.controller.js:20-27` | Groq authorization is a hardcoded credential-shaped value (omitted here); anonymous proxy can spend provider quota, and the credential may be exposed to anyone with source access. | Review the source only in a secure environment; check provider dashboard/key history and rotate if it is a real credential. Do not call provider to test. | Move secret to environment/secret manager, validate startup, rotate credential, add auth/rate limiting and provider allowlist. |
| **High — Confirmed** | `routes/user.routes.js:17`; `controllers/user.controller.js:8-13` | User directory (names, emails, roles, plans) is publicly retrievable. | Anonymous GET in local isolated environment. | Require auth and limit fields/permissions; consider pagination. |

### Medium/low-priority risks and defects

| Severity / confidence | Evidence | Risk and recommended verification/fix |
|---|---|---|
| **High — Confirmed** | `controllers/auth.controller.js:64,172` | Refresh JWT is returned in JSON despite HttpOnly cookie. Stop returning it in response; rotate sessions/tokens after change. |
| **Medium — Confirmed** | `routes/google.js:25-38,64-74`; `middlewares/authMiddleware.js:17-23` | OAuth tokens are in query strings and use claim `id` instead of `userId`; verify end-to-end with provider test accounts and change to a secure code/cookie exchange and consistent claim. |
| **Medium — Confirmed** | `controllers/auth.controller.js:93-110`; `auth.routes.js:15` | Login differentiates unknown email (404) and wrong password (401), enabling enumeration. Return generic credentials error; test responses are identical. |
| **Medium — Confirmed** | `controllers/auth.controller.js:258-318`; `routes/auth.routes.js:19-20` | Forgot/reset are unvalidated/unthrottled; unknown-email 404 and no reset-password length policy. Add generic response, rate limit, validation, and abuse controls. |
| **Medium — Confirmed** | `server.js:62-70`; `routes/google.js:49` | Session uses default in-memory store and insecure cookie flag; OAuth logout not protected. Configure production session store/cookie/secret policy, or remove unused sessions if JWT-only design is intended. |
| **Medium — Confirmed** | `server.js:41-45`; `.env.example` | CORS is pinned to local frontend origin. Production frontend origin will not work; setting it broadly would create risk. Make an explicit environment allowlist. |
| **Medium — Confirmed** | `controllers/progress.controller.js:17-28`; route file | No validation/auth; accepts arbitrary IDs/status values. Protect, validate ownership/status, and verify unique key before relying on upsert. |
| **Medium — Confirmed** | `controllers/contact.controller.js:12-39`; `routes/contact.route.js:7` | Public email sender has only basic required checks and no rate limit; could be abused. Validate lengths/email, limit frequency, and avoid returning raw provider errors. |
| **Low — Confirmed** | `middlewares/errorHandler.js:6-14` | Development responses include stack traces; safe only if production `NODE_ENV` is set correctly. Return generic errors externally and log details server-side. |

## Security controls already present

- bcryptjs password hashing/verification in registration/login.
- Parameterized `mysql2` queries are used for the inspected variable SQL values.
- Login-only rate limiter at 5 attempts per 15 minutes.
- JWT expiry is set (45 minutes for access tokens; seven days for refresh tokens).
- Reset tokens are random and stored hashed with an expiry.
- `helmet` is installed and applied.

These controls do not compensate for missing route authorization or a production configuration that has not been validated.

## Exposure response

The source contains an authorization value in the Groq controller that should be reviewed privately. If it is a live credential, rotate it immediately and check provider usage. The audit intentionally does not reproduce it. The local `.env` and log contents were not inspected.
