-- KopraGrade advanced database objects.
--
-- Run after schema.sql and seed.sql. db_setup.py executes this file automatically,
-- and it is safe to run more than once.
--
-- What this file demonstrates for IT 108:
--   * views              -> v_grading_details, v_access_summary
--   * function           -> fn_grade_counts(user_id)
--   * stored procedure   -> sp_approve_access(request_id, farmer_id)
--   * trigger            -> quality_classes reference rows cannot be changed or deleted
--   * joins/subqueries/CTEs are shown in database/queries.sql

-- --------------------------------------------------------------------------- views
CREATE OR REPLACE VIEW kopragrade.v_grading_details AS
SELECT
    r.result_id,
    s.sample_code,
    s.date_collected,
    s.user_id,
    u.name AS farmer_name,
    u.role AS owner_role,
    q.class_name AS grade,
    r.confidence_score,
    r.classified_at,
    i.image_path
FROM kopragrade.classification_results AS r
JOIN kopragrade.copra_images AS i ON i.image_id = r.image_id
JOIN kopragrade.copra_samples AS s ON s.sample_id = i.sample_id
JOIN kopragrade.users AS u ON u.user_id = s.user_id
JOIN kopragrade.quality_classes AS q ON q.quality_class_id = r.quality_class_id;

CREATE OR REPLACE VIEW kopragrade.v_access_summary AS
SELECT
    u.user_id AS farmer_id,
    u.name AS farmer_name,
    count(*) FILTER (WHERE ar.status = 'pending')::bigint AS pending_requests,
    count(*) FILTER (WHERE ar.status = 'approved')::bigint AS approved_buyers
FROM kopragrade.users AS u
LEFT JOIN kopragrade.access_requests AS ar ON ar.farmer_id = u.user_id
WHERE u.role = 'farmer'
GROUP BY u.user_id, u.name;

-- ----------------------------------------------------------------------- function
-- Same numbers the web dashboard shows, but calculated inside PostgreSQL.
CREATE OR REPLACE FUNCTION kopragrade.fn_grade_counts(p_user_id integer)
RETURNS TABLE (grade varchar, total bigint)
LANGUAGE sql
STABLE
AS $$
    SELECT q.class_name, count(*)
    FROM kopragrade.classification_results AS r
    JOIN kopragrade.copra_images AS i ON i.image_id = r.image_id
    JOIN kopragrade.copra_samples AS s ON s.sample_id = i.sample_id
    JOIN kopragrade.quality_classes AS q ON q.quality_class_id = r.quality_class_id
    WHERE s.user_id = p_user_id
    GROUP BY q.class_name
    ORDER BY q.class_name;
$$;

-- ---------------------------------------------------------------------- procedure
-- Approves one pending request, but only for the farmer it belongs to.
CREATE OR REPLACE PROCEDURE kopragrade.sp_approve_access(
    p_request_id integer,
    p_farmer_id integer
)
LANGUAGE plpgsql
AS $$
BEGIN
    UPDATE kopragrade.access_requests
    SET status = 'approved', responded_at = CURRENT_TIMESTAMP
    WHERE request_id = p_request_id
      AND farmer_id = p_farmer_id
      AND status = 'pending';

    IF NOT FOUND THEN
        RAISE EXCEPTION
            'Request % is not a pending request for farmer %',
            p_request_id, p_farmer_id;
    END IF;
END;
$$;

-- ------------------------------------------------------------------------ trigger
-- quality_classes is reference data. The app only reads it, so blocking accidental
-- UPDATE/DELETE here protects the three official grades without changing normal use.
CREATE OR REPLACE FUNCTION kopragrade.fn_protect_quality_classes()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    RAISE EXCEPTION
        'quality_classes is reference data; changing or deleting a grade is not allowed';
END;
$$;

DROP TRIGGER IF EXISTS trg_protect_quality_classes ON kopragrade.quality_classes;
CREATE TRIGGER trg_protect_quality_classes
BEFORE UPDATE OR DELETE ON kopragrade.quality_classes
FOR EACH ROW
EXECUTE FUNCTION kopragrade.fn_protect_quality_classes();
