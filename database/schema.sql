-- KopraGrade database schema (PostgreSQL 16 / 18)
-- Schema name: kopragrade
-- Tables: users, copra_samples, copra_images, quality_classes, classification_results,
--         access_requests
-- (There is NO recommendations table. The recommendation text is created by the
--  FastAPI code from the grade, so nothing about it is stored in the database.)

CREATE SCHEMA IF NOT EXISTS kopragrade;

-- Users: farmers and buyers only (no admin).
CREATE TABLE IF NOT EXISTS kopragrade.users (
    user_id   INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    username  VARCHAR(50)  NOT NULL UNIQUE,
    password  VARCHAR(255) NOT NULL,              -- stores a bcrypt hash, never plain text
    name      VARCHAR(100) NOT NULL,
    email     VARCHAR(255) NOT NULL UNIQUE,       -- used to log in
    role      VARCHAR(10)  NOT NULL
              CONSTRAINT chk_users_role CHECK (role IN ('farmer', 'buyer')),
    contact   VARCHAR(50),
    token_version       INTEGER NOT NULL DEFAULT 0,
    reset_token_hash    VARCHAR(64),
    reset_token_expires TIMESTAMP
);

-- Existing databases created before password reset was added:
ALTER TABLE kopragrade.users ADD COLUMN IF NOT EXISTS token_version INTEGER NOT NULL DEFAULT 0;
ALTER TABLE kopragrade.users ADD COLUMN IF NOT EXISTS reset_token_hash VARCHAR(64);
ALTER TABLE kopragrade.users ADD COLUMN IF NOT EXISTS reset_token_expires TIMESTAMP;
CREATE INDEX IF NOT EXISTS ix_users_reset_token_hash ON kopragrade.users (reset_token_hash);

CREATE TABLE IF NOT EXISTS kopragrade.copra_samples (
    sample_id      INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id        INTEGER NOT NULL REFERENCES kopragrade.users(user_id),
    sample_code    VARCHAR(30) NOT NULL UNIQUE,
    date_collected DATE NOT NULL DEFAULT CURRENT_DATE
);

CREATE TABLE IF NOT EXISTS kopragrade.copra_images (
    image_id   INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    sample_id  INTEGER NOT NULL REFERENCES kopragrade.copra_samples(sample_id),
    image_path VARCHAR(255) NOT NULL,             -- example: uploaded_images/3f2a....jpg
    data       BYTEA                              -- downscaled JPEG; lets the photo survive a stateless host
);

-- Existing databases created before the data column was added:
ALTER TABLE kopragrade.copra_images ADD COLUMN IF NOT EXISTS data BYTEA;

-- The three drying-quality classes.
CREATE TABLE IF NOT EXISTS kopragrade.quality_classes (
    quality_class_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    class_name       VARCHAR(50) NOT NULL UNIQUE
                     CONSTRAINT chk_class_name
                     CHECK (class_name IN ('Well-Dried', 'Moderately Dried', 'Poorly Dried')),
    description      TEXT
);

CREATE TABLE IF NOT EXISTS kopragrade.classification_results (
    result_id        INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    image_id         INTEGER NOT NULL REFERENCES kopragrade.copra_images(image_id),
    quality_class_id INTEGER NOT NULL REFERENCES kopragrade.quality_classes(quality_class_id),
    confidence_score NUMERIC(5,2) NOT NULL
                     CONSTRAINT chk_confidence_range CHECK (confidence_score BETWEEN 0 AND 100),
    classified_at    TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP   -- always saved in UTC by the API
);

-- Buyer access permissions. A buyer starts with NO access to any farmer's records.
-- The buyer creates a row (status "pending"); only the farmer named in farmer_id may
-- approve or reject it. Only status "approved" allows the buyer to see that farmer's
-- copra samples, images and classification results. A farmer can revoke access at any
-- time (status "revoked"). The row is reused when a buyer asks again.
CREATE TABLE IF NOT EXISTS kopragrade.access_requests (
    request_id   INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    farmer_id    INTEGER NOT NULL REFERENCES kopragrade.users(user_id) ON DELETE CASCADE,
    buyer_id     INTEGER NOT NULL REFERENCES kopragrade.users(user_id) ON DELETE CASCADE,
    status       VARCHAR(10) NOT NULL DEFAULT 'pending'
                 CONSTRAINT chk_access_status
                 CHECK (status IN ('pending', 'approved', 'rejected', 'revoked')),
    message      VARCHAR(255),
    requested_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    responded_at TIMESTAMP,
    CONSTRAINT uq_access_farmer_buyer UNIQUE (farmer_id, buyer_id),
    CONSTRAINT chk_access_not_self CHECK (farmer_id <> buyer_id)
);

CREATE INDEX IF NOT EXISTS idx_samples_user  ON kopragrade.copra_samples(user_id);
CREATE INDEX IF NOT EXISTS idx_images_sample ON kopragrade.copra_images(sample_id);
CREATE INDEX IF NOT EXISTS idx_results_image ON kopragrade.classification_results(image_id);
CREATE INDEX IF NOT EXISTS idx_results_class ON kopragrade.classification_results(quality_class_id);
CREATE INDEX IF NOT EXISTS idx_results_time  ON kopragrade.classification_results(classified_at DESC);
CREATE INDEX IF NOT EXISTS idx_access_farmer ON kopragrade.access_requests(farmer_id, status);
CREATE INDEX IF NOT EXISTS idx_access_buyer  ON kopragrade.access_requests(buyer_id, status);

-- Clean-up: the earlier version of this project had a "recommendations" table.
-- It is removed on purpose. This line does nothing if the table never existed.
DROP TABLE IF EXISTS kopragrade.recommendations;
