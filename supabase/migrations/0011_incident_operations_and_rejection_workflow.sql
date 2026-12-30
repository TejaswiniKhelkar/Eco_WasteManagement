-- =============================================================================
-- EcoCycle: Incident Operations, Team Assignment & Proof Rejection Workflow
-- Migration 0011 (Task 8A Proposal)
-- Preserves existing 0001-0010 migrations. Do not deploy without review.
-- =============================================================================
-- Adds:
-- 1. Explicit verification_status + rejection reason tracking on report_resolutions
-- 2. Authority-scoped ward incident read access without exposing citizen PII
-- 3. Secure RPC: assign_incident_team (authority assigns active in-jurisdiction team)
-- 4. Updated RPCs: submit_collection_completion & verify_incident_resolution
-- 5. Secure RPC: reject_incident_resolution (authority rejects proof with reason; team can resubmit)
-- 6. Secure RPCs: get_operational_incidents & get_incident_operational_detail

-- -----------------------------------------------------------------------------
-- 1. Extend report_resolutions with Proof Rejection Audit Columns
-- -----------------------------------------------------------------------------
ALTER TABLE public.report_resolutions
  ADD COLUMN IF NOT EXISTS verification_status TEXT NOT NULL DEFAULT 'pending',
  ADD COLUMN IF NOT EXISTS rejected_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS rejected_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS rejection_reason TEXT;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'chk_report_resolutions_verification_status'
      AND conrelid = 'public.report_resolutions'::regclass
  ) THEN
    ALTER TABLE public.report_resolutions
      ADD CONSTRAINT chk_report_resolutions_verification_status
      CHECK (verification_status IN ('pending', 'verified', 'rejected'));
  END IF;
END;
$$;

UPDATE public.report_resolutions
SET verification_status = 'verified'
WHERE is_verified = TRUE
  AND verification_status <> 'verified';

CREATE INDEX IF NOT EXISTS idx_report_resolutions_verification_status
  ON public.report_resolutions(verification_status, collected_at DESC);

-- -----------------------------------------------------------------------------
-- 2. Extend Authority Read Policy for Ward-Covered Incidents
-- -----------------------------------------------------------------------------
DROP POLICY IF EXISTS "Scoped read waste incidents" ON public.waste_incidents;
CREATE POLICY "Scoped read waste incidents"
  ON public.waste_incidents FOR SELECT
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.waste_reports wr
      WHERE wr.incident_id = id
        AND wr.reporter_id = auth.uid()
    )
    OR public.is_authority_staff_for(assigned_authority_id)
    OR (
      assigned_authority_id IS NULL
      AND ward_id IS NOT NULL
      AND EXISTS (
        SELECT 1
        FROM public.authority_wards aw
        WHERE aw.ward_id = waste_incidents.ward_id
          AND public.is_authority_staff_for(aw.authority_id)
      )
    )
    OR public.is_team_member_for(assigned_team_id)
    OR public.has_role('admin')
  );

-- -----------------------------------------------------------------------------
-- 3. Assign Collection Team RPC (Authority / Admin Only)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.assign_incident_team(
  p_incident_id UUID,
  p_team_id UUID,
  p_note TEXT DEFAULT NULL
)
RETURNS public.waste_incidents
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_is_active BOOLEAN;
  v_is_admin BOOLEAN;
  v_incident public.waste_incidents;
  v_team public.collection_teams;
  v_authority_active BOOLEAN;
  v_can_manage_incident BOOLEAN := FALSE;
  v_from_status public.report_status;
  v_next_status public.report_status;
  v_clean_note TEXT;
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
  IF NOT (v_is_admin OR public.has_role('municipal_authority')) THEN
    RAISE EXCEPTION 'Only municipal authorities or administrators may assign collection teams.'
      USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_incident
  FROM public.waste_incidents
  WHERE id = p_incident_id
  FOR UPDATE;

  IF v_incident.id IS NULL THEN
    RAISE EXCEPTION 'Waste incident % not found.', p_incident_id;
  END IF;

  IF v_incident.status = 'resolved' THEN
    RAISE EXCEPTION 'Resolved incidents cannot be reassigned.';
  END IF;

  SELECT * INTO v_team
  FROM public.collection_teams
  WHERE id = p_team_id
  FOR SHARE;

  IF v_team.id IS NULL OR v_team.is_active IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'Active collection team % not found.', p_team_id;
  END IF;

  SELECT a.is_active INTO v_authority_active
  FROM public.authorities a
  WHERE a.id = v_team.authority_id;

  IF v_authority_active IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'Collection team authority is inactive.';
  END IF;

  IF v_is_admin THEN
    v_can_manage_incident := TRUE;
  ELSE
    -- Authority staff must govern the incident's authority or ward AND own the target team.
    v_can_manage_incident := public.is_authority_staff_for(v_team.authority_id)
      AND (
        v_incident.assigned_authority_id = v_team.authority_id
        OR (
          v_incident.assigned_authority_id IS NULL
          AND (
            v_incident.ward_id IS NULL
            OR EXISTS (
              SELECT 1
              FROM public.authority_wards aw
              WHERE aw.authority_id = v_team.authority_id
                AND aw.ward_id = v_incident.ward_id
            )
          )
        )
      );
  END IF;

  IF NOT v_can_manage_incident THEN
    RAISE EXCEPTION 'Not authorized to assign this incident or target collection team.'
      USING ERRCODE = '42501';
  END IF;

  v_from_status := v_incident.status;
  v_next_status := CASE
    WHEN v_incident.status = 'submitted' THEN 'under_review'::public.report_status
    ELSE v_incident.status
  END;

  UPDATE public.waste_incidents
  SET assigned_authority_id = COALESCE(assigned_authority_id, v_team.authority_id),
      assigned_team_id = v_team.id,
      status = v_next_status
  WHERE id = p_incident_id
  RETURNING * INTO v_incident;

  v_clean_note := COALESCE(
    NULLIF(TRIM(COALESCE(p_note, '')), ''),
    'Assigned to collection team: ' || v_team.name
  );

  INSERT INTO public.report_status_history (
    incident_id,
    from_status,
    to_status,
    changed_by,
    note
  )
  VALUES (
    p_incident_id,
    v_from_status,
    v_next_status,
    v_user_id,
    v_clean_note
  );

  RETURN v_incident;
END;
$$;

-- -----------------------------------------------------------------------------
-- 4. Proof Submission, Approval & Rejection RPCs
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.submit_collection_completion(
  p_incident_id UUID,
  p_verification_storage_path TEXT,
  p_note TEXT DEFAULT NULL,
  p_image_byte_size INTEGER DEFAULT NULL
)
RETURNS public.report_resolutions
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_clean_path TEXT;
  v_incident public.waste_incidents;
  v_from_status public.report_status;
  v_proof_image_id UUID;
  v_resolution public.report_resolutions;
  v_clean_note TEXT;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication is required.'
      USING ERRCODE = '42501';
  END IF;

  v_clean_path := NULLIF(TRIM(COALESCE(p_verification_storage_path, '')), '');
  IF v_clean_path IS NULL
     OR v_clean_path NOT LIKE (v_user_id::TEXT || '/%')
     OR v_clean_path LIKE '%..%' THEN
    RAISE EXCEPTION 'Valid resolution proof image uploaded by caller is required.';
  END IF;

  IF p_image_byte_size IS NOT NULL
     AND (p_image_byte_size <= 0 OR p_image_byte_size > 5242880) THEN
    RAISE EXCEPTION 'Image byte size exceeds allowed limit.';
  END IF;

  SELECT * INTO v_incident
  FROM public.waste_incidents
  WHERE id = p_incident_id
  FOR UPDATE;

  IF v_incident.id IS NULL THEN
    RAISE EXCEPTION 'Waste incident % not found.', p_incident_id;
  END IF;

  IF NOT (
    public.is_team_member_for(v_incident.assigned_team_id)
    OR public.is_authority_staff_for(v_incident.assigned_authority_id)
    OR public.has_role('admin')
  ) THEN
    RAISE EXCEPTION 'Not authorized to submit completion proof for this incident.'
      USING ERRCODE = '42501';
  END IF;

  IF v_incident.status = 'resolved' THEN
    RAISE EXCEPTION 'Incident is already resolved and verified.';
  END IF;

  INSERT INTO public.report_images (
    incident_id,
    uploaded_by,
    storage_path,
    image_kind,
    byte_size
  )
  VALUES (
    p_incident_id,
    v_user_id,
    v_clean_path,
    'resolution_proof',
    p_image_byte_size
  )
  RETURNING id INTO v_proof_image_id;

  v_from_status := v_incident.status;
  IF v_incident.status IN ('submitted', 'under_review') THEN
    UPDATE public.waste_incidents
    SET status = 'in_progress'
    WHERE id = p_incident_id
    RETURNING * INTO v_incident;
  END IF;

  v_clean_note := COALESCE(
    NULLIF(TRIM(COALESCE(p_note, '')), ''),
    'Collection proof submitted; pending municipal authority verification'
  );

  INSERT INTO public.report_resolutions (
    incident_id,
    authority_id,
    team_id,
    resolved_by,
    verification_image_id,
    resolution_notes,
    collected_at,
    verified_at,
    verified_by,
    is_verified,
    verification_status,
    rejected_at,
    rejected_by,
    rejection_reason
  )
  VALUES (
    p_incident_id,
    v_incident.assigned_authority_id,
    v_incident.assigned_team_id,
    v_user_id,
    v_proof_image_id,
    v_clean_note,
    NOW(),
    NULL,
    NULL,
    FALSE,
    'pending',
    NULL,
    NULL,
    NULL
  )
  ON CONFLICT (incident_id) DO UPDATE
  SET team_id = COALESCE(EXCLUDED.team_id, public.report_resolutions.team_id),
      resolved_by = EXCLUDED.resolved_by,
      verification_image_id = EXCLUDED.verification_image_id,
      resolution_notes = v_clean_note,
      collected_at = NOW(),
      verified_at = NULL,
      verified_by = NULL,
      is_verified = FALSE,
      verification_status = 'pending',
      rejected_at = NULL,
      rejected_by = NULL,
      rejection_reason = NULL
  RETURNING * INTO v_resolution;

  INSERT INTO public.report_status_history (
    incident_id,
    from_status,
    to_status,
    changed_by,
    note
  )
  VALUES (
    p_incident_id,
    v_from_status,
    v_incident.status,
    v_user_id,
    v_clean_note
  );

  RETURN v_resolution;
END;
$$;

CREATE OR REPLACE FUNCTION public.verify_incident_resolution(
  p_incident_id UUID,
  p_verification_note TEXT DEFAULT NULL
)
RETURNS public.waste_incidents
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_incident public.waste_incidents;
  v_resolution public.report_resolutions;
  v_from_status public.report_status;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication is required.'
      USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_incident
  FROM public.waste_incidents
  WHERE id = p_incident_id
  FOR UPDATE;

  IF v_incident.id IS NULL THEN
    RAISE EXCEPTION 'Waste incident % not found.', p_incident_id;
  END IF;

  IF NOT (
    public.is_authority_staff_for(v_incident.assigned_authority_id)
    OR public.has_role('admin')
  ) THEN
    RAISE EXCEPTION 'Only assigned municipal authority staff or administrators can verify resolution.'
      USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_resolution
  FROM public.report_resolutions
  WHERE incident_id = p_incident_id
  FOR UPDATE;

  IF v_resolution.id IS NULL
     OR v_resolution.verification_image_id IS NULL
     OR v_resolution.verification_status = 'rejected' THEN
    RAISE EXCEPTION 'Active cleanup proof image must be submitted before authority verification.';
  END IF;

  IF v_resolution.resolved_by = v_user_id
     AND public.is_team_member_for(v_incident.assigned_team_id)
     AND NOT public.has_role('admin') THEN
    RAISE EXCEPTION 'Collection submitter cannot self-verify their own cleanup submission.'
      USING ERRCODE = '42501';
  END IF;

  UPDATE public.report_resolutions
  SET is_verified = TRUE,
      verification_status = 'verified',
      verified_at = NOW(),
      verified_by = v_user_id,
      rejected_at = NULL,
      rejected_by = NULL,
      rejection_reason = NULL,
      resolution_notes = COALESCE(
        NULLIF(TRIM(COALESCE(p_verification_note, '')), ''),
        resolution_notes
      )
  WHERE id = v_resolution.id;

  v_from_status := v_incident.status;

  UPDATE public.waste_incidents
  SET status = 'resolved',
      resolved_at = COALESCE(resolved_at, NOW())
  WHERE id = p_incident_id
  RETURNING * INTO v_incident;

  INSERT INTO public.report_status_history (
    incident_id,
    from_status,
    to_status,
    changed_by,
    note
  )
  VALUES (
    p_incident_id,
    v_from_status,
    'resolved',
    v_user_id,
    COALESCE(
      NULLIF(TRIM(COALESCE(p_verification_note, '')), ''),
      'Resolution verified by municipal authority'
    )
  );

  RETURN v_incident;
END;
$$;

CREATE OR REPLACE FUNCTION public.reject_incident_resolution(
  p_incident_id UUID,
  p_rejection_reason TEXT
)
RETURNS public.report_resolutions
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_reason TEXT;
  v_incident public.waste_incidents;
  v_resolution public.report_resolutions;
  v_from_status public.report_status;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication is required.'
      USING ERRCODE = '42501';
  END IF;

  v_reason := NULLIF(TRIM(COALESCE(p_rejection_reason, '')), '');
  IF v_reason IS NULL THEN
    RAISE EXCEPTION 'A rejection reason is required when rejecting cleanup proof.';
  END IF;

  SELECT * INTO v_incident
  FROM public.waste_incidents
  WHERE id = p_incident_id
  FOR UPDATE;

  IF v_incident.id IS NULL THEN
    RAISE EXCEPTION 'Waste incident % not found.', p_incident_id;
  END IF;

  IF NOT (
    public.is_authority_staff_for(v_incident.assigned_authority_id)
    OR public.has_role('admin')
  ) THEN
    RAISE EXCEPTION 'Only assigned municipal authority staff or administrators may reject cleanup proof.'
      USING ERRCODE = '42501';
  END IF;

  IF v_incident.status = 'resolved' THEN
    RAISE EXCEPTION 'Already verified resolved incidents cannot be rejected without reopening.';
  END IF;

  SELECT * INTO v_resolution
  FROM public.report_resolutions
  WHERE incident_id = p_incident_id
  FOR UPDATE;

  IF v_resolution.id IS NULL OR v_resolution.verification_image_id IS NULL THEN
    RAISE EXCEPTION 'No cleanup proof submission exists to reject.';
  END IF;

  UPDATE public.report_resolutions
  SET is_verified = FALSE,
      verification_status = 'rejected',
      verified_at = NULL,
      verified_by = NULL,
      rejected_at = NOW(),
      rejected_by = v_user_id,
      rejection_reason = v_reason
  WHERE id = v_resolution.id
  RETURNING * INTO v_resolution;

  v_from_status := v_incident.status;

  UPDATE public.waste_incidents
  SET status = 'in_progress',
      resolved_at = NULL
  WHERE id = p_incident_id;

  INSERT INTO public.report_status_history (
    incident_id,
    from_status,
    to_status,
    changed_by,
    note
  )
  VALUES (
    p_incident_id,
    v_from_status,
    'in_progress',
    v_user_id,
    'Cleanup proof rejected: ' || v_reason
  );

  RETURN v_resolution;
END;
$$;

-- -----------------------------------------------------------------------------
-- 5. Privacy-Safe Operational Query RPCs (Zero Citizen PII)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_operational_incidents(
  p_ward_id UUID DEFAULT NULL,
  p_status public.report_status DEFAULT NULL,
  p_only_unassigned_team BOOLEAN DEFAULT FALSE,
  p_search TEXT DEFAULT NULL,
  p_limit INTEGER DEFAULT 100,
  p_offset INTEGER DEFAULT 0
)
RETURNS TABLE (
  incident_id UUID,
  primary_category public.waste_category,
  status public.report_status,
  report_count INTEGER,
  priority_score INTEGER,
  latitude DOUBLE PRECISION,
  longitude DOUBLE PRECISION,
  address_text TEXT,
  ward_id UUID,
  ward_name TEXT,
  assigned_authority_id UUID,
  assigned_authority_name TEXT,
  assigned_team_id UUID,
  assigned_team_name TEXT,
  latest_description TEXT,
  evidence_storage_path TEXT,
  verification_status TEXT,
  proof_storage_path TEXT,
  resolution_notes TEXT,
  rejection_reason TEXT,
  collected_at TIMESTAMPTZ,
  verified_at TIMESTAMPTZ,
  rejected_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ,
  resolved_at TIMESTAMPTZ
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
  v_limit INTEGER;
  v_offset INTEGER;
  v_search TEXT;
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

  IF NOT (v_is_admin OR v_is_authority_role OR v_is_team_role) THEN
    RAISE EXCEPTION 'Operational incident queue is restricted to authority staff, collection teams, or admins.'
      USING ERRCODE = '42501';
  END IF;

  v_limit := LEAST(GREATEST(COALESCE(p_limit, 100), 1), 200);
  v_offset := GREATEST(COALESCE(p_offset, 0), 0);
  v_search := NULLIF(LOWER(TRIM(COALESCE(p_search, ''))), '');

  RETURN QUERY
  SELECT
    i.id AS incident_id,
    i.primary_category,
    i.status,
    i.report_count,
    i.priority_score,
    i.latitude,
    i.longitude,
    i.address_text,
    i.ward_id,
    w.name AS ward_name,
    i.assigned_authority_id,
    a.name AS assigned_authority_name,
    i.assigned_team_id,
    ct.name AS assigned_team_name,
    lr.description AS latest_description,
    ev.storage_path AS evidence_storage_path,
    COALESCE(rr.verification_status, 'none')::TEXT AS verification_status,
    pi.storage_path AS proof_storage_path,
    rr.resolution_notes,
    rr.rejection_reason,
    rr.collected_at,
    rr.verified_at,
    rr.rejected_at,
    i.created_at,
    i.updated_at,
    i.resolved_at
  FROM public.waste_incidents i
  LEFT JOIN public.wards w ON w.id = i.ward_id
  LEFT JOIN public.authorities a ON a.id = i.assigned_authority_id
  LEFT JOIN public.collection_teams ct ON ct.id = i.assigned_team_id
  LEFT JOIN public.report_resolutions rr ON rr.incident_id = i.id
  LEFT JOIN public.report_images pi ON pi.id = rr.verification_image_id
  LEFT JOIN LATERAL (
    SELECT wr.description
    FROM public.waste_reports wr
    WHERE wr.incident_id = i.id
    ORDER BY wr.reported_at DESC
    LIMIT 1
  ) lr ON TRUE
  LEFT JOIN LATERAL (
    SELECT ri.storage_path
    FROM public.report_images ri
    WHERE ri.incident_id = i.id
      AND ri.image_kind = 'evidence'
    ORDER BY ri.created_at DESC
    LIMIT 1
  ) ev ON TRUE
  WHERE (
      v_is_admin
      OR (
        v_is_authority_role
        AND (
          public.is_authority_staff_for(i.assigned_authority_id)
          OR (
            i.assigned_authority_id IS NULL
            AND i.ward_id IS NOT NULL
            AND EXISTS (
              SELECT 1
              FROM public.authority_wards aw
              WHERE aw.ward_id = i.ward_id
                AND public.is_authority_staff_for(aw.authority_id)
            )
          )
        )
      )
      OR (
        v_is_team_role
        AND public.is_team_member_for(i.assigned_team_id)
      )
    )
    AND (p_ward_id IS NULL OR i.ward_id = p_ward_id)
    AND (p_status IS NULL OR i.status = p_status)
    AND (NOT p_only_unassigned_team OR i.assigned_team_id IS NULL)
    AND (
      v_search IS NULL
      OR LOWER(i.id::TEXT) LIKE ('%' || v_search || '%')
      OR LOWER(COALESCE(i.address_text, '')) LIKE ('%' || v_search || '%')
      OR LOWER(COALESCE(w.name, '')) LIKE ('%' || v_search || '%')
      OR LOWER(COALESCE(lr.description, '')) LIKE ('%' || v_search || '%')
      OR LOWER(i.primary_category::TEXT) LIKE ('%' || v_search || '%')
    )
  ORDER BY i.updated_at DESC, i.created_at DESC
  LIMIT v_limit
  OFFSET v_offset;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_incident_operational_detail(
  p_incident_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_is_active BOOLEAN;
  v_is_admin BOOLEAN;
  v_is_authority BOOLEAN;
  v_is_team BOOLEAN;
  v_incident public.waste_incidents;
  v_ward_name TEXT;
  v_authority_name TEXT;
  v_team_name TEXT;
  v_resolution RECORD;
  v_proof_path TEXT;
  v_history JSONB;
  v_evidence JSONB;
  v_teams JSONB;
  v_descriptions JSONB;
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

  SELECT * INTO v_incident
  FROM public.waste_incidents
  WHERE id = p_incident_id;

  IF v_incident.id IS NULL THEN
    RAISE EXCEPTION 'Waste incident % not found.', p_incident_id;
  END IF;

  v_is_admin := public.has_role('admin');
  v_is_authority := public.is_authority_staff_for(v_incident.assigned_authority_id)
    OR (
      v_incident.assigned_authority_id IS NULL
      AND v_incident.ward_id IS NOT NULL
      AND EXISTS (
        SELECT 1
        FROM public.authority_wards aw
        WHERE aw.ward_id = v_incident.ward_id
          AND public.is_authority_staff_for(aw.authority_id)
      )
    );
  v_is_team := public.is_team_member_for(v_incident.assigned_team_id);

  IF NOT (v_is_admin OR v_is_authority OR v_is_team) THEN
    RAISE EXCEPTION 'Not authorized to inspect operational details for this incident.'
      USING ERRCODE = '42501';
  END IF;

  SELECT w.name INTO v_ward_name FROM public.wards w WHERE w.id = v_incident.ward_id;
  SELECT a.name INTO v_authority_name FROM public.authorities a WHERE a.id = v_incident.assigned_authority_id;
  SELECT ct.name INTO v_team_name FROM public.collection_teams ct WHERE ct.id = v_incident.assigned_team_id;

  SELECT rr.*, ri.storage_path AS proof_storage_path
  INTO v_resolution
  FROM public.report_resolutions rr
  LEFT JOIN public.report_images ri ON ri.id = rr.verification_image_id
  WHERE rr.incident_id = p_incident_id;

  v_proof_path := v_resolution.proof_storage_path;

  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'id', h.id,
        'incident_id', h.incident_id,
        'from_status', h.from_status,
        'to_status', h.to_status,
        'note', h.note,
        'created_at', h.created_at,
        'actor_role', COALESCE(
          (
            SELECT ur.role::TEXT
            FROM public.user_roles ur
            WHERE ur.user_id = h.changed_by
            ORDER BY CASE ur.role
              WHEN 'admin' THEN 1
              WHEN 'municipal_authority' THEN 2
              WHEN 'collection_team' THEN 3
              ELSE 4
            END
            LIMIT 1
          ),
          'citizen'
        )
      )
      ORDER BY h.created_at ASC
    ),
    '[]'::JSONB
  ) INTO v_history
  FROM public.report_status_history h
  WHERE h.incident_id = p_incident_id;

  SELECT COALESCE(
    jsonb_agg(ri.storage_path ORDER BY ri.created_at DESC),
    '[]'::JSONB
  ) INTO v_evidence
  FROM public.report_images ri
  WHERE ri.incident_id = p_incident_id
    AND ri.image_kind = 'evidence';

  SELECT COALESCE(
    jsonb_agg(wr.description ORDER BY wr.reported_at DESC),
    '[]'::JSONB
  ) INTO v_descriptions
  FROM (
    SELECT description, reported_at
    FROM public.waste_reports
    WHERE incident_id = p_incident_id
      AND LENGTH(TRIM(description)) > 0
    ORDER BY reported_at DESC
    LIMIT 10
  ) wr;

  IF v_is_admin OR v_is_authority THEN
    SELECT COALESCE(
      jsonb_agg(
        jsonb_build_object(
          'id', ct.id,
          'name', ct.name,
          'authority_id', ct.authority_id,
          'authority_name', a.name,
          'ward_id', ct.ward_id,
          'vehicle_code', ct.vehicle_code,
          'is_active', ct.is_active
        )
        ORDER BY ct.name ASC
      ),
      '[]'::JSONB
    ) INTO v_teams
    FROM public.collection_teams ct
    JOIN public.authorities a ON a.id = ct.authority_id
    WHERE ct.is_active = TRUE
      AND a.is_active = TRUE
      AND (
        v_is_admin
        OR public.is_authority_staff_for(ct.authority_id)
      );
  ELSE
    v_teams := '[]'::JSONB;
  END IF;

  RETURN jsonb_build_object(
    'incident', jsonb_build_object(
      'incident_id', v_incident.id,
      'primary_category', v_incident.primary_category,
      'status', v_incident.status,
      'report_count', v_incident.report_count,
      'priority_score', v_incident.priority_score,
      'latitude', v_incident.latitude,
      'longitude', v_incident.longitude,
      'address_text', v_incident.address_text,
      'ward_id', v_incident.ward_id,
      'ward_name', v_ward_name,
      'assigned_authority_id', v_incident.assigned_authority_id,
      'assigned_authority_name', v_authority_name,
      'assigned_team_id', v_incident.assigned_team_id,
      'assigned_team_name', v_team_name,
      'verification_status', COALESCE(v_resolution.verification_status, 'none'),
      'proof_storage_path', v_proof_path,
      'resolution_notes', v_resolution.resolution_notes,
      'rejection_reason', v_resolution.rejection_reason,
      'collected_at', v_resolution.collected_at,
      'verified_at', v_resolution.verified_at,
      'rejected_at', v_resolution.rejected_at,
      'created_at', v_incident.created_at,
      'updated_at', v_incident.updated_at,
      'resolved_at', v_incident.resolved_at
    ),
    'descriptions', v_descriptions,
    'evidence_paths', v_evidence,
    'history', v_history,
    'eligible_teams', v_teams
  );
END;
$$;

-- -----------------------------------------------------------------------------
-- 6. Explicit Execute Grants & Revocations
-- -----------------------------------------------------------------------------
REVOKE ALL ON FUNCTION public.assign_incident_team(UUID, UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.assign_incident_team(UUID, UUID, TEXT) TO authenticated;

REVOKE ALL ON FUNCTION public.submit_collection_completion(UUID, TEXT, TEXT, INTEGER) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_collection_completion(UUID, TEXT, TEXT, INTEGER) TO authenticated;

REVOKE ALL ON FUNCTION public.verify_incident_resolution(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.verify_incident_resolution(UUID, TEXT) TO authenticated;

REVOKE ALL ON FUNCTION public.reject_incident_resolution(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.reject_incident_resolution(UUID, TEXT) TO authenticated;

REVOKE ALL ON FUNCTION public.get_operational_incidents(
  UUID, public.report_status, BOOLEAN, TEXT, INTEGER, INTEGER
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_operational_incidents(
  UUID, public.report_status, BOOLEAN, TEXT, INTEGER, INTEGER
) TO authenticated;

REVOKE ALL ON FUNCTION public.get_incident_operational_detail(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_incident_operational_detail(UUID) TO authenticated;
