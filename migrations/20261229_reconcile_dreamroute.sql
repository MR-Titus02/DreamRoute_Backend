-- One-time, data-preserving reconciliation for the existing DreamRoute schema.
-- Back up the database and verify the uniqueness/orphan checks before applying.

ALTER TABLE career_roadmaps
  ADD COLUMN updated_at TIMESTAMP NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  ADD UNIQUE KEY uq_career_roadmaps_user_id (user_id),
  ADD CONSTRAINT fk_career_roadmaps_user
    FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE;

ALTER TABLE roadmap_progress
  ADD CONSTRAINT fk_roadmap_progress_user
    FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE;

ALTER TABLE roadmap_steps
  MODIFY step_id VARCHAR(255) DEFAULT NULL,
  ADD UNIQUE KEY uq_roadmap_steps_roadmap_step (roadmap_id, step_id),
  ADD KEY idx_roadmap_steps_course_id (course_id),
  ADD CONSTRAINT fk_roadmap_steps_course
    FOREIGN KEY (course_id) REFERENCES courses (id) ON DELETE SET NULL;

ALTER TABLE step_details
  MODIFY sub_id VARCHAR(255) DEFAULT NULL,
  ADD UNIQUE KEY uq_step_details_roadmap_subtask (roadmap_step_id, sub_id);

CREATE TABLE subscriptions (
  id INT NOT NULL AUTO_INCREMENT,
  user_id INT NOT NULL,
  stripe_customer_id VARCHAR(255) NOT NULL,
  stripe_subscription_id VARCHAR(255) NOT NULL,
  plan VARCHAR(50) NOT NULL,
  status VARCHAR(50) NOT NULL,
  current_period_end DATETIME NOT NULL,
  created_at TIMESTAMP NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_subscriptions_user_id (user_id),
  UNIQUE KEY uq_subscriptions_stripe_subscription_id (stripe_subscription_id),
  CONSTRAINT fk_subscriptions_user
    FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
