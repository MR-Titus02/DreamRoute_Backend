# Environment and local setup

## Environment variable reference

No secret values are included here. The project `.env.example` documents database settings, `PORT`, and `NODE_ENV` only. The application has additional consumers that are not represented in that template.

| Variable | Purpose / consumer | Required? / default | Consistency and setup notes |
|---|---|---|---|
| `DB_HOST` | MySQL host, `config/db.js` | Optional; `127.0.0.1` | Compose publishes MySQL to loopback. |
| `DB_PORT` | MySQL port, `config/db.js` | Optional; 3306 | Parsed as a number. Invalid values are not explicitly checked. |
| `DB_USER` | MySQL pool and Compose user | Required by pool; Compose requires it | Must match the database service account. |
| `DB_PASSWORD` | MySQL pool and Compose user password | Required by pool; Compose requires it | Never reuse the example's development value outside a disposable local setup. |
| `DB_NAME` | MySQL pool and Compose database | Required by pool; Compose defaults to the project database name | Must match actual imported schema. |
| `MYSQL_ROOT_PASSWORD` | Compose MySQL healthcheck/root account | Required by Compose interpolation | Not documented in `.env.example`; provide only in local `.env` / secret store. |
| `PORT` | HTTP listener, `server.js` | Optional; 5000 | |
| `NODE_ENV` | Error stack exposure, `middlewares/errorHandler.js` | Not validated; no explicit default | Must be exactly `production` to hide response stacks. |
| `SESSION_SECRET` | Express session signing, `server.js` | Required in practice; no code check/default | Missing secret may cause session initialization/runtime problems. Use a strong random value; production needs a persistent store and secure cookie. |
| `JWT_SECRET` | Access JWT sign/verify; auth and OAuth | Required in practice; no code check | Used in `controllers/auth.controller.js`, `middlewares/authMiddleware.js`, and OAuth routes. |
| `REFRESH_TOKEN` | Refresh JWT signing/verification | Required in practice; no code check | Despite the singular variable name, this is used as a signing secret. Use a distinct strong secret. |
| `FRONTEND_URL` | OAuth/reset/payment redirect URLs | Required for those flows; no fallback | OAuth and password reset construct URLs; payment uses success/cancel paths. |
| `OPENAI_API_KEY` | OpenAI client in chatbot and roadmap controllers; also unused `config/aiClient.js` | Required if those controller modules initialize OpenAI clients; no fallback | Missing key may prevent app import/startup. Provider calls were not tested. |
| `GROQ_API_KEY` | **No code consumer found** | Not used | Groq controller contains an embedded authorization value instead of environment lookup; review/rotate privately if live. |
| `EMAIL_USER`, `EMAIL_PASS` | Gmail transport in `utils/sendEmail.js` and contact controller | Required for email delivery; missing values fail at send time | Both services use Gmail. Delivery errors are swallowed in template helper. |
| `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET`, `GOOGLE_CALLBACK_URL` | Google Passport strategy | Required only to use Google OAuth | Callback must match provider configuration and public backend URL. |
| `GITHUB_CLIENT_ID`, `GITHUB_CLIENT_SECRET`, `GITHUB_CALLBACK_URL` | GitHub Passport strategy | Required only to use GitHub OAuth | Callback must match provider configuration. |
| `STRIPE_SECRET_KEY` | Stripe SDK / checkout / webhook | Required for Stripe client construction and requests | No validation or disabled-feature guard. Use Stripe test mode for development. |
| `STRIPE_WEBHOOK_SECRET` | Stripe signature verification | Required for webhook | Requires raw body; current middleware ordering is defective. |
| `CLOUDINARY_CLOUD_NAME`, `CLOUDINARY_API_KEY`, `CLOUDINARY_API_SECRET` | `utils/uploadToCloudinary.js` and demo config | Required only for image uploads | Upload handler is not routed. |

## Safe local setup (repository behavior, not a tested procedure)

1. Use an isolated development MySQL instance. The repository includes a MySQL-only Compose service in `docker-compose.yml`; it creates a persistent named volume and binds the port to loopback.
2. Create a local `.env` from the template, then add the variables above that are needed for the modules you intend to run. Do not commit `.env`. The current `.env.example` does not include all required settings and its sample database credentials should be treated as disposable-local values only.
3. Set `MYSQL_ROOT_PASSWORD` for Compose; the current `.env.example` does not provide it.
4. **Schema blocker:** no SQL schema or migration was found. Obtain a trusted development schema export or migration source before relying on the MySQL container; the container initializes an empty database otherwise.
5. Install dependencies only if absent or after an intentional package manifest change. `node_modules` was already present at audit time; installation was not run.
6. Use `npm start` to run the declared entrypoint only after the schema and credentials are available. Startup requires a successful `SELECT 1` and imports AI/payment modules with provider initialization.
7. For development reloads, `npm run dev` uses Nodemon.
8. Do not run `tools/seeder.js` against a valuable database: it deletes existing data and is not an isolated fixture.

## Verification checklist

- Confirm the app process starts without importing invalid modules and connects to the intended disposable DB.
- Verify the DB schema against the SQL inventory in [database.md](./database.md).
- Confirm a basic readiness endpoint exists or add one before operational deployment; currently startup's DB check is the only health signal.
- Test route auth and object ownership with two synthetic accounts.
- Test session/cookie behavior behind HTTPS and at the actual frontend origin.
- Test provider calls only with test credentials and quotas.
- Exercise Stripe webhook signing with Stripe CLI/test mode after fixing raw-body middleware.
- Never include `.env`, tokens, passwords, log records, or real user data in audit artifacts.

