# Architecture and project structure

## Purpose and technology

The backend appears to support DreamRoute's career-guidance web application: users can maintain profiles, explore courses/institutions, request a career roadmap, track progress, and use feedback, account, and payment features. The name and behaviors are supported by route/controller prompts and data names, not by a formal product specification.

| Concern | Evidence |
|---|---|
| Runtime / language | Node.js; JavaScript ES modules (`package.json`, `"type": "module"`). Node.js v24.20.0 was available during this audit; `engines` is not declared. |
| Web framework | Express 5.1.0 (`package.json`). |
| Architectural style | Small, feature-oriented Express application. Routers delegate to controllers; some controllers call model modules, while others issue SQL directly. There is no consistent service layer. |
| Database | MySQL via `mysql2/promise` connection pool in `config/db.js`; most persistence uses raw SQL. A lone Sequelize model is inconsistent with the active pool. |
| Main entry point | `server.js` (`package.json` main and `start` script). |
| Other runtime | Sessions/Passport for OAuth session support; JWT bearer/cookie verification for API auth. |

## Meaningful directory tree

```text
server/
|-- app.js                         # Alternate-looking CORS fragment; not the package entry point
|-- server.js                      # Middleware, router mounts, error handlers, DB-gated startup
|-- package.json                   # Runtime dependencies and start/dev scripts
|-- package-lock.json              # Locked npm dependency graph
|-- .env.example                   # Incomplete local environment template
|-- .gitignore                     # Ignores environment, logs, tools and dependencies
|-- docker-compose.yml             # MySQL-only local service and named data volume
|-- requests.rest                  # Manually authored HTTP examples; not executable tests
|-- config/
|   |-- db.js                      # MySQL pool and required DB variable checks
|   |-- passport.js                # Google/GitHub Passport strategies and user lookup/create
|   |-- aiClient.js                # OpenAI client configured but not used by app imports
|   `-- cloudinary.js              # Import-time demo upload/URL example; not imported by app
|-- routes/                        # 17 Express routers (mounted status described below)
|-- controllers/                   # Request handlers and feature logic
|-- models/                        # SQL modules plus a currently incompatible Sequelize model
|-- middlewares/                   # JWT/session auth, role check, validation, error handling, limiter
|-- utils/
|   |-- logger.js                  # Winston rotating file logs plus DB user-action logger
|   |-- sendEmail.js               # Gmail/Nodemailer template sender
|   `-- uploadToCloudinary.js      # Cloudinary upload helper
|-- tools/
|   |-- seeder.js                  # Destructive seed script; deletes rows before inserting samples
|   `-- combine.js                 # Writes a combined source dump to the current directory
|-- supabase/
|   `-- migrations/                # Present directory, no migration files found
`-- logs/                          # Rotating log files; contents intentionally not inspected
```

The inventory excludes `.git`, `node_modules`, and log contents. No frontend source is part of this workspace.

## Startup sequence

1. `npm start` runs `node server.js`; `npm run dev` runs Nodemon on the same file.
2. `server.js` imports `dotenv/config`, the database pool, Express middleware, routers, and Passport configuration. Feature modules construct OpenAI/Stripe clients at import time, so missing provider credentials may prevent module loading even before a request needs that provider.
3. Middleware order begins with cookie parsing and CORS, then Helmet, Express session, Passport, and `express.json()` (`server.js:40-78`).
4. Routers are mounted (`server.js:81-103`), then not-found/error handlers (`server.js:106-107`).
5. URL-encoded parsing is registered after routes and the terminal error handlers (`server.js:110`); it therefore does not parse form bodies for the routes above.
6. `startServer` probes the pool with `SELECT 1`; only then does it listen on `PORT` or 5000 (`server.js:112-125`). There is no retry loop or graceful shutdown handling.

`app.js` is not imported by the declared entrypoint. It references `app` without declaring or importing it, so it is not a working standalone application bootstrap.

## Important source-file responsibilities

### Routes

| File | Responsibility |
|---|---|
| `routes/auth.routes.js` | Registration, login, refresh, logout, and password-reset route/middleware composition. |
| `routes/google.js` | Google/GitHub OAuth start, callbacks, failure response, and Passport logout. |
| `routes/user.routes.js` | User listing, per-ID read/update/delete, and intended current-user/profile-complete handlers. |
| `routes/profile.routes.js` | Authenticated career-profile CRUD. |
| `routes/course.routes.js` | Public course reads and protected create/update/delete/status routes. |
| `routes/institution.routes.js` | Institution list/detail, create/update/delete, course list, and public applications. |
| `routes/admin.route.js` | Role changes and institution request review. |
| `routes/feedback.routes.js` | Public feedback reads and authenticated writes. |
| `routes/roadmap.route.js` | Normalized OpenAI roadmap generation and read. |
| `routes/career.route.js` | Separate React Flow roadmap generation and read. |
| `routes/progress.routes.js` | Roadmap progress read/upsert. |
| `routes/analytics.route.js` | Inline per-user dashboard aggregates (no separate controller). |
| `routes/chat.routes.js`, `routes/groq.routes.js` | OpenAI chatbot and Groq proxy. |
| `routes/loginLogs.routes.js` | Login-attempt logging and log retrieval. |
| `routes/contact.route.js` | Contact-form email submission. |
| `routes/payment.route.js` | Stripe checkout and webhook. |

### Controllers and persistence modules

| File | Responsibility |
|---|---|
| `controllers/auth.controller.js` | Password registration/login, token issuance/refresh/revocation, password reset. |
| `controllers/user.controller.js` | User reads/updates/deletes, current-user lookup, dormant profile-completion/image handlers. |
| `controllers/profile.controller.js` | Calls the profile model and logs profile operations. |
| `controllers/course.controller.js` | Course access rules, request handling, and action logging. |
| `controllers/institution.controller.js` | Institution catalog, institution-owner update, applications, and course lookup. |
| `controllers/admin.controller.js` | User role change and institution application approval/rejection. |
| `controllers/feedback.controller.js` | Feedback CRUD through the model. |
| `controllers/roadmap.controller.js` | AI roadmap JSON generation, normalized DB persistence, and roadmap read/list handlers. |
| `controllers/career.controller.js` | Profile-based React Flow AI roadmap generation and JSON persistence. |
| `controllers/progress.controller.js` | Roadmap progress SQL operations. |
| `controllers/chat.controller.js`, `controllers/groq.controller.js` | OpenAI chatbot and direct Groq HTTP request. |
| `controllers/loginLogs.controller.js` | Creates and reads login audit records. |
| `controllers/contact.controller.js` | Validates minimal contact fields and sends contact email. |
| `controllers/payment.controller.js` | Stripe checkout creation and webhook event persistence. |
| `models/userModel.js` | Raw SQL account lookup/create/list/update-plan methods. |
| `models/userProfileModel.js` | Raw SQL persistence for `career_profiles`, including JSON-encoded interest areas. |
| `models/courseModel.js` | Raw SQL course CRUD, institution ID lookup, and institution course listing. |
| `models/institutionModel.js` | Raw SQL institution CRUD. |
| `models/feedbackModel.js` | Raw SQL feedback CRUD. |
| `models/loginLogsModel.js` | Raw SQL login-log insert and joined reads. |
| `models/subscriptionModel.js` | Unused Sequelize subscription model that is incompatible with current imports/config. |

### Middleware, config, and utility files

| File | Responsibility |
|---|---|
| `middlewares/authMiddleware.js` | JWT extraction/verification and exact-role guard. |
| `middlewares/roleMiddlware.js` | Allows user-ID owner or admin for user resource routes; filename is misspelled. |
| `middlewares/SessionAuth.js` | Passport-session authentication check; distinct from JWT auth. |
| `middlewares/validateInputs.js`, `middlewares/validateRequest.js` | express-validator rules and validation-result response. |
| `middlewares/rateLimiter.js` | Login IP limiter only. |
| `middlewares/notFound.js`, `middlewares/errorHandler.js` | Terminal not-found forwarding and JSON error response. |
| `config/db.js` | Required DB env checks and mysql2 pool creation. |
| `config/passport.js` | OAuth strategies plus Passport serialize/deserialize handlers. |
| `config/aiClient.js` | Duplicate OpenAI client setup; not used by current modules. |
| `config/cloudinary.js` | Cloudinary demo script that uploads a demo image immediately if imported. |
| `utils/logger.js` | Winston rotating logs and DB `user_actions` writes. |
| `utils/sendEmail.js` | Gmail/Nodemailer email templates; catches delivery failures internally. |
| `utils/uploadToCloudinary.js` | Cloudinary file-upload helper and successful-upload local-file cleanup. |
| `tools/seeder.js` | Destructive sample-data script; not a migration or safe default bootstrap. |
| `tools/combine.js` | Generates a combined source text file in the current directory. |

## Actual module relationships

```mermaid
flowchart TD
    CLI["npm start / npm run dev"] --> S["server.js"]
    S --> ENV["dotenv/config"]
    S --> MW["cookie-parser, CORS, Helmet, express-session, Passport, express.json"]
    S --> R["Mounted routers"]
    S --> DB["config/db.js: mysql2 pool"]
    R --> C["controllers/*"]
    C --> M["models/* (where used)"]
    C --> DB
    M --> DB
    C --> INT["OpenAI / Groq HTTP / Stripe / Gmail"]
    C --> LOG["utils/logger.js"]
    C --> FILE["Cloudinary helper (currently no routed upload handler)"]
    DB --> MYSQL["MySQL database"]
    R --> ERR["notFound.js -> errorHandler.js"]
```

### Layering caveats

- Controllers sometimes call model modules (`course`, `feedback`, `institution`, `profile`) and sometimes contain SQL themselves (`auth`, `admin`, `career`, `roadmap`, `progress`, `payment`).
- `models/subscriptionModel.js` is written for Sequelize, but imports the default export from `config/db.js` (a mysql2 pool) and imports a default `User` from `userModel.js` (which has no default export). It is not imported by the app; importing it is expected to fail.
- `config/aiClient.js` duplicates OpenAI construction performed in controllers and is not used by app imports.
- `config/cloudinary.js` runs a demo remote upload immediately if imported. Runtime upload code is instead configured in `utils/uploadToCloudinary.js`.

## Middleware and routing order

| Order | Middleware / route group | Effect |
|---|---|---|
| 1 | `cookieParser()` | Makes cookie values available to auth handlers. |
| 2 | CORS | Allows the hard-coded `http://localhost:5173` origin with credentials. |
| 3 | Helmet | Sets security headers with custom CSP directives. |
| 4 | `express-session` | Uses `SESSION_SECRET`; defaults to Express's in-memory store, unsuitable for durable multi-process production sessions. Cookie is configured `secure: false`. |
| 5 | Passport initialize/session | Enables OAuth strategies and session user serialization. |
| 6 | `express.json()` | Parses JSON bodies globally. This precedes the payment route's raw-body parser. |
| 7 | Mounted feature routers | Endpoint-specific middleware runs inside each router. |
| 8 | `notFound`, `errorHandler` | Unmatched routes become errors; terminal JSON error response. |
| 9 | `express.urlencoded()` | Too late for mounted route handlers. |

There is no centralized request logging or audit middleware. Selected controllers explicitly insert user action rows; login attempts are separately inserted into `login_logs`; Winston writes application logs to console and rotating files.

## Representative request lifecycle

The course creation endpoint illustrates route → auth → controller → model → database:

```mermaid
sequenceDiagram
    participant Client
    participant Express as server.js / Express
    participant JWT as verifyToken
    participant Controller as createCourse
    participant Model as courseModel.createCourse
    participant DB as MySQL pool
    Client->>Express: POST /api/courses (JSON, Bearer token)
    Express->>JWT: Route middleware
    JWT->>JWT: Verify JWT_SECRET; set req.user
    JWT-->>Controller: Continue if valid
    Controller->>Controller: Check required values and admin/institution role
    Controller->>Model: Insert title, description, institution_id, duration, price, status
    Model->>DB: Parameterized INSERT INTO courses
    DB-->>Model: insertId
    Model-->>Controller: courseId
    Controller-->>Client: 201 { message, courseId }
```

The endpoint does not apply an express-validator schema, and its effective authorization depends on JWT claims matching the user's institution record. Other routes have materially different or missing middleware; see [api-reference.md](./api-reference.md).

## Router mounting inventory

All routers under `routes/` are imported and mounted, with the exception of no hidden omission among the 17 discovered files:

| Router | Mount in `server.js` | Note |
|---|---|---|
| `auth.routes.js` | `/api/auth` | |
| `user.routes.js` | `/api/users` | `/me` is shadowed by `/:id`. |
| `course.routes.js` | `/api/courses` | |
| `institution.routes.js` | `/api/institutions` | |
| `admin.route.js` | `/api/admin` | Three institution-request routes lack auth middleware. |
| `feedback.routes.js` | `/api/feedbacks` | |
| `roadmap.route.js` | `/api/roadmap` | Separate normalized roadmap implementation. |
| `profile.routes.js` | `/api/profile` | |
| `groq.routes.js` | `/api/groq` | |
| `google.js` | `/auth` | Google and GitHub OAuth. |
| `loginLogs.routes.js` | `/api/login-logs` | |
| `analytics.route.js` | `/api/analytics` | |
| `career.route.js` | `/api/career` | Separate AI roadmap implementation. |
| `chat.routes.js` | `/api` | Produces `/api/chat`. |
| `progress.routes.js` | `/api/progress` | |
| `contact.route.js` | `/api/contact` | |
| `payment.route.js` | `/api/payment` | Webhook raw-body ordering issue. |

No route mounts `getAllRoadmaps`, `completeProfile`, or `uploadProfileImage`. The `app.js` fragment and commented checkout/Stripe mounts are not active.
