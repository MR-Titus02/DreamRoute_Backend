# Database and data model

## Verified local database state

The application uses a MySQL `mysql2/promise` pool. The local `dreamroute` database was inspected on MySQL 8.0.42 after a full pre-migration backup was made outside the repository. No user-row values were read for this review. The original workspace had no SQL baseline or populated migrations; `supabase/migrations/` is empty and the application does not use Supabase. The post-reconciliation, schema-only baseline is `schema/dreamroute.mysql.sql`; the one-time migration for the existing database is `migrations/20261229_reconcile_dreamroute.sql`.

Before that migration, the database contained 15 application tables and 18 `pma__*` phpMyAdmin metadata tables. All expected application tables except `subscriptions` existed. The phpMyAdmin tables are not application data and were left untouched. Schema details below are verified against the database after applying the migration; findings explicitly marked as code behavior are from source inspection.

The checked-in `tools/seeder.js` (the `tools/` directory is ignored by `.gitignore`) deletes existing feedback/course/institution/user rows before seeding sample records. It was inspected but not run.

## Table inventory inferred from application SQL

| Table | Apparent purpose / observed columns | Key / relationship evidence | Reads and writes | Confidence and consistency |
|---|---|---|---|---|
| `users` | Accounts; verified `id`, `name`, `email`, `password`, `role`, `plan`, `created_at`, `isProfileComplete`, `refresh_token`, `reset_token`, `reset_token_expires`. | `id` primary key; `email` unique. Password is nullable for OAuth. | Auth, OAuth, user controllers/model, admin, payments, roadmaps, logs. | Verified. Career attributes belong in `career_profiles`, not `users`. |
| `institutions` | Institution catalog/account; verified `id`, `user_id`, `name`, `email`, `description`, `address`, `created_at`. | Non-unique `user_id` references `users.id`; `id` is referenced by `courses.institution_id`. | Auth, admin, institution controller/model, courses, roadmaps. | Verified. Admin routes can associate multiple institution records with an admin user. There is no `phone` column or phone field in the settings UI. |
| `courses` | Catalog; `id`, `title`, `description`, `institution_id`, `duration`, `price`, `status`, `created_at`. | `institution_id` appears intended to refer to institutions.id. | Course controller/model, institutions, roadmaps, analytics not directly. | Strong references. Course model incorrectly joins `courses.institution_id` directly to `users.id`. |
| `feedbacks` | User/course/institution ratings; `id`, `user_id`, `course_id`, `institution_id`, `message`, `rating` inferred. | Foreign keys not confirmed. `user_id` used for analytics. | Feedback model/controller, analytics, seeder. | Strong references; REST example field names differ from controller contract. |
| `login_logs` | Auth attempt audit; `user_id`, `ip_address`, `user_agent`, `status`, `created_at` implied. | `user_id` can be null because failed unknown-user login writes null; model joins users with inner join. | Auth controller, login log controller/model. | Strong evidence; nullability and FK behavior unknown. |
| `institution_requests` | Institution application queue; `id`, `name`, `email`, `description`, `address`, `status`, `created_at`. | No user relation until approval creates a user/institution. | Institution request controller, admin controller. | Strong SQL references, no schema. |
| `career_profiles` | Student career input; `user_id`, `full_name`, `email`, `dob`, `gender`, `location`, `preferred_career`, `interest_areas`, goals, `dream_company`, `education_level`, `study_language`, `budget`, `experience`, `certifications`, `age`. | `user_id` used to look up account. | `userProfileModel`, career roadmap generation. | Strong references; JSON storage/column type unknown. |
| `roadmaps` | Conventional roadmap parent; `id`, `user_id`, `career`, `created_at`. | User relation and parent for roadmap steps. | Roadmap controller, career generation, analytics. | Strong SQL evidence; multiple rows are supported by latest-roadmap query. |
| `roadmap_steps` | Steps under normalized roadmap; verified `id`, `roadmap_id`, `step_id`, `label`, `description`, `estimated_time`, `course_id`. | `roadmap_id` references roadmaps; optional `course_id` references courses. `(roadmap_id, step_id)` is unique. `step_id` is now `VARCHAR(255)`. | Roadmap controller, analytics. | Verified; ID column widened without changing existing values. |
| `step_details` | Subtasks; verified `id`, `roadmap_step_id`, `sub_id`, `label`, `description`. | `roadmap_step_id` references roadmap_steps; `(roadmap_step_id, sub_id)` is unique. `sub_id` is now `VARCHAR(255)`. | Roadmap controller. | Verified; ID column widened without changing existing values. |
| `career_roadmaps` | Separate JSON/React Flow roadmap store; verified `id`, `user_id`, `career`, `type`, `content`, `created_at`, `updated_at`. | `user_id` now references users and is unique; account deletion cascades. | Career controller. | Verified; one existing row had no duplicate or orphan user before migration. |
| `roadmap_progress` | Step progress; verified `user_id`, `step_id`, `status`, `updated_at`. | Unique `(user_id, step_id)`; `user_id` now references users and cascades on account deletion. | Progress controller. | Verified; status enum matches the roadmap UI values. |
| `user_courses_viewed` | Viewed-course analytics; `user_id`, `course_id`. | User/course relationship inferred from count. | Analytics route only. | Referenced; no write path found in this workspace. |
| `user_activity` | Last-active analytics; `user_id`, `last_active`. | User relation inferred. | Analytics route only. | Referenced; no write path found. |
| `user_actions` | Audit/action trail; `user_id`, `action`, `details`. | User relation assumed; logger passes null for registration failure. | `utils/logger.js` and many controllers. | Strong SQL evidence; details may contain secrets because callers serialize complete request bodies. |
| `subscriptions` | Stripe subscription state; created by the reconciliation migration with `user_id`, `stripe_customer_id`, `stripe_subscription_id`, `plan`, `status`, `current_period_end`, timestamps. | Unique `user_id` and `stripe_subscription_id`; `user_id` references users and cascades on account deletion. | Payment webhook controller. | Verified schema; table is new and contains no historical subscription records. |

## Relationship sketch

Foreign keys and delete behavior were verified from MySQL metadata. Dashed edges describe application joins that do not have a corresponding foreign key.

```mermaid
erDiagram
    USERS ||--o{ INSTITUTIONS : "user_id"
    USERS ||--o{ COURSES : "institution_id join is currently direct-to-user (incorrect/inconsistent)"
    INSTITUTIONS ||--o{ COURSES : "institution_id intended by controller logic"
    USERS ||--o{ FEEDBACKS : "user_id"
    COURSES ||--o{ FEEDBACKS : "course_id"
    INSTITUTIONS ||--o{ FEEDBACKS : "institution_id"
    USERS o|--o{ LOGIN_LOGS : "nullable user_id"
    USERS ||--o| CAREER_PROFILES : "user_id unique"
    USERS ||--o{ ROADMAPS : "user_id"
    ROADMAPS ||--o{ ROADMAP_STEPS : "roadmap_id"
    ROADMAP_STEPS ||--o{ STEP_DETAILS : "roadmap_step_id"
    COURSES o|--o{ ROADMAP_STEPS : "course_id"
    USERS ||--o| CAREER_ROADMAPS : "user_id unique"
    USERS ||--o{ ROADMAP_PROGRESS : "user_id"
    USERS ||--o{ USER_COURSES_VIEWED : "user_id"
    COURSES ||--o{ USER_COURSES_VIEWED : "course_id"
    USERS ||--o{ USER_ACTIVITY : "user_id"
    USERS ||--o{ USER_ACTIONS : "user_id (nullable use in code)"
    USERS ||--o| SUBSCRIPTIONS : "user_id unique"
    INSTITUTION_REQUESTS {
        int id
        string name
        string email
        string status
    }
```

The Mermaid relationship between users and courses is deliberately annotated as a current incorrect join: `models/courseModel.js:19-20,38-39` joins `c.institution_id = u.id`, while course creation/authorization treats it as an institution record ID. The database FK confirms the intended relation is `courses.institution_id` to `institutions.id`; the model join still needs correction.

## Mismatches and data integrity risks

1. **No original schema baseline.** A verified post-reconciliation baseline now exists, but it does not recreate the pre-migration history. The full pre-migration data dump is kept outside the repository.
2. **Course ownership join.** Course list/detail model joins course institution IDs to user IDs, while the create path uses `institutions.id`; institution names/roles can be wrong or missing.
3. **Two roadmap stores.** `/api/roadmap` writes normalized `roadmaps`, `roadmap_steps`, `step_details`; `/api/career` reads `roadmaps` for the career value but writes generated JSON into `career_roadmaps`. No synchronization is implemented.
4. **Profile data source mismatch.** The normalized roadmap controller now reads demographics and goals from `career_profiles`, matching the profile model and actual schema.
5. **Subscription model mismatch.** The database table now matches webhook snake_case columns, but `models/subscriptionModel.js` still describes a Sequelize model while the active DB config exports a mysql2 pool. It is not used by current routes and should be removed or rewritten before future use.
6. **Institution shape mismatch.** The settings UI and database have no phone field; the update route no longer requires one.
7. **Login logs nullability.** The verified schema allows nullable `login_logs.user_id`, matching failed-login behavior.
8. **Roadmap persistence lacks transaction handling.** A failure midway through inserts can leave a parent/partial steps in the database.
9. **Career roadmap upsert.** A unique user key now prevents duplicates, but the controller still uses a check-then-write sequence and should handle concurrent duplicate-key conflicts.
10. **Payment flow still needs a broader review.** Subscription period persistence now uses the Stripe subscription period end, and the raw webhook parser runs before JSON parsing. Checkout still trusts client-supplied user/price data and needs authentication and server-side price selection before production use.
11. **Seeder is destructive and not a schema fixture.** It deletes existing feedback/course/institution/user rows before seeding. Do not run it against this database.

## Safe next step

The existing database is backed up, the verified reconciliation migration is applied, and a schema-only baseline is available for clean installs. Keep the data backup private and outside version control. An automated migration runner is still needed; do not run `tools/seeder.js` against this data.
