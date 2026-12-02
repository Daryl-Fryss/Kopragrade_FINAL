# Entity Relationship Diagram (ERD)

![KopraGrade ERD](erd.png)

The diagram is generated from the real schema, not drawn by hand. Regenerate it with:

```
python docs/generate_erd.py
```

(`Pillow` is already installed in `backend/.venv`.)

## Mermaid source

```mermaid
erDiagram
    USERS ||--o{ COPRA_SAMPLES : owns
    USERS ||--o{ ACCESS_REQUESTS : "farmer_id (owner)"
    USERS ||--o{ ACCESS_REQUESTS : "buyer_id (requester)"
    COPRA_SAMPLES ||--o{ COPRA_IMAGES : contains
    COPRA_IMAGES ||--o{ CLASSIFICATION_RESULTS : produces
    QUALITY_CLASSES ||--o{ CLASSIFICATION_RESULTS : labels

    USERS {
        int user_id PK
        varchar username UK
        varchar password "bcrypt hash"
        varchar name
        varchar email UK
        varchar role "farmer | buyer"
        varchar contact
        int token_version
        varchar reset_token_hash
        timestamp reset_token_expires
    }
    COPRA_SAMPLES {
        int sample_id PK
        int user_id FK
        varchar sample_code UK
        date date_collected
    }
    COPRA_IMAGES {
        int image_id PK
        int sample_id FK
        varchar image_path
        bytea data "downscaled JPEG"
    }
    QUALITY_CLASSES {
        int quality_class_id PK
        varchar class_name UK
        text description
    }
    CLASSIFICATION_RESULTS {
        int result_id PK
        int image_id FK
        int quality_class_id FK
        numeric confidence_score
        timestamp classified_at
    }
    ACCESS_REQUESTS {
        int request_id PK
        int farmer_id FK
        int buyer_id FK
        varchar status "pending | approved | rejected | revoked"
        varchar message
        timestamp requested_at
        timestamp responded_at
    }
```

## Relationships

| Parent | Child | Cardinality | Foreign key | Meaning |
|---|---|---|---|---|
| `users` | `copra_samples` | 1 : N | `copra_samples.user_id` | A farmer owns many samples. A buyer's own scans also use this row, with the buyer as the owner. |
| `users` | `access_requests` | 1 : N | `access_requests.farmer_id` | Requests addressed to a farmer. |
| `users` | `access_requests` | 1 : N | `access_requests.buyer_id` | Requests sent by a buyer. |
| `copra_samples` | `copra_images` | 1 : N | `copra_images.sample_id` | A sample can keep one or more photos. The app saves one photo per grading. |
| `copra_images` | `classification_results` | 1 : N | `classification_results.image_id` | The model can produce one result for each stored image. |
| `quality_classes` | `classification_results` | 1 : N | `classification_results.quality_class_id` | Every result points at one of the three official grades. |

`access_requests` has **two** foreign keys to `users`. The unique pair
`(farmer_id, buyer_id)` means one row per farmer/buyer relationship; the row is reused when a
buyer asks again, and `status` records the current decision. A check constraint
`farmer_id <> buyer_id` prevents a user from requesting access to themselves.

## What is deliberately *not* in the database

- **No `recommendations` table.** The recommendation sentence is produced by
  `backend/app/services/grading_rules.py` from the grade. Storing it would duplicate text that can
  change without changing the historical record.
- **No `buyer_permissions` table.** An earlier version of the diagram showed one. The final design
  uses `access_requests` for the whole permission lifecycle (`pending`, `approved`, `rejected`,
  `revoked`), so the extra table was removed. The current ERD matches `database/schema.sql`.
- **No admin role.** `users.role` is restricted to `farmer` or `buyer`.

## Constraints that protect the data

| Constraint | Table | Why it exists |
|---|---|---|
| `chk_users_role` | `users` | Only `farmer` and `buyer` are valid roles. |
| `chk_class_name` | `quality_classes` | Only the three official drying grades can exist. |
| `chk_confidence_range` | `classification_results` | Confidence is always 0–100. |
| `chk_access_status` | `access_requests` | Status is one of `pending`, `approved`, `rejected`, `revoked`. |
| `chk_access_not_self` | `access_requests` | A user cannot request access to their own records. |
| `uq_access_farmer_buyer` | `access_requests` | One relationship row per farmer/buyer pair. |
| Unique `email`, `username`, `sample_code` | `users`, `copra_samples` | Login and sample identifiers stay unique. |
| Foreign keys | all child tables | No orphan sample, image, result or request. |

## Indexes

`database/schema.sql` creates indexes for the access paths used by the API:

| Index | Columns | Used for |
|---|---|---|
| `idx_samples_user` | `copra_samples(user_id)` | A farmer's history. |
| `idx_images_sample` | `copra_images(sample_id)` | Loading a sample's photo. |
| `idx_results_image` | `classification_results(image_id)` | Result for an image. |
| `idx_results_class` | `classification_results(quality_class_id)` | Grade filters and counts. |
| `idx_results_time` | `classification_results(classified_at DESC)` | Newest-first history. |
| `idx_access_farmer` | `access_requests(farmer_id, status)` | Farmer's incoming/approved list. |
| `idx_access_buyer` | `access_requests(buyer_id, status)` | Buyer's outgoing/approved list. |
| `ix_users_reset_token_hash` | `users(reset_token_hash)` | Password-reset lookup. |

The advanced objects in `database/advanced.sql` add two views (`v_grading_details`,
`v_access_summary`), a function (`fn_grade_counts`), a stored procedure
(`sp_approve_access`) and a trigger that protects the reference grades.
