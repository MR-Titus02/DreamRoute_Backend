# DreamRoute Backend Audit

**Audit date:** 2026-10-22  
**Scope:** The backend workspace as checked out in this editor, including current uncommitted files. No application source or configuration was changed for this audit.

## Executive summary

This is a Node.js 24 / Express 5 service for DreamRoute, a career-guidance application. It uses a MySQL connection pool and direct parameterized SQL, with endpoints for accounts, profiles, courses, institutions, feedback, career roadmaps, progress, analytics, login logging, contact email, OAuth, AI chat, and Stripe checkout.

The repository contains sizeable feature code, but it is not a reproducible baseline yet. There are no SQL schema files or populated migrations, no tests or test script, and the example environment file documents only a small fraction of settings the code consumes. The actual database and external services were not available for verification.

Several findings need attention before exposing this service to users:

1. Public registration accepts the `admin` role, enabling a caller to create a privileged account.
2. Institution-request approval/rejection endpoints are public; approval returns the generated password.
3. User-specific roadmap, progress, analytics, login-log, payment, and feedback operations have missing or incomplete ownership checks.
4. The Stripe webhook's route-level raw-body parser follows the application-wide JSON parser, so Stripe signature verification is expected to receive parsed rather than raw data.
5. A user action log stores the full registration request body, including the submitted password.

There are additional inconsistencies: user/course routes expose data without authentication, `/api/users/me` is shadowed by `/:id`, the refresh route's middleware expects a different token cookie than the refresh controller, and models/table usage reflect two competing roadmap designs. These are code-evidence findings, not claims about the live database.

## Project status

| Area | Audit assessment |
|---|---|
| Startup and database pool | Implemented; syntax was checked, but startup was not attempted against a live database. |
| REST routing | Many routers are mounted; some endpoints are public or inconsistently guarded. |
| Authentication | Password/JWT, password reset, refresh, Google and GitHub OAuth code exists; key flows have concrete contract mismatches and authorization risks. |
| Database model | MySQL queries are present, but no repository schema is available to verify columns, constraints, indexes, or migrations. |
| Career guidance | Two separate roadmap workflows exist; AI calls and persistence are implemented but unverified and inconsistent. |
| Integrations | OpenAI, Groq, OAuth, Gmail/Nodemailer, Cloudinary and Stripe code exists; credentials/external behavior were not tested. |
| Tests and operations | No test files, test/lint/build scripts, CI workflow, or app container were found. A MySQL-only Compose file exists. |
| Worktree | Existing modifications are present in `.gitignore`, `config/db.js`, and `server.js`, plus untracked `.env.example` and `docker-compose.yml`. These were preserved. |

## Reading order

1. [architecture.md](./architecture.md) — understand startup, module boundaries, and request flow.
2. [api-reference.md](./api-reference.md) — see every mounted route and its actual protection.
3. [authentication-security.md](./authentication-security.md) — follow the token flows and prioritize security work.
4. [database.md](./database.md) — understand the tables inferred from SQL and the absence of schema evidence.
5. [features-and-integrations.md](./features-and-integrations.md) — compare feature implementations and external dependencies.
6. [environment-setup.md](./environment-setup.md) — map configuration needs and safe local setup.
7. [code-quality-and-testing.md](./code-quality-and-testing.md) — review confirmed code-level concerns and verification status.
8. [development-roadmap.md](./development-roadmap.md) — follow the recommended recovery plan.

## Evidence and limitations

- File and line references refer to the checked-out workspace; they can shift as files change.
- `server.js` and `config/db.js` contain current worktree changes. Their current contents were analyzed, but this report does not distinguish the author's edits from earlier committed code.
- `.env` and the dated log contents were deliberately not opened or reproduced. Secret values and personal data are excluded.
- The SQL model described here is inferred from statements in controllers/models/routes. It is not a verified schema and is not asserted to match a database on this computer or elsewhere.
- The request sample `requests.rest` contains examples labeled as working, but these are historical author notes rather than test evidence. Their values are not treated as verified contracts.
- The only executable validation run was a syntax parse of 58 JavaScript files with Node.js v24.20.0. No server, database, third-party API, migration, or test suite was run.

