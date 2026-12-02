-- KopraGrade reporting queries used for the IT 108 demonstration.
-- These are read-only examples of joins, subqueries, CTEs, aggregates and window functions.
-- Run them in psql or pgAdmin; they do not change any data.

-- 1) JOIN: one row per grading, with the sample owner and the grade name.
SELECT
    s.sample_code,
    u.name AS farmer_name,
    q.class_name AS grade,
    r.confidence_score,
    r.classified_at
FROM kopragrade.classification_results AS r
JOIN kopragrade.copra_images AS i ON i.image_id = r.image_id
JOIN kopragrade.copra_samples AS s ON s.sample_id = i.sample_id
JOIN kopragrade.users AS u ON u.user_id = s.user_id
JOIN kopragrade.quality_classes AS q ON q.quality_class_id = r.quality_class_id
ORDER BY r.classified_at DESC
LIMIT 20;

-- 2) SUBQUERY: farmers who have at least one approved buyer.
SELECT u.user_id, u.name
FROM kopragrade.users AS u
WHERE u.role = 'farmer'
  AND EXISTS (
      SELECT 1
      FROM kopragrade.access_requests AS ar
      WHERE ar.farmer_id = u.user_id
        AND ar.status = 'approved'
  )
ORDER BY u.name;

-- 3) CTE: monthly grade totals for one farmer (replace 1 with a real user_id).
WITH monthly AS (
    SELECT
        date_trunc('month', r.classified_at) AS month,
        q.class_name AS grade,
        count(*) AS total
    FROM kopragrade.classification_results AS r
    JOIN kopragrade.copra_images AS i ON i.image_id = r.image_id
    JOIN kopragrade.copra_samples AS s ON s.sample_id = i.sample_id
    JOIN kopragrade.quality_classes AS q ON q.quality_class_id = r.quality_class_id
    WHERE s.user_id = 1
    GROUP BY 1, 2
)
SELECT month, grade, total
FROM monthly
ORDER BY month DESC, grade;

-- 4) WINDOW FUNCTION: rank each farmer's samples by confidence.
SELECT
    u.name AS farmer_name,
    s.sample_code,
    r.confidence_score,
    rank() OVER (
        PARTITION BY s.user_id
        ORDER BY r.confidence_score DESC
    ) AS confidence_rank
FROM kopragrade.classification_results AS r
JOIN kopragrade.copra_images AS i ON i.image_id = r.image_id
JOIN kopragrade.copra_samples AS s ON s.sample_id = i.sample_id
JOIN kopragrade.users AS u ON u.user_id = s.user_id
ORDER BY u.name, confidence_rank;

-- 5) AGGREGATE WITH FILTER: access-request counters per farmer.
SELECT
    u.user_id,
    u.name,
    count(*) FILTER (WHERE ar.status = 'pending')  AS pending,
    count(*) FILTER (WHERE ar.status = 'approved') AS approved,
    count(*) FILTER (WHERE ar.status = 'rejected') AS rejected,
    count(*) FILTER (WHERE ar.status = 'revoked')  AS revoked
FROM kopragrade.users AS u
LEFT JOIN kopragrade.access_requests AS ar ON ar.farmer_id = u.user_id
WHERE u.role = 'farmer'
GROUP BY u.user_id, u.name
ORDER BY u.name;

-- 6) Query plan used in docs/query_optimization.md.
EXPLAIN (ANALYZE, BUFFERS)
SELECT s.sample_code, q.class_name, r.confidence_score, r.classified_at
FROM kopragrade.classification_results AS r
JOIN kopragrade.copra_images AS i ON i.image_id = r.image_id
JOIN kopragrade.copra_samples AS s ON s.sample_id = i.sample_id
JOIN kopragrade.quality_classes AS q ON q.quality_class_id = r.quality_class_id
WHERE s.user_id = 1
  AND q.class_name = 'Well-Dried'
ORDER BY r.classified_at DESC
LIMIT 20;
