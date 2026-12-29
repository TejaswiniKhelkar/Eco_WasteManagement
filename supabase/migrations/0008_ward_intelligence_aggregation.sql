-- =============================================================================
-- EcoCycle: Additive Ward-Level Data Aggregation & Intelligence RPCs (Task 7C.1)
-- Migration 0008
-- Preserves existing 0001-0007 migrations. Do not deploy without review.
-- =============================================================================
-- Provides role-scoped, non-PII ward-level canonical incident aggregation and
-- separate unassigned-ward accounting, distinguishing unverified cleanup proofs
-- from authority-verified resolutions.

-- Supporting indexes for bounded ward + date + verified-resolution joins.
CREATE INDEX IF NOT EXISTS idx_waste_incidents_ward_status_updated
  ON public.waste_incidents(ward_id, status, updated_at DESC);

CREATE INDEX IF NOT EXISTS idx_report_resolutions_incident_verified
  ON public.report_resolutions(incident_id, is_verified)
  WHERE is_verified = TRUE;

-- -----------------------------------------------------------------------------
-- 1. Ward-Level Canonical Incident Aggregation RPC
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_ward_incident_analytics(
  p_ward_id UUID DEFAULT NULL,
  p_level public.administrative_level DEFAULT NULL,
  p_since TIMESTAMPTZ DEFAULT NULL,
  p_until TIMESTAMPTZ DEFAULT NULL,
  p_limit INTEGER DEFAULT 100,
  p_offset INTEGER DEFAULT 0
)
RETURNS TABLE (
  ward_id UUID,
  ward_name TEXT,
  ward_code TEXT,
  ward_level public.administrative_level,
  parent_id UUID,
  city TEXT,
  village TEXT,
  area TEXT,
  has_boundary BOOLEAN,
  has_centroid BOOLEAN,
  total_incidents INTEGER,
  submitted_incidents INTEGER,
  under_review_incidents INTEGER,
  in_progress_incidents INTEGER,
  resolved_incidents INTEGER,
  verified_resolved_incidents INTEGER,
  total_citizen_reports INTEGER,
  last_updated_at TIMESTAMPTZ
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_is_active BOOLEAN;
  v_is_admin BOOLEAN;
  v_is_authority_role BOOLEAN;
  v_is_team_role BOOLEAN;
  v_is_citizen_role BOOLEAN;
  v_has_active_authority_link BOOLEAN;
  v_has_active_team_link BOOLEAN;
  v_limit INTEGER;
  v_offset INTEGER;
  v_is_ward_permitted BOOLEAN;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication is required.'
      USING ERRCODE = '42501';
  END IF;

  SELECT p.is_active INTO v_is_active
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF v_is_active IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'Active user profile is required.'
      USING ERRCODE = '42501';
  END IF;

  IF p_since IS NOT NULL AND p_until IS NOT NULL AND p_since > p_until THEN
    RAISE EXCEPTION 'Invalid date window: p_since must not exceed p_until.';
  END IF;

  v_limit := LEAST(GREATEST(COALESCE(p_limit, 100), 1), 250);
  v_offset := GREATEST(COALESCE(p_offset, 0), 0);

  v_is_admin := public.has_role('admin');
  v_is_authority_role := public.has_role('municipal_authority');
  v_is_team_role := public.has_role('collection_team');
  v_is_citizen_role := public.has_role('citizen');

  IF NOT (v_is_admin OR v_is_authority_role OR v_is_team_role OR v_is_citizen_role) THEN
    RAISE EXCEPTION 'No valid application role assigned.'
      USING ERRCODE = '42501';
  END IF;

  IF v_is_authority_role AND NOT v_is_admin THEN
    SELECT EXISTS (
      SELECT 1
      FROM public.authority_staff ast
      JOIN public.authorities a ON a.id = ast.authority_id
      WHERE ast.user_id = v_user_id
        AND a.is_active = TRUE
    ) INTO v_has_active_authority_link;

    IF NOT v_has_active_authority_link THEN
      RAISE EXCEPTION 'Authority account has no active authority assignment.'
        USING ERRCODE = '42501';
    END IF;
  END IF;

  IF v_is_team_role AND NOT v_is_admin AND NOT v_is_authority_role THEN
    SELECT EXISTS (
      SELECT 1
      FROM public.team_members tm
      JOIN public.collection_teams ct ON ct.id = tm.team_id
      JOIN public.authorities a ON a.id = ct.authority_id
      WHERE tm.user_id = v_user_id
        AND ct.is_active = TRUE
        AND a.is_active = TRUE
    ) INTO v_has_active_team_link;

    IF NOT v_has_active_team_link THEN
      RAISE EXCEPTION 'Collection team account has no active team assignment.'
        USING ERRCODE = '42501';
    END IF;
  END IF;

  -- Reject explicit out-of-scope ward requests for scoped operational roles.
  IF p_ward_id IS NOT NULL AND NOT v_is_admin THEN
    IF v_is_authority_role THEN
      SELECT EXISTS (
        SELECT 1
        FROM public.wards w
        WHERE w.id = p_ward_id
          AND (
            EXISTS (
              SELECT 1
              FROM public.authority_staff ast
              JOIN public.authorities a ON a.id = ast.authority_id
              WHERE ast.user_id = v_user_id
                AND a.is_active = TRUE
                AND a.ward_id = w.id
            )
            OR EXISTS (
              SELECT 1
              FROM public.authority_staff ast
              JOIN public.authorities a ON a.id = ast.authority_id
              JOIN public.authority_wards aw ON aw.authority_id = a.id
              WHERE ast.user_id = v_user_id
                AND a.is_active = TRUE
                AND aw.ward_id = w.id
            )
          )
      ) INTO v_is_ward_permitted;

      IF NOT v_is_ward_permitted THEN
        RAISE EXCEPTION 'Not authorized to access analytics for ward %.', p_ward_id
          USING ERRCODE = '42501';
      END IF;
    ELSIF v_is_team_role THEN
      SELECT EXISTS (
        SELECT 1
        FROM public.team_members tm
        JOIN public.collection_teams ct ON ct.id = tm.team_id
        JOIN public.authorities a ON a.id = ct.authority_id
        WHERE tm.user_id = v_user_id
          AND ct.is_active = TRUE
          AND a.is_active = TRUE
          AND (ct.ward_id = p_ward_id OR a.ward_id = p_ward_id)
      ) INTO v_is_ward_permitted;

      IF NOT v_is_ward_permitted THEN
        RAISE EXCEPTION 'Not authorized to access analytics for ward %.', p_ward_id
          USING ERRCODE = '42501';
      END IF;
    END IF;
  END IF;

  RETURN QUERY
  WITH permitted_wards AS (
    SELECT w.*
    FROM public.wards w
    WHERE (p_ward_id IS NULL OR w.id = p_ward_id)
      AND (p_level IS NULL OR w.level = p_level)
      AND (
        v_is_admin
        OR (
          v_is_authority_role
          AND (
            EXISTS (
              SELECT 1
              FROM public.authority_staff ast
              JOIN public.authorities a ON a.id = ast.authority_id
              WHERE ast.user_id = v_user_id
                AND a.is_active = TRUE
                AND a.ward_id = w.id
            )
            OR EXISTS (
              SELECT 1
              FROM public.authority_staff ast
              JOIN public.authorities a ON a.id = ast.authority_id
              JOIN public.authority_wards aw ON aw.authority_id = a.id
              WHERE ast.user_id = v_user_id
                AND a.is_active = TRUE
                AND aw.ward_id = w.id
            )
          )
        )
        OR (
          NOT v_is_authority_role
          AND v_is_team_role
          AND EXISTS (
            SELECT 1
            FROM public.team_members tm
            JOIN public.collection_teams ct ON ct.id = tm.team_id
            JOIN public.authorities a ON a.id = ct.authority_id
            WHERE tm.user_id = v_user_id
              AND ct.is_active = TRUE
              AND a.is_active = TRUE
              AND (ct.ward_id = w.id OR a.ward_id = w.id)
          )
        )
        OR (
          NOT v_is_authority_role
          AND NOT v_is_team_role
          AND v_is_citizen_role
        )
      )
  )
  SELECT
    pw.id AS ward_id,
    pw.name AS ward_name,
    pw.code AS ward_code,
    pw.level AS ward_level,
    pw.parent_id,
    pw.city,
    pw.village,
    pw.area,
    (pw.boundary IS NOT NULL) AS has_boundary,
    (pw.centroid IS NOT NULL) AS has_centroid,
    COUNT(i.id)::INTEGER AS total_incidents,
    COUNT(i.id) FILTER (WHERE i.status = 'submitted')::INTEGER AS submitted_incidents,
    COUNT(i.id) FILTER (WHERE i.status = 'under_review')::INTEGER AS under_review_incidents,
    COUNT(i.id) FILTER (WHERE i.status = 'in_progress')::INTEGER AS in_progress_incidents,
    COUNT(i.id) FILTER (WHERE i.status = 'resolved')::INTEGER AS resolved_incidents,
    COUNT(i.id) FILTER (
      WHERE i.status = 'resolved'
        AND rr.is_verified = TRUE
        AND rr.verified_at IS NOT NULL
        AND rr.verified_by IS NOT NULL
    )::INTEGER AS verified_resolved_incidents,
    COALESCE(SUM(GREATEST(i.report_count, 1)), 0)::INTEGER AS total_citizen_reports,
    COALESCE(MAX(i.updated_at), pw.updated_at) AS last_updated_at
  FROM permitted_wards pw
  LEFT JOIN public.waste_incidents i
    ON i.ward_id = pw.id
    AND (p_since IS NULL OR i.created_at >= p_since)
    AND (p_until IS NULL OR i.created_at <= p_until)
  LEFT JOIN public.report_resolutions rr
    ON rr.incident_id = i.id
  GROUP BY
    pw.id,
    pw.name,
    pw.code,
    pw.level,
    pw.parent_id,
    pw.city,
    pw.village,
    pw.area,
    pw.boundary,
    pw.centroid,
    pw.updated_at
  ORDER BY total_incidents DESC, pw.name ASC
  LIMIT v_limit
  OFFSET v_offset;
END;
$$;

-- -----------------------------------------------------------------------------
-- 2. Separate Unassigned-Ward Canonical Incident Summary RPC
-- -----------------------------------------------------------------------------
-- Surfaces incidents with ward_id IS NULL accurately without fabricating a
-- fake ward row or fake geographic boundary. Restricted to admin and active
-- assigned municipal authority staff.
CREATE OR REPLACE FUNCTION public.get_unassigned_ward_incident_summary(
  p_since TIMESTAMPTZ DEFAULT NULL,
  p_until TIMESTAMPTZ DEFAULT NULL
)
RETURNS TABLE (
  total_incidents INTEGER,
  submitted_incidents INTEGER,
  under_review_incidents INTEGER,
  in_progress_incidents INTEGER,
  resolved_incidents INTEGER,
  verified_resolved_incidents INTEGER,
  total_citizen_reports INTEGER,
  last_updated_at TIMESTAMPTZ
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_is_active BOOLEAN;
  v_is_admin BOOLEAN;
  v_is_authority_role BOOLEAN;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication is required.'
      USING ERRCODE = '42501';
  END IF;

  SELECT p.is_active INTO v_is_active
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF v_is_active IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'Active user profile is required.'
      USING ERRCODE = '42501';
  END IF;

  IF p_since IS NOT NULL AND p_until IS NOT NULL AND p_since > p_until THEN
    RAISE EXCEPTION 'Invalid date window: p_since must not exceed p_until.';
  END IF;

  v_is_admin := public.has_role('admin');
  v_is_authority_role := public.has_role('municipal_authority');

  IF NOT (v_is_admin OR v_is_authority_role) THEN
    RAISE EXCEPTION 'Not authorized to query unassigned incident analytics.'
      USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT
    COUNT(i.id)::INTEGER AS total_incidents,
    COUNT(i.id) FILTER (WHERE i.status = 'submitted')::INTEGER AS submitted_incidents,
    COUNT(i.id) FILTER (WHERE i.status = 'under_review')::INTEGER AS under_review_incidents,
    COUNT(i.id) FILTER (WHERE i.status = 'in_progress')::INTEGER AS in_progress_incidents,
    COUNT(i.id) FILTER (WHERE i.status = 'resolved')::INTEGER AS resolved_incidents,
    COUNT(i.id) FILTER (
      WHERE i.status = 'resolved'
        AND rr.is_verified = TRUE
        AND rr.verified_at IS NOT NULL
        AND rr.verified_by IS NOT NULL
    )::INTEGER AS verified_resolved_incidents,
    COALESCE(SUM(GREATEST(i.report_count, 1)), 0)::INTEGER AS total_citizen_reports,
    MAX(i.updated_at) AS last_updated_at
  FROM public.waste_incidents i
  LEFT JOIN public.report_resolutions rr
    ON rr.incident_id = i.id
  WHERE i.ward_id IS NULL
    AND (p_since IS NULL OR i.created_at >= p_since)
    AND (p_until IS NULL OR i.created_at <= p_until)
    AND (
      v_is_admin
      OR public.is_authority_staff_for(i.assigned_authority_id)
    );
END;
$$;

REVOKE ALL ON FUNCTION public.get_ward_incident_analytics(
  UUID,
  public.administrative_level,
  TIMESTAMPTZ,
  TIMESTAMPTZ,
  INTEGER,
  INTEGER
) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.get_ward_incident_analytics(
  UUID,
  public.administrative_level,
  TIMESTAMPTZ,
  TIMESTAMPTZ,
  INTEGER,
  INTEGER
) TO authenticated;

REVOKE ALL ON FUNCTION public.get_unassigned_ward_incident_summary(
  TIMESTAMPTZ,
  TIMESTAMPTZ
) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.get_unassigned_ward_incident_summary(
  TIMESTAMPTZ,
  TIMESTAMPTZ
) TO authenticated;
