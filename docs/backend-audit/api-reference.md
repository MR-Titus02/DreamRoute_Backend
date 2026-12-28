# API reference

All listed routes are mounted by `server.js` unless noted. The server uses `http://localhost:5000` as the sample base URL in `requests.rest`, but `PORT` can override it. JSON behavior below reflects implementation, not a verified client contract. `JWT` means JSON Web Token.

## Authentication and user accounts

| Method and path | Handler / source | Access and input | Behavior, output, concerns |
|---|---|---|---|
| `POST /api/auth/register` | `register`, `controllers/auth.controller.js:16` | Public. Body validated for name/email/password/role in `middlewares/validateInputs.js:3-8`; role accepts `student`, `institution`, **and `admin**`. Password minimum 8. | Checks duplicate email, hashes password, inserts user and returns access token, refresh token field, user object; refresh token also set in an HttpOnly cookie. Registration is an admin self-assignment privilege escalation. Full input body is written into `user_actions`. |
| `POST /api/auth/login` | `login`, auth controller:86 | Public; email/password validation; IP limiter (5 attempts / 15 minutes) in `middlewares/rateLimiter.js:4-12`. | Checks password, logs success/failure to `login_logs`, returns access/refresh token and user object and sets cookie. Unknown email returns 404, wrong password 401, exposing account-existence differences. |
| `POST /api/auth/refresh` | `refreshAccessToken`, auth routes:17 | `verifyToken` required; controller reads cookie named `refreshToken`. | Returns `{ token }` after verifying refresh JWT and DB token match. Middleware only reads Bearer token or `req.cookies.token`, not the refresh cookie; cookie-only refresh requests are rejected before controller. |
| `POST /api/auth/logout` | `logout`, auth routes:18 | Valid access JWT required. | Clears DB refresh-token column and cookie. Cookie clear uses `secure: true`, while creation used `secure: false`; browser clearing behavior may differ. |
| `POST /api/auth/forgot-password` | `forgotPassword`, auth routes:19 | Public; body uses `email`; no validator or limiter. | Stores a SHA-256 hash of a random 15-minute reset token and emails a link. Unknown email returns 404, enabling account enumeration. |
| `POST /api/auth/reset-password/:token` | `resetPassword`, auth routes:20 | Public; path token and body `password`; no validation or limiter. | Hashes password and clears token. No minimum length is enforced here. |
| `GET /api/users/` | `getAllUsers`, user routes:17 | **Public.** | Returns id/email/role/name/created_at/plan. Exposes a user directory. |
| `GET /api/users/:id` | `getUserById`, user routes:20 | JWT plus `roleMiddlware`; owner or admin. | Returns selected non-password user fields. A non-integer ID is not rejected by route validation. |
| `PUT /api/users/:id` | `updateUser`, user routes:23 | JWT plus owner/admin check. Body uses `name`, `email`. | Updates those two columns; does not confirm the target exists or validate values. |
| `DELETE /api/users/:id` | `deleteUser`, user routes:26 | JWT plus owner/admin check. | Deletes user; returns 404 if no row, otherwise success message. Cascades are unknown. |
| `GET /api/users/me` | Intended `getCurrentUser`, user routes:29 | Passport session (`ensureAuthenticated`). | **Unreachable as intended:** earlier `GET /:id` matches `"me"` first. Non-admin token caller is rejected by role middleware; an admin reaches `getUserById("me")`, not `getCurrentUser`. |
| `GET /profile` | Inline `server.js:91-93` | Passport session; returns 401 if no `req.user`. | Returns `req.user` directly; OAuth callbacks use `session: false`, so session behavior needs verification. |
| `GET /auth/logout` | OAuth router, `routes/google.js:49` | No explicit auth middleware. | Calls Passport `req.logout` and redirects `/`; not a JWT revocation endpoint. |

## OAuth

| Method and path | Handler / source | Access and input | Behavior, output, concerns |
|---|---|---|---|
| `GET /auth/google` | `routes/google.js:11` | Public redirect; Google strategy needs client ID/secret/callback. | Starts Google OAuth. |
| `GET /auth/google/callback` | `routes/google.js:16-40` | OAuth callback. | Issues seven-day JWT and redirects to `FRONTEND_URL` with token, name, email, id, and role in query parameters. URL exposure can leak the bearer token. JWT claim is `id`, while API JWT middleware expects `userId`. |
| `GET /auth/github` | `routes/google.js:58` | Public redirect; GitHub strategy credentials/callback required. | Starts GitHub OAuth. |
| `GET /auth/github/callback` | `routes/google.js:61-75` | OAuth callback. | Same query-token redirect and `id` claim mismatch as Google. |
| `GET /auth/failure` | `routes/google.js:44-46` | Public. | Plain-text OAuth failure message. |

## Catalog, feedback, institution, and admin

| Method and path | Handler / source | Access and input | Behavior, output, concerns |
|---|---|---|---|
| `GET /api/courses/` | `getAllCourses`, course routes:17 | Public. | Returns courses with computed `created_by` from a questionable join to `users` on `courses.institution_id`. No pagination. |
| `GET /api/courses/:id` | `getCourseById`, course routes:18 | Public. | Course JSON; 404 if not found. Same join issue. |
| `POST /api/courses/` | `createCourse`, course routes:21 | JWT; controller permits institution/admin; body: title, description, duration, price; admin must supply institution_id; status optionally supplied. | Returns 201 with message/courseId. No request validator. |
| `PUT /api/courses/:id` | `updateCourse`, course routes:22 | JWT; controller allows admin or owning institution. | Body fields title/description/duration/price are passed directly; no validation, no affected-row check. |
| `PUT /api/courses/:id/status` | `updateCourseStatus`, course routes:23 | JWT; controller enforces admin role. | Body `status` must be `approved` or `rejected`. It fetches institution ID but does not use it; no missing-course check. |
| `DELETE /api/courses/:id` | `deleteCourse`, course routes:24 | JWT; controller allows admin or owning institution. | Deletes; success is returned even if no row was removed. |
| `GET /api/institutions/` | `getAllInstitutions`, institution routes:12 | Public. | Returns all institution rows; no pagination. |
| `GET /api/institutions/:id` | `getInstitutionById`, institution routes:13 | Public. | Returns row or 404. |
| `POST /api/institutions/new-ins` | `createInstitution`, institution routes:16-23 | JWT and `checkRole('admin')`; intended name/email/address plus optional description. | Validator chains exist but no `validateRequest` middleware, so errors are not enforced. Returns created institution fields. |
| `PUT /api/institutions/:id` | `updateInstitution`, institution routes:25 | JWT; validator chains similarly not checked. | Controller ignores `:id`, updates the institution row found by authenticated user ID. It does not separately check role. |
| `DELETE /api/institutions/:id` | `deleteInstitution`, institution routes:35 | JWT only. | Deletes arbitrary institution ID; no owner/admin authorization. |
| `PUT /api/institutions/update` | Also intended `updateInstitution`, institution routes:37 | JWT. | Shadowed by earlier `PUT /:id`; earlier route also has required-field validators. |
| `GET /api/institutions/:id/courses` | `getCoursesOfInstitution`, institution routes:39 | JWT. | Returns course rows. Controller uses route ID as institution ID. |
| `POST /api/institutions/requests` | `createInstitutionRequest`, institution routes:41-48 | Public; name/email required, description/address optional; this route does call `validationResult`. | Inserts pending request; duplicate pending email returns 409; success 201. |
| `PUT /api/admin/change/:id` | `changeUserRole`, admin routes:13 | JWT and admin role. Body `role`; no allowed-value validation. | Updates user role, may insert an institution row. Error and success action logs. |
| `GET /api/admin/` | `getAllRequests`, admin routes:15 | **Public.** | Returns all institution requests. |
| `POST /api/admin/:id/approve` | `approveRequest`, admin routes:16 | **Public.** | Creates institution-role user and institution, marks request approved, sends email, and returns generated plaintext password in response. No transaction. |
| `POST /api/admin/:id/reject` | `rejectRequest`, admin routes:17 | **Public.** | Marks pending request rejected. |
| `GET /api/feedbacks/` | `getAllFeedbacks`, feedback routes:15 | Public. | Returns all feedback. |
| `GET /api/feedbacks/:id` | `getFeedbackById`, feedback routes:16 | Public. | Returns row or 404. |
| `POST /api/feedbacks/` | `createFeedback`, feedback routes:17 | JWT. Body actually read as `course_id` or `institution_id`, `message`, `rating`; user ID comes from JWT. | Returns id/message. `requests.rest` instead shows `courseId`/`comment`, a confirmed example-contract mismatch. |
| `PUT /api/feedbacks/:id` | `updateFeedback`, feedback routes:18 | Any valid JWT; body `message`, `rating`. | Updates by feedback ID without checking ownership or affected rows. |
| `DELETE /api/feedbacks/:id` | `deleteFeedback`, feedback routes:19 | Any valid JWT. | Deletes by ID without ownership check or affected-row check. |

## Roadmap, progress, analytics, and AI

| Method and path | Handler / source | Access and input | Behavior, output, concerns |
|---|---|---|---|
| `POST /api/roadmap/` | `generateRoadmap`, roadmap routes:5 | **Public.** Body `userId`. | Reads user, courses, institutions; calls OpenAI; stores `roadmaps`, `roadmap_steps`, `step_details`; returns career/roadmap/courses/institutions. No user ownership check, input schema, transaction, or model output validation beyond JSON parse/limited cleanup. |
| `GET /api/roadmap/:userId` | `getSavedRoadmap`, roadmap routes:7 | **Public.** | Returns latest roadmap and related details/catalog data; empty roadmap is 200. Loads each step's detail in a separate query (N+1 pattern). |
| `POST /api/career/generate` | `generateCareer`, career routes:10 | **Public.** Body `userId`. | Reads `career_profiles` and `roadmaps`, asks OpenAI for branching React Flow data, stores JSON in a separate `career_roadmaps` table; responds with `type: reactflow`. |
| `GET /api/career/:userId` | `getCareerRoadmap`, career routes:13 | **Public.** | Returns stored content; response may be JSON-decoded string or database-native JSON depending on schema/driver, not established. |
| `GET /api/analytics/:userId` | Inline analytics handler, analytics route:6 | **Public.** | Reads roadmap/steps, viewed-course count, feedback stats, and last activity. Uses `roadmaps`, `roadmap_steps`, `user_courses_viewed`, `feedbacks`, `user_activity`; returns a placeholder if no roadmap. |
| `GET /api/progress/:userId` | `getProgress`, progress routes:5 | **Public.** | Returns user roadmap progress rows. |
| `POST /api/progress/` | `updateProgress`, progress routes:6 | **Public.** Body `userId`, `stepId`, `status`; upsert relies on an unknown unique key. Allows modifying another user's progress. |
| `POST /api/chat` | `chatWithBot`, chat routes:6 | **Public.** Body `message`, `userId` required. | Calls OpenAI GPT-4o; returns `{ reply }`. The user ID is included in model prompt but not authenticated; no length limits or rate limiter. |
| `POST /api/groq/chat` | `Groq`, Groq routes:6 | **Public.** Body `model`, `messages` (first message content checked). | Proxies request to Groq and returns provider data. Authorization credential is embedded in source rather than environment configuration; value intentionally omitted. No rate limiting or provider/model allowlist. |

## Login logs, contact, and billing

| Method and path | Handler / source | Access and input | Behavior, output, concerns |
|---|---|---|---|
| `POST /api/login-logs/` | `logLoginAttempt`, login log routes:13 | **Public.** Body `user_id`, `status`; IP and user-agent are derived from request. | Creates a log; client can submit arbitrary user ID/status. |
| `GET /api/login-logs/` | `getAllLoginLogs`, routes:16 | JWT and admin role. | Returns all logs joined with user name/email/role. |
| `GET /api/login-logs/:id` | `getLoginLogsByUser`, routes:19 | JWT only. | Any authenticated user can request another user's IP/user-agent logs; no owner/admin check. |
| `POST /api/contact/send` | `handleContactForm`, contact routes:7 | **Public.** Body name/email/message required; phone optional. | Sends an email to a fixed mailbox using Gmail. Returns success and Nodemailer `info`, or an error response. No validation/rate limiting; error object may expose implementation details. |
| `POST /api/payment/create-checkout-session` | `createCheckoutSession`, payment routes:10 | **Public**, despite importing `verifyToken`. Body `priceId`, `plan`, `userId`. | Creates Stripe subscription checkout; user identity and price/plan are client-controlled. Returns session ID. |
| `POST /api/payment/webhook` | `handleWebhook`, payment routes:11 | Stripe signature required by controller; route `express.raw()` is placed after global JSON parser. | Intended to verify signature and update `subscriptions`. Raw body is likely unavailable as expected. DB update errors are logged and swallowed, then webhook still returns 200, preventing Stripe retries. |

## Unregistered handler and route issues

- `getAllRoadmaps` is exported by `controllers/roadmap.controller.js` but never bound to a route; no all-roadmaps endpoint exists.
- `completeProfile` and `uploadProfileImage` are exported from `controllers/user.controller.js` but not routed. The commented `complete-profile` route is inactive, and no multipart parser is present.
- `routes/analytics.route.js` is mounted and returns significant private user data without auth.
- `GET /api/users/me` and `PUT /api/institutions/update` are shadowed by earlier dynamic routes.
- No obvious unresolved controller import was found in the mounted route imports, but a complete application module-load/integration test was not run.

