-- =============================================================================
-- EcoCycle: Additive Cleanliness Trend Analytics RPC (Task 7C.2 Proposal)
-- Migration 0010
-- Preserves existing 0001-0009 migrations. Do not deploy without review.
-- =============================================================================
-- Returns role-scoped, time-bucketed (daily, weekly, monthly) canonical
-- reported incident counts alongside authority-verified cleanup counts,
-- strictly excluding ordinary citizen accounts from municipal trend analytics
-- and exposing zero reporter PII.

CREATE INDEX IF NOT EXISTS idx_waste_incidents_created_at_ward
  ON public.waste_incidents(created_at DESC, ward_id);

CREATE INDEX IF NOT EXISTS idx_report_resolutions_verified_at
  ON public.report_resolutions(verified_at DESC)
  WHERE is_verified = TRUE AND verified_at IS NOT NULL;

CREATE OR REPLACE FUNCTION public.get_ward_cleanliness_trends(
  p_ward_id UUID DEFAULT NULL,
  p_granularity TEXT DEFAULT 'daily',
  p_status public.report_status DEFAULT NULL,
  p_since TIMESTAMPTZ DEFAULT NULL,
  p_until TIMESTAMPTZ DEFAULT NULL,
  p_limit INTEGER DEFAULT 30
)
RETURNS TABLE (
  bucket_start TIMESTAMPTZ,
  reported_incidents INTEGER,
  verified_resolved_incidents INTEGER,
  unverified_resolved_incidents INTEGER,
  citizen_reports_count INTEGER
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
  v_has_active_authority_link BOOLEAN;
  v_has_active_team_link BOOLEAN;
  v_granularity TEXT;
  v_since TIMESTAMPTZ;
  v_until TIMESTAMPTZ;
  v_limit INTEGER;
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

  v_is_admin := public.has_role('admin');
  v_is_authority_role := public.has_role('municipal_authority');
  v_is_team_role := public.has_role('collection_team');

  -- Citizens must not access restricted municipal trend analytics.
  IF NOT (v_is_admin OR v_is_authority_role OR v_is_team_role) THEN
    RAISE EXCEPTION 'Restricted to municipal authority, collection team, or admin accounts.'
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

  v_granularity := LOWER(TRIM(COALESCE(p_granularity, 'daily')));
  IF v_granularity NOT IN ('daily', 'weekly', 'monthly') THEN
    RAISE EXCEPTION 'Invalid granularity %. Use daily, weekly, or monthly.', p_granularity;
  END IF;

  v_until := COALESCE(p_until, NOW());
  IF p_since IS NOT NULL THEN
    v_since := p_since;
  ELSIF v_granularity = 'daily' THEN
    v_since := v_until - INTERVAL '30 days';
  ELSIF v_granularity = 'weekly' THEN
    v_since := v_until - INTERVAL '12 weeks';
  ELSE
    v_since := v_until - INTERVAL '12 months';
  END IF;

  IF v_since > v_until THEN
    RAISE EXCEPTION 'Invalid date window: p_since must not exceed p_until.';
  END IF;

  v_limit := LEAST(GREATEST(COALESCE(p_limit, 30), 1), 90);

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
        RAISE EXCEPTION 'Not authorized to access trends for ward %.', p_ward_id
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
        RAISE EXCEPTION 'Not authorized to access trends for ward %.', p_ward_id
          USING ERRCODE = '42501';
      END IF;
    END IF;
  END IF;

  RETURN QUERY
  WITH scoped_incidents AS (
    SELECT
      i.id,
      i.status,
      i.report_count,
      i.created_at,
      rr.is_verified,
      rr.verified_at,
      rr.verified_by
    FROM public.waste_incidents i
    LEFT JOIN public.report_resolutions rr
      ON rr.incident_id = i.id
    WHERE (p_ward_id IS NULL OR i.ward_id = p_ward_id)
      AND (p_status IS NULL OR i.status = p_status)
      AND (
        v_is_admin
        OR (
          v_is_authority_role
          AND (
            public.is_authority_staff_for(i.assigned_authority_id)
            OR EXISTS (
              SELECT 1
              FROM public.authority_staff ast
              JOIN public.authorities a ON a.id = ast.authority_id
              LEFT JOIN public.authority_wards aw ON aw.authority_id = a.id
              WHERE ast.user_id = v_user_id
                AND a.is_active = TRUE
                AND i.ward_id IS NOT NULL
                AND (a.ward_id = i.ward_id OR aw.ward_id = i.ward_id)
            )
          )
        )
        OR (
          NOT v_is_authority_role
          AND v_is_team_role
          AND (
            public.is_team_member_for(i.assigned_team_id)
            OR EXISTS (
              SELECT 1
              FROM public.team_members tm
              JOIN public.collection_teams ct ON ct.id = tm.team_id
              JOIN public.authorities a ON a.id = ct.authority_id
              WHERE tm.user_id = v_user_id
                AND ct.is_active = TRUE
                AND a.is_active = TRUE
                AND i.ward_id IS NOT NULL
                AND (ct.ward_id = i.ward_id OR a.ward_id = i.ward_id)
            )
          )
        )
      )
  ),
  reported_buckets AS (
    SELECT
      DATE_TRUNC(
        CASE
          WHEN v_granularity = 'weekly' THEN 'week'
          WHEN v_granularity = 'monthly' THEN 'month'
          ELSE 'day'
        END,
        si.created_at
      ) AS b_start,
      COUNT(si.id)::INTEGER AS r_count,
      COUNT(si.id) FILTER (
        WHERE si.status = 'resolved'
          AND NOT (
            si.is_verified IS TRUE
            AND si.verified_at IS NOT NULL
            AND si.verified_by IS NOT NULL
          )
      )::INTEGER AS unverified_res_count,
      COALESCE(SUM(GREATEST(si.report_count, 1)), 0)::INTEGER AS c_reports
    FROM scoped_incidents si
    WHERE si.created_at >= v_since
      AND si.created_at <= v_until
    GROUP BY 1
  ),
  verified_buckets AS (
    SELECT
      DATE_TRUNC(
        CASE
          WHEN v_granularity = 'weekly' THEN 'week'
          WHEN v_granularity = 'monthly' THEN 'month'
          ELSE 'day'
        END,
        si.verified_at
      ) AS b_start,
      COUNT(si.id)::INTEGER AS v_count
    FROM scoped_incidents si
    WHERE si.status = 'resolved'
      AND si.is_verified IS TRUE
      AND si.verified_at IS NOT NULL
      AND si.verified_by IS NOT NULL
      AND si.verified_at >= v_since
      AND si.verified_at <= v_until
    GROUP BY 1
  )
  SELECT
    COALESCE(rb.b_start, vb.b_start) AS bucket_start,
    COALESCE(rb.r_count, 0)::INTEGER AS reported_incidents,
    COALESCE(vb.v_count, 0)::INTEGER AS verified_resolved_incidents,
    COALESCE(rb.unverified_res_count, 0)::INTEGER AS unverified_resolved_incidents,
    COALESCE(rb.c_reports, 0)::INTEGER AS citizen_reports_count
  FROM reported_buckets rb
  FULL OUTER JOIN verified_buckets vb
    ON rb.b_start = vb.b_start
  ORDER BY bucket_start ASC
  LIMIT v_limit;
END;
$$;

REVOKE ALL ON FUNCTION public.get_ward_cleanliness_trends(
  UUID,
  TEXT,
  public.report_status,
  TIMESTAMPTZ,
  TIMESTAMPTZ,
  INTEGER
) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.get_ward_cleanliness_trends(
  UUID,
  TEXT,
  public.report_status,
  TIMESTAMPTZ,
  TIMESTAMPTZ,
  INTEGER
) TO authenticated;
