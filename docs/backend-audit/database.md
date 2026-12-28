# Database and data model

## Ground truth available in this workspace

The active code creates a MySQL `mysql2/promise` pool in `config/db.js`. No `.sql` schema, populated migration, or ORM synchronization file was found. `supabase/migrations/` exists but contains zero files; the application does not import a Supabase client. Therefore, all tables and relationships below are **inferred from SQL references**, not verified against a running database. No database connection or data inspection was attempted.

The checked-in `tools/seeder.js` (the `tools/` directory is ignored by `.gitignore`) deletes existing feedback/course/institution/user rows before seeding sample records. It was inspected but not run.

## Table inventory inferred from application SQL

| Table | Apparent purpose / observed columns | Key / relationship evidence | Reads and writes | Confidence and consistency |
|---|---|---|---|---|
| `users` | Accounts; observed `id`, `name`, `email`, `password`, `role`, `plan`, `created_at`, `isProfileComplete`, `refresh_token`, `reset_token`, `reset_token_expires`. Roadmap code also reads `age`, `educationLevel`, `location`, `skills`, `careerGoal`, `budget`, `dreamCompany`. | `id` is used as account identifier; other constraints unknown. | Auth, OAuth, user controllers/model, admin, payments, roadmaps, logs. | Strong SQL evidence; inconsistent profile fields and no schema verification. |
| `institutions` | Institution catalog/account; observed `id`, `user_id`, `name`, `email`, `description`, `address`; some logic assumes `phone`. | `user_id` joins to users; institution `id` is used as course `institution_id` by role logic. | Auth, admin, institution controller/model, courses, roadmaps. | Strong references; the role-change code inserts only `user_id`, other field requirements unknown. |
| `courses` | Catalog; `id`, `title`, `description`, `institution_id`, `duration`, `price`, `status`, `created_at`. | `institution_id` appears intended to refer to institutions.id. | Course controller/model, institutions, roadmaps, analytics not directly. | Strong references. Course model incorrectly joins `courses.institution_id` directly to `users.id`. |
| `feedbacks` | User/course/institution ratings; `id`, `user_id`, `course_id`, `institution_id`, `message`, `rating` inferred. | Foreign keys not confirmed. `user_id` used for analytics. | Feedback model/controller, analytics, seeder. | Strong references; REST example field names differ from controller contract. |
| `login_logs` | Auth attempt audit; `user_id`, `ip_address`, `user_agent`, `status`, `created_at` implied. | `user_id` can be null because failed unknown-user login writes null; model joins users with inner join. | Auth controller, login log controller/model. | Strong evidence; nullability and FK behavior unknown. |
| `institution_requests` | Institution application queue; `id`, `name`, `email`, `description`, `address`, `status`, `created_at`. | No user relation until approval creates a user/institution. | Institution request controller, admin controller. | Strong SQL references, no schema. |
| `career_profiles` | Student career input; `user_id`, `full_name`, `email`, `dob`, `gender`, `location`, `preferred_career`, `interest_areas`, goals, `dream_company`, `education_level`, `study_language`, `budget`, `experience`, `certifications`, `age`. | `user_id` used to look up account. | `userProfileModel`, career roadmap generation. | Strong references; JSON storage/column type unknown. |
| `roadmaps` | Conventional roadmap parent; `id`, `user_id`, `career`, `created_at`. | User relation and parent for roadmap steps. | Roadmap controller, career generation, analytics. | Strong SQL evidence; multiple rows are supported by latest-roadmap query. |
| `roadmap_steps` | Steps under normalized roadmap; `id`, `roadmap_id`, `step_id`, `label`, `description`, `estimated_time`, `course_id`. | `roadmap_id` references roadmaps; `course_id` likely references courses. | Roadmap controller, analytics. | Strong SQL evidence; unique `step_id` scope unknown. |
| `step_details` | Subtasks; `roadmap_step_id`, `sub_id`, `label`, `description`. | `roadmap_step_id` references roadmap_steps. | Roadmap controller. | Strong SQL evidence; uniqueness/order constraints unknown. |
| `career_roadmaps` | Separate JSON/React Flow roadmap store; `user_id`, `content`, `career`, `updated_at`. | User relation; upsert behavior is implemented as select-then-update/insert. | Career controller. | Strong references but no transaction or unique-key evidence. |
| `roadmap_progress` | Step progress; `user_id`, `step_id`, `status`. | `INSERT ... ON DUPLICATE KEY UPDATE` assumes a unique key, likely user/step pair; no DDL confirms it. | Progress controller. | Strong SQL evidence; constraints and status domain unknown. |
| `user_courses_viewed` | Viewed-course analytics; `user_id`, `course_id`. | User/course relationship inferred from count. | Analytics route only. | Referenced; no write path found in this workspace. |
| `user_activity` | Last-active analytics; `user_id`, `last_active`. | User relation inferred. | Analytics route only. | Referenced; no write path found. |
| `user_actions` | Audit/action trail; `user_id`, `action`, `details`. | User relation assumed; logger passes null for registration failure. | `utils/logger.js` and many controllers. | Strong SQL evidence; details may contain secrets because callers serialize complete request bodies. |
| `subscriptions` | Stripe subscription state; observed snake_case columns `user_id`, `stripe_customer_id`, `stripe_subscription_id`, `plan`, `status`, `current_period_end`. | `user_id` references users; SQL expects duplicate-key conflict on an unknown unique index. | Payment webhook controller. | Strong SQL evidence; Sequelize model describes different camelCase columns. |

## Relationship sketch

Dashed edges indicate a relationship inferred from query usage only; no DDL was available to confirm foreign keys or delete behavior.

```mermaid
erDiagram
    USERS ||--o{ INSTITUTIONS : "user_id (inferred)"
    USERS ||--o{ COURSES : "institution_id join is currently direct-to-user (incorrect/inconsistent)"
    INSTITUTIONS ||--o{ COURSES : "institution_id intended by controller logic"
    USERS ||--o{ FEEDBACKS : "user_id"
    COURSES ||--o{ FEEDBACKS : "course_id"
    INSTITUTIONS ||--o{ FEEDBACKS : "institution_id"
    USERS o|--o{ LOGIN_LOGS : "nullable user_id"
    USERS ||--o{ CAREER_PROFILES : "user_id"
    USERS ||--o{ ROADMAPS : "user_id"
    ROADMAPS ||--o{ ROADMAP_STEPS : "roadmap_id"
    ROADMAP_STEPS ||--o{ STEP_DETAILS : "roadmap_step_id"
    COURSES o|--o{ ROADMAP_STEPS : "course_id"
    USERS ||--o{ CAREER_ROADMAPS : "user_id"
    USERS ||--o{ ROADMAP_PROGRESS : "user_id"
    USERS ||--o{ USER_COURSES_VIEWED : "user_id"
    COURSES ||--o{ USER_COURSES_VIEWED : "course_id"
    USERS ||--o{ USER_ACTIVITY : "user_id"
    USERS ||--o{ USER_ACTIONS : "user_id (nullable use in code)"
    USERS ||--o{ SUBSCRIPTIONS : "user_id"
    INSTITUTION_REQUESTS {
        int id
        string name
        string email
        string status
    }
```

The Mermaid relationship between users and courses is deliberately annotated as a current incorrect join: `models/courseModel.js:19-20,38-39` joins `c.institution_id = u.id`, while course creation/authorization treats it as an institution record ID. The intended institution relation is inferred from `controllers/course.controller.js` and `models/institutionModel.js`, not confirmed by DDL.

## Mismatches and data integrity risks

1. **No schema baseline.** Every column type, nullability, default, index, unique constraint, and FK remains unknown. In particular, `ON DUPLICATE KEY UPDATE` for progress/subscriptions depends on unknown unique keys.
2. **Course ownership join.** Course list/detail model joins course institution IDs to user IDs, while the create path uses `institutions.id`; institution names/roles can be wrong or missing.
3. **Two roadmap stores.** `/api/roadmap` writes normalized `roadmaps`, `roadmap_steps`, `step_details`; `/api/career` reads `roadmaps` for the career value but writes generated JSON into `career_roadmaps`. No synchronization is implemented.
4. **Profile data source mismatch.** The detailed profile model stores `career_profiles.education_level`, etc. The normalized roadmap controller reads career goals and demographics from `users` using camelCase column names that are not otherwise written by account/profile code.
5. **Subscription model mismatch.** `models/subscriptionModel.js` describes camelCase `userId` / `stripeCustomerId` / `currentPeriodEnd` and Sequelize associations; webhook SQL uses snake_case `user_id`, `stripe_customer_id`, `current_period_end`. The active DB config is a mysql2 pool, not Sequelize.
6. **Registration/user fields differ.** Auth registration inserts `plan` but not `isProfileComplete`; `createUser` model expects both `isProfileComplete` and `plan`; OAuth sets `password: null`. Whether database defaults and null constraints support these variants is unknown.
7. **Institution shape differs by path.** Role promotion inserts only `user_id`; institution approval inserts name/email/description/address; institution APIs validate phone on update, while the controller does not update it.
8. **Login logs may require nullable user IDs.** The login handler explicitly inserts null for unknown accounts; schema must allow it. The join in `loginLogsModel.js` hides rows without a matching user.
9. **Roadmap persistence lacks transaction handling.** A failure midway through inserts can leave a parent/partial steps in the database.
10. **Non-atomic career roadmap upsert.** It checks then inserts/updates without transaction or evidence of a unique constraint, so concurrent requests can create duplicates.
11. **Seeder is destructive and not a schema fixture.** It deletes rows from several tables without transaction and inserts reduced course rows lacking duration/price. Do not run against any valuable database.

## Safe next step

Before relying on any data behavior, obtain a sanitized schema export from the intended development database or restore the original migration source. Compare its table/column definitions with every query above, then add versioned migration files. Do not run `tools/seeder.js` until it is rewritten as an explicitly disposable, isolated test fixture.

