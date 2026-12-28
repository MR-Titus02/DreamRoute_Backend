# Features and external integrations

## Business features

| Feature | Files and flow | Persistence / integration | Status |
|---|---|---|---|
| Account creation/login | `routes/auth.routes.js` → `controllers/auth.controller.js` → direct MySQL; bcrypt hashes passwords; JWT issued; login activity stored. | `users`, `login_logs`, `user_actions`; Gmail templates after registration/login. | Implemented in code; security defects and schema/runtime behavior remain unverified. Public admin signup is a critical issue. |
| OAuth login | `routes/google.js` → Passport strategies in `config/passport.js` → `userModel.findUserByEmail/createUser` → redirect with JWT. | Google and GitHub OAuth providers; `users`. | Code implemented; credentials, callbacks, provider email behavior not tested. Token in URL and JWT claim mismatch are confirmed code defects. |
| User career profile | `/api/profile` routes → profile controller → `userProfileModel` SQL to `career_profiles`; JSON-serializes interests. | `career_profiles`. | CRUD code exists but no schema, validation, unique user-profile constraints, or integration test. |
| Course catalog | Public read; protected writes route to controller/model. Institution user is associated with its institution record; admin can specify an institution ID. | `courses`, `institutions`, `users`; logs to `user_actions`. | Core handlers implemented; course joins use inconsistent ID semantics, and ownership/schema not verified. |
| Institution directory/applications | Public catalog; application endpoint creates pending request; admin handlers create accounts and institution records. | `institutions`, `institution_requests`, `users`; email on approval. | Partially implemented and critically under-protected; no transaction across approval writes. |
| Feedback | Public reads; JWT-protected create/update/delete. | `feedbacks`; analytics aggregate rating. | Implemented but mutation ownership is missing; request example field names do not match controller. |
| Normalized roadmap generation | `/api/roadmap` reads user/catalog, asks OpenAI for 15–20 steps, normalizes steps/subtasks, inserts parent and children, returns response. | `users`, `courses`, `institutions`, `roadmaps`, `roadmap_steps`, `step_details`, OpenAI. | Partially implemented. User field names/source mismatch profile model; public endpoint; no transaction or structural validation of AI response. |
| React Flow career roadmap | `/api/career/generate` reads career profile + a row in `roadmaps`, asks OpenAI for branching steps, lays out nodes with Dagre, upserts JSON in `career_roadmaps`; GET returns it. | `career_profiles`, `roadmaps`, `career_roadmaps`, OpenAI, Dagre. | Separate competing roadmap implementation. It requires an existing `roadmaps` row before generation; behavior is unverified. On invalid JSON it responds 200 with text rather than storing a roadmap. |
| Roadmap progress | GET/POST endpoints query/upsert `roadmap_progress`. | `roadmap_progress`. | Thin persistence code; unauthenticated, no ownership/status validation; table unique key unknown. |
| Analytics | Aggregates roadmap steps, viewed courses, feedback, and last activity. | `roadmaps`, `roadmap_steps`, `user_courses_viewed`, `feedbacks`, `user_activity`. | Implemented query flow; two referenced tables have no write path in this repo; endpoint is public. |
| AI chatbot | `/api/chat` sends message and userId prompt to OpenAI GPT-4o. | OpenAI. | Implemented but no auth, quotas, prompt-size controls, persisted conversation, or external call verification. |
| Groq chat proxy | `/api/groq/chat` relays supplied model/messages to Groq API. | Groq API via Axios, credential currently embedded in controller source. | Implemented as proxy but potentially exposes a provider credential and has no auth/rate/model restrictions. |
| Contact form | `/api/contact/send` validates basic presence and sends email. | Nodemailer Gmail transport; fixed recipient. | Implemented but external delivery unverified, no rate limiting or robust input controls. |
| Login audit | Login path writes status/IP/UA; public endpoint also lets client submit log data; protected listing endpoint exists. | `login_logs`. | Mixed implementation: attempted login record works at code level, but one read endpoint has no owner policy and public writes allow spoofing. |
| Payments/subscriptions | Checkout creates Stripe subscription session; webhook intends to update local subscription state. | Stripe, `users`, `subscriptions`. | Partially implemented/unverified. Checkout is public; webhook parser order and period-end mapping are problematic; DB errors are acknowledged instead of retried. |
| Image upload | `uploadImage` Cloudinary utility and `uploadProfileImage` controller exist. | Cloudinary, local file path, filesystem delete. | Not exposed by any route; no multipart parser/storage setup found. Cloudinary demo config is a separate import-time upload. |

## AI and service integrations

### OpenAI

- `controllers/chat.controller.js` and `controllers/roadmap.controller.js` instantiate OpenAI directly with `OPENAI_API_KEY`; `config/aiClient.js` duplicates setup but is unused.
- Both call `gpt-4o` with no explicit timeout/retry policy or rate/quota controls in application code.
- Roadmap generation inserts model-produced fields into SQL after parsing, but has limited shape validation. Invalid JSON in career flow is handled with a debug text response and HTTP 200; normalized roadmap flow returns 500.
- Key availability and real API success were not tested; OpenAI client construction may make startup depend on `OPENAI_API_KEY`.

### Groq

- `controllers/groq.controller.js` posts caller-provided model and messages to `https://api.groq.com/openai/v1/chat/completions`.
- Authorization is embedded in source (credential value intentionally not included in this document); it is not read from an environment variable.
- Only basic input shape validation exists. There is no auth/rate limit/model allowlist, request cap, timeout, or retry policy.
- No external request was sent. Review the value privately and rotate it if active.

### Google and GitHub OAuth

- `config/passport.js` expects provider IDs/secrets/callback URLs.
- Strategy finds a user by email or creates a student account with a null password.
- Callback returns a signed token and user attributes in a frontend URL query.
- No provider credentials or frontend behavior were verified. Frontend code was not in workspace.

### Stripe

- `controllers/payment.controller.js` expects `STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`, and `FRONTEND_URL`.
- Checkout takes a client-selected `priceId` and user ID, while webhook expects a raw signed body.
- Checkout session's `expires_at` is stored as the subscription `current_period_end`; those are different concepts. Subscription renewal events later update the value from invoice period end.
- Webhook handlers catch database errors and still acknowledge the event, preventing provider retries.
- No Stripe API call or webhook was performed.

### Email

- `utils/sendEmail.js` sends registration, login, reset, and institution approval templates via Gmail using `EMAIL_USER` and `EMAIL_PASS`.
- Errors are logged and swallowed, so callers can return success even when delivery failed.
- The approved institution email includes a generated temporary password; the controller also returns it in its API response.
- `controllers/contact.controller.js` creates a second Gmail transporter with same credentials and a user-controlled `from`.
- No email was sent during the audit.

### Cloudinary

- `utils/uploadToCloudinary.js` configures Cloudinary with three environment variables and uploads a local file to a folder, then unlinks the file on success.
- On upload failure the local file is not removed; cleanup failures can also mask original upload errors.
- `controllers/user.controller.js` exports an upload handler but no route or multipart middleware was found.
- `config/cloudinary.js` is a demo script with an immediate remote demo upload on import; not imported by current startup.
- No upload was attempted.

## TODOs, placeholders, and dormant code

- No explicit `TODO`, `FIXME`, or `HACK` comments were found in the scanned JavaScript, but that does not establish feature completeness.
- `GET /api/analytics/:userId` returns a fixed "No Career roadmap found" placeholder when no roadmap exists.
- `tools/seeder.js` uses sample data and destructive deletes; it is not a production migration.
- `tools/combine.js` writes `combined-output.txt`, but it is ignored/not part of the app workflow.
- `config/aiClient.js`, `config/cloudinary.js`, `models/subscriptionModel.js`, and several controller exports are not wired into runtime routes.
- The two roadmap controllers and distinct table models look like parallel/abandoned alternatives, but their history is unavailable; they should not be deleted until product/frontend contracts are checked.

