-- =============================================================================
-- EcoCycle: Additive Security, RLS, PostGIS & Constraint Hardening
-- Migration 0003 (Revised Security Hardening)
-- Preserves existing 0001 and 0002 migrations; safe and repeatable.
-- Does NOT delete existing data; aborts cleanly via preflight checks if
-- conflicting legacy rows exist.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Preflight Data Integrity Checks (Before Unique Indexes / Constraints)
-- -----------------------------------------------------------------------------
DO $$
DECLARE
  v_count INTEGER;
BEGIN
  -- 1a. Duplicate root wards where parent_id IS NULL
  IF to_regclass('public.idx_wards_root_unique') IS NULL THEN
    SELECT COUNT(*) INTO v_count
    FROM (
      SELECT level, name
      FROM public.wards
      WHERE parent_id IS NULL
      GROUP BY level, name
      HAVING COUNT(*) > 1
    ) dup_wards;

    IF v_count > 0 THEN
      RAISE EXCEPTION
        'Migration 0003 aborted: % duplicate root ward group(s) found in public.wards (WHERE parent_id IS NULL). Deduplicate before creating idx_wards_root_unique.',
        v_count;
    END IF;
  END IF;

  -- 1b. Duplicate team names per authority (case-insensitive)
  IF to_regclass('public.idx_collection_teams_authority_name') IS NULL THEN
    SELECT COUNT(*) INTO v_count
    FROM (
      SELECT authority_id, LOWER(name) AS norm_name
      FROM public.collection_teams
      GROUP BY authority_id, LOWER(name)
      HAVING COUNT(*) > 1
    ) dup_teams;

    IF v_count > 0 THEN
      RAISE EXCEPTION
        'Migration 0003 aborted: % duplicate collection team name group(s) found in public.collection_teams. Deduplicate before creating idx_collection_teams_authority_name.',
        v_count;
    END IF;
  END IF;

  -- 1c. Duplicate storage object paths in report_images
  IF to_regclass('public.idx_report_images_bucket_path_unique') IS NULL THEN
    SELECT COUNT(*) INTO v_count
    FROM (
      SELECT storage_bucket, storage_path
      FROM public.report_images
      GROUP BY storage_bucket, storage_path
      HAVING COUNT(*) > 1
    ) dup_imgs;

    IF v_count > 0 THEN
      RAISE EXCEPTION
        'Migration 0003 aborted: % duplicate storage object reference(s) found in public.report_images. Deduplicate before creating idx_report_images_bucket_path_unique.',
        v_count;
    END IF;
  END IF;

  -- 1d. Existing image byte_size exceeding 5 MB bucket ceiling or non-positive
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'chk_report_images_max_byte_size'
      AND conrelid = 'public.report_images'::regclass
  ) THEN
    SELECT COUNT(*) INTO v_count
    FROM public.report_images
    WHERE byte_size IS NOT NULL
      AND (byte_size <= 0 OR byte_size > 5242880);

    IF v_count > 0 THEN
      RAISE EXCEPTION
        'Migration 0003 aborted: % row(s) in public.report_images have invalid or >5MB byte_size. Review legacy metadata before adding chk_report_images_max_byte_size.',
        v_count;
    END IF;
  END IF;

  -- 1e. Existing report_resolutions incompatible with strict verification invariant
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'chk_report_resolutions_verification_consistency'
      AND conrelid = 'public.report_resolutions'::regclass
  ) THEN
    SELECT COUNT(*) INTO v_count
    FROM public.report_resolutions
    WHERE (is_verified = FALSE AND verified_at IS NOT NULL)
       OR (is_verified = TRUE AND (verified_at IS NULL OR verification_image_id IS NULL));

    IF v_count > 0 THEN
      RAISE EXCEPTION
        'Migration 0003 aborted: % row(s) in public.report_resolutions have inconsistent verification state. Reconcile before applying verification constraints.',
        v_count;
    END IF;
  END IF;
END
$$;

-- -----------------------------------------------------------------------------
-- 2. Missing Schema Columns, Constraints & Performance Indexes
-- -----------------------------------------------------------------------------
ALTER TABLE public.report_resolutions
  ADD COLUMN IF NOT EXISTS verified_by UUID REFERENCES public.profiles(id) ON DELETE RESTRICT;

CREATE INDEX IF NOT EXISTS idx_report_resolutions_verified_by
  ON public.report_resolutions(verified_by);

CREATE UNIQUE INDEX IF NOT EXISTS idx_wards_root_unique
  ON public.wards(level, name)
  WHERE parent_id IS NULL;

CREATE UNIQUE INDEX IF NOT EXISTS idx_collection_teams_authority_name
  ON public.collection_teams(authority_id, LOWER(name));

CREATE UNIQUE INDEX IF NOT EXISTS idx_report_images_bucket_path_unique
  ON public.report_images(storage_bucket, storage_path);

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'chk_report_images_max_byte_size'
      AND conrelid = 'public.report_images'::regclass
  ) THEN
    ALTER TABLE public.report_images
      ADD CONSTRAINT chk_report_images_max_byte_size
      CHECK (byte_size IS NULL OR byte_size <= 5242880);
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'chk_report_resolutions_verification_consistency'
      AND conrelid = 'public.report_resolutions'::regclass
  ) THEN
    ALTER TABLE public.report_resolutions
      ADD CONSTRAINT chk_report_resolutions_verification_consistency
      CHECK (
        (is_verified = FALSE AND verified_at IS NULL AND verified_by IS NULL)
        OR (
          is_verified = TRUE
          AND verified_at IS NOT NULL
          AND verified_by IS NOT NULL
          AND verification_image_id IS NOT NULL
        )
      );
  END IF;
END
$$;

CREATE INDEX IF NOT EXISTS idx_waste_reports_reporter_reported_at
  ON public.waste_reports(reporter_id, reported_at DESC);

CREATE INDEX IF NOT EXISTS idx_waste_incidents_open_category
  ON public.waste_incidents(primary_category, status)
  WHERE status <> 'resolved';

-- -----------------------------------------------------------------------------
-- 3. Harden SECURITY DEFINER Helpers & search_path (public, extensions)
-- -----------------------------------------------------------------------------
ALTER FUNCTION public.set_updated_at()
  SET search_path = public, extensions;

ALTER FUNCTION public.handle_new_auth_user()
  SET search_path = public, extensions;

CREATE OR REPLACE FUNCTION public.has_role(p_role public.app_role)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, extensions
AS $$
  SELECT auth.uid() IS NOT NULL
    AND EXISTS (
      SELECT 1
      FROM public.user_roles ur
      JOIN public.profiles p ON p.id = ur.user_id
      WHERE ur.user_id = auth.uid()
        AND ur.role = p_role
        AND p.is_active = TRUE
    );
$$;

CREATE OR REPLACE FUNCTION public.is_authority_staff_for(p_authority_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, extensions
AS $$
  SELECT auth.uid() IS NOT NULL
    AND p_authority_id IS NOT NULL
    AND EXISTS (
      SELECT 1
      FROM public.authority_staff ast
      JOIN public.profiles p ON p.id = ast.user_id
      JOIN public.authorities a ON a.id = ast.authority_id
      WHERE ast.authority_id = p_authority_id
        AND ast.user_id = auth.uid()
        AND p.is_active = TRUE
        AND a.is_active = TRUE
    );
$$;

CREATE OR REPLACE FUNCTION public.is_team_member_for(p_team_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, extensions
AS $$
  SELECT auth.uid() IS NOT NULL
    AND p_team_id IS NOT NULL
    AND EXISTS (
      SELECT 1
      FROM public.team_members tm
      JOIN public.profiles p ON p.id = tm.user_id
      JOIN public.collection_teams ct ON ct.id = tm.team_id
      JOIN public.authorities a ON a.id = ct.authority_id
      WHERE tm.team_id = p_team_id
        AND tm.user_id = auth.uid()
        AND p.is_active = TRUE
        AND ct.is_active = TRUE
        AND a.is_active = TRUE
    );
$$;

-- -----------------------------------------------------------------------------
-- 4. Protect profiles.is_active From Citizen Self-Modification
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.guard_profile_self_update()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public, extensions
AS $$
BEGIN
  IF NEW.is_active IS DISTINCT FROM OLD.is_active
     AND auth.uid() IS NOT NULL
     AND NOT public.has_role('admin') THEN
    RAISE EXCEPTION 'Only administrators may modify profile activation status.';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_guard_profile_self_update ON public.profiles;
CREATE TRIGGER trg_guard_profile_self_update
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.guard_profile_self_update();

DROP POLICY IF EXISTS "Citizens update own profile" ON public.profiles;
CREATE POLICY "Citizens update own profile"
  ON public.profiles FOR UPDATE
  TO authenticated
  USING (id = auth.uid() AND is_active = TRUE)
  WITH CHECK (id = auth.uid());

-- -----------------------------------------------------------------------------
-- 5. Lock Down Direct Table Writes & Synchronize Incident Assignments
-- -----------------------------------------------------------------------------
-- Block direct citizen inserts AND direct staff/team updates on waste_reports;
-- all state mutations must occur through sanctioned RPCs + internal triggers.
DROP POLICY IF EXISTS "Citizens insert own waste reports" ON public.waste_reports;
DROP POLICY IF EXISTS "Authorities and teams update assigned reports" ON public.waste_reports;
REVOKE INSERT, UPDATE, DELETE ON public.waste_reports FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.waste_incidents FROM PUBLIC, anon, authenticated;

-- Block direct inserts/updates/deletes on report_resolutions from client APIs;
-- collection proof and authority verification use dedicated RPCs below.
DROP POLICY IF EXISTS "Authorities and teams record resolutions" ON public.report_resolutions;
REVOKE INSERT, UPDATE, DELETE ON public.report_resolutions FROM PUBLIC, anon, authenticated;

-- Defense-in-depth trigger preventing direct updates to waste_reports unless
-- executed inside the trusted incident-sync trigger context.
CREATE OR REPLACE FUNCTION public.guard_waste_report_update()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public, extensions
AS $$
BEGIN
  IF auth.uid() IS NOT NULL
     AND COALESCE(current_setting('ecocycle.internal_report_sync', true), '') <> 'on' THEN
    RAISE EXCEPTION 'Direct updates to waste_reports are not permitted. Use incident workflow RPCs.';
  END IF;

  IF NEW.id IS DISTINCT FROM OLD.id
     OR NEW.report_code IS DISTINCT FROM OLD.report_code
     OR NEW.incident_id IS DISTINCT FROM OLD.incident_id
     OR NEW.reporter_id IS DISTINCT FROM OLD.reporter_id
     OR NEW.category IS DISTINCT FROM OLD.category
     OR NEW.description IS DISTINCT FROM OLD.description
     OR NEW.latitude IS DISTINCT FROM OLD.latitude
     OR NEW.longitude IS DISTINCT FROM OLD.longitude
     OR NEW.address_text IS DISTINCT FROM OLD.address_text
     OR NEW.reported_at IS DISTINCT FROM OLD.reported_at
     OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
    RAISE EXCEPTION 'Immutable waste report fields cannot be modified.';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_guard_waste_report_update ON public.waste_reports;
CREATE TRIGGER trg_guard_waste_report_update
  BEFORE UPDATE ON public.waste_reports
  FOR EACH ROW EXECUTE FUNCTION public.guard_waste_report_update();

-- Propagate incident assignment and status updates to all linked reports safely.
CREATE OR REPLACE FUNCTION public.sync_incident_fields_to_reports()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
BEGIN
  PERFORM set_config('ecocycle.internal_report_sync', 'on', true);

  UPDATE public.waste_reports wr
  SET assigned_authority_id = NEW.assigned_authority_id,
      assigned_team_id = NEW.assigned_team_id,
      ward_id = NEW.ward_id,
      status = NEW.status
  WHERE wr.incident_id = NEW.id
    AND (
      wr.assigned_authority_id IS DISTINCT FROM NEW.assigned_authority_id
      OR wr.assigned_team_id IS DISTINCT FROM NEW.assigned_team_id
      OR wr.ward_id IS DISTINCT FROM NEW.ward_id
      OR wr.status IS DISTINCT FROM NEW.status
    );

  PERFORM set_config('ecocycle.internal_report_sync', 'off', true);
  RETURN NEW;
EXCEPTION
  WHEN OTHERS THEN
    PERFORM set_config('ecocycle.internal_report_sync', 'off', true);
    RAISE;
END;
$$;

DROP TRIGGER IF EXISTS trg_sync_incident_fields_to_reports ON public.waste_incidents;
CREATE TRIGGER trg_sync_incident_fields_to_reports
  AFTER UPDATE OF assigned_authority_id, assigned_team_id, ward_id, status
  ON public.waste_incidents
  FOR EACH ROW EXECUTE FUNCTION public.sync_incident_fields_to_reports();

-- -----------------------------------------------------------------------------
-- 6. Validate Storage Path Ownership & Scope Report Image Policies
-- -----------------------------------------------------------------------------
DROP POLICY IF EXISTS "Authenticated insert own report images" ON public.report_images;
CREATE POLICY "Authenticated insert own report images"
  ON public.report_images FOR INSERT
  TO authenticated
  WITH CHECK (
    uploaded_by = auth.uid()
    AND storage_bucket = 'waste-report-images'
    AND TRIM(storage_path) LIKE (auth.uid()::TEXT || '/%')
    AND storage_path NOT LIKE '%..%'
    AND (
      (
        image_kind = 'evidence'
        AND report_id IS NOT NULL
        AND EXISTS (
          SELECT 1
          FROM public.waste_reports wr
          WHERE wr.id = report_id
            AND wr.reporter_id = auth.uid()
        )
      )
      OR (
        image_kind = 'resolution_proof'
        AND incident_id IS NOT NULL
        AND EXISTS (
          SELECT 1
          FROM public.waste_incidents wi
          WHERE wi.id = incident_id
            AND (
              public.is_authority_staff_for(wi.assigned_authority_id)
              OR public.is_team_member_for(wi.assigned_team_id)
              OR public.has_role('admin')
            )
        )
      )
      OR public.has_role('admin')
    )
  );

DROP POLICY IF EXISTS "Scoped read waste report images in storage" ON storage.objects;
CREATE POLICY "Scoped read waste report images in storage"
  ON storage.objects FOR SELECT
  TO authenticated
  USING (
    bucket_id = 'waste-report-images'
    AND (
      (storage.foldername(name))[1] = auth.uid()::TEXT
      OR EXISTS (
        SELECT 1
        FROM public.report_images ri
        LEFT JOIN public.waste_reports wr ON wr.id = ri.report_id
        LEFT JOIN public.waste_incidents wi
          ON wi.id = COALESCE(ri.incident_id, wr.incident_id)
        WHERE ri.storage_path = name
          AND (
            wr.reporter_id = auth.uid()
            OR public.is_authority_staff_for(wi.assigned_authority_id)
            OR public.is_team_member_for(wi.assigned_team_id)
            OR public.has_role('admin')
          )
      )
    )
  );

-- -----------------------------------------------------------------------------
-- 7. Geospatial & Citizen Submission RPCs
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.find_nearby_authorities(
  p_latitude DOUBLE PRECISION,
  p_longitude DOUBLE PRECISION,
  p_radius_meters DOUBLE PRECISION DEFAULT 20000
)
RETURNS TABLE (
  id UUID,
  name TEXT,
  authority_type public.authority_type,
  contact_phone TEXT,
  contact_email TEXT,
  address TEXT,
  latitude DOUBLE PRECISION,
  longitude DOUBLE PRECISION,
  service_radius_km NUMERIC,
  distance_meters DOUBLE PRECISION
)
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = public, extensions
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_point geography;
  v_radius DOUBLE PRECISION;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication is required.';
  END IF;
  IF p_latitude IS NULL OR p_latitude < -90 OR p_latitude > 90 THEN
    RAISE EXCEPTION 'Invalid latitude.';
  END IF;
  IF p_longitude IS NULL OR p_longitude < -180 OR p_longitude > 180 THEN
    RAISE EXCEPTION 'Invalid longitude.';
  END IF;
  IF p_radius_meters IS NULL OR p_radius_meters <= 0 THEN
    RAISE EXCEPTION 'Search radius must be positive.';
  END IF;

  v_radius := LEAST(p_radius_meters, 100000.0);
  v_point := ST_SetSRID(ST_MakePoint(p_longitude, p_latitude), 4326)::geography;

  RETURN QUERY
  SELECT
    a.id,
    a.name,
    a.authority_type,
    a.contact_phone,
    a.contact_email,
    a.address,
    a.latitude,
    a.longitude,
    a.service_radius_km,
    ST_Distance(a.location, v_point) AS distance_meters
  FROM public.authorities a
  WHERE a.is_active = TRUE
    AND ST_DWithin(a.location, v_point, v_radius)
    AND ST_Distance(a.location, v_point) <= (a.service_radius_km * 1000.0)
  ORDER BY distance_meters ASC;
END;
$$;

CREATE OR REPLACE FUNCTION public.find_nearby_open_incidents(
  p_latitude DOUBLE PRECISION,
  p_longitude DOUBLE PRECISION,
  p_category public.waste_category,
  p_radius_meters DOUBLE PRECISION DEFAULT 50
)
RETURNS TABLE (
  id UUID,
  primary_category public.waste_category,
  status public.report_status,
  report_count INTEGER,
  address_text TEXT,
  latitude DOUBLE PRECISION,
  longitude DOUBLE PRECISION,
  distance_meters DOUBLE PRECISION
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_is_active BOOLEAN;
  v_point geography;
  v_radius DOUBLE PRECISION;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication is required.';
  END IF;

  SELECT p.is_active INTO v_is_active
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF v_is_active IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'Active user profile is required.';
  END IF;

  IF p_latitude IS NULL OR p_latitude < -90 OR p_latitude > 90 THEN
    RAISE EXCEPTION 'Invalid latitude.';
  END IF;
  IF p_longitude IS NULL OR p_longitude < -180 OR p_longitude > 180 THEN
    RAISE EXCEPTION 'Invalid longitude.';
  END IF;
  IF p_radius_meters IS NULL OR p_radius_meters <= 0 THEN
    RAISE EXCEPTION 'Search radius must be positive.';
  END IF;

  v_radius := LEAST(p_radius_meters, 5000.0);
  v_point := ST_SetSRID(ST_MakePoint(p_longitude, p_latitude), 4326)::geography;

  RETURN QUERY
  SELECT
    i.id,
    i.primary_category,
    i.status,
    i.report_count,
    i.address_text,
    i.latitude,
    i.longitude,
    ST_Distance(i.location, v_point) AS distance_meters
  FROM public.waste_incidents i
  WHERE i.primary_category = p_category
    AND i.status <> 'resolved'
    AND ST_DWithin(i.location, v_point, v_radius)
  ORDER BY distance_meters ASC
  LIMIT 25;
END;
$$;

CREATE OR REPLACE FUNCTION public.create_citizen_waste_report(
  p_category public.waste_category,
  p_description TEXT,
  p_latitude DOUBLE PRECISION,
  p_longitude DOUBLE PRECISION,
  p_address_text TEXT DEFAULT NULL,
  p_ward_id UUID DEFAULT NULL,
  p_storage_path TEXT DEFAULT NULL,
  p_image_byte_size INTEGER DEFAULT NULL,
  p_group_radius_meters DOUBLE PRECISION DEFAULT 50
)
RETURNS public.waste_reports
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_is_active BOOLEAN;
  v_point geography;
  v_group_radius DOUBLE PRECISION;
  v_clean_path TEXT;
  v_incident_id UUID;
  v_incident_status public.report_status;
  v_authority_id UUID;
  v_team_id UUID;
  v_created_report public.waste_reports;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication is required to submit a waste report.';
  END IF;

  SELECT p.is_active INTO v_is_active
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF v_is_active IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'Active user profile is required to submit a report.';
  END IF;

  IF p_latitude IS NULL OR p_latitude < -90 OR p_latitude > 90 THEN
    RAISE EXCEPTION 'Invalid latitude.';
  END IF;
  IF p_longitude IS NULL OR p_longitude < -180 OR p_longitude > 180 THEN
    RAISE EXCEPTION 'Invalid longitude.';
  END IF;
  IF p_group_radius_meters IS NULL OR p_group_radius_meters <= 0 THEN
    RAISE EXCEPTION 'Grouping radius must be positive.';
  END IF;

  v_clean_path := NULLIF(TRIM(COALESCE(p_storage_path, '')), '');
  IF v_clean_path IS NOT NULL THEN
    IF v_clean_path NOT LIKE (v_user_id::TEXT || '/%')
       OR v_clean_path LIKE '%..%' THEN
      RAISE EXCEPTION 'Invalid image storage path for authenticated user.';
    END IF;
    IF p_image_byte_size IS NOT NULL
       AND (p_image_byte_size <= 0 OR p_image_byte_size > 5242880) THEN
      RAISE EXCEPTION 'Image byte size exceeds allowed limit.';
    END IF;
  END IF;

  v_group_radius := LEAST(p_group_radius_meters, 250.0);
  v_point := ST_SetSRID(ST_MakePoint(p_longitude, p_latitude), 4326)::geography;

  SELECT i.id, i.status, i.assigned_authority_id, i.assigned_team_id
  INTO v_incident_id, v_incident_status, v_authority_id, v_team_id
  FROM public.waste_incidents i
  WHERE i.primary_category = p_category
    AND i.status <> 'resolved'
    AND ST_DWithin(i.location, v_point, v_group_radius)
  ORDER BY ST_Distance(i.location, v_point) ASC
  LIMIT 1
  FOR UPDATE;

  IF v_incident_id IS NULL THEN
    SELECT a.id
    INTO v_authority_id
    FROM public.find_nearby_authorities(p_latitude, p_longitude, 20000) a
    LIMIT 1;

    v_incident_status := 'submitted';

    INSERT INTO public.waste_incidents (
      primary_category,
      ward_id,
      assigned_authority_id,
      latitude,
      longitude,
      address_text,
      status,
      report_count,
      priority_score
    )
    VALUES (
      p_category,
      p_ward_id,
      v_authority_id,
      p_latitude,
      p_longitude,
      p_address_text,
      'submitted',
      1,
      1
    )
    RETURNING id INTO v_incident_id;
  ELSE
    UPDATE public.waste_incidents
    SET report_count = report_count + 1,
        priority_score = priority_score + 1
    WHERE id = v_incident_id;
  END IF;

  INSERT INTO public.waste_reports (
    incident_id,
    reporter_id,
    ward_id,
    assigned_authority_id,
    assigned_team_id,
    category,
    description,
    latitude,
    longitude,
    address_text,
    status
  )
  VALUES (
    v_incident_id,
    v_user_id,
    p_ward_id,
    v_authority_id,
    v_team_id,
    p_category,
    COALESCE(p_description, ''),
    p_latitude,
    p_longitude,
    p_address_text,
    v_incident_status
  )
  RETURNING * INTO v_created_report;

  IF v_clean_path IS NOT NULL THEN
    INSERT INTO public.report_images (
      report_id,
      incident_id,
      uploaded_by,
      storage_path,
      image_kind,
      byte_size
    )
    VALUES (
      v_created_report.id,
      v_incident_id,
      v_user_id,
      v_clean_path,
      'evidence',
      p_image_byte_size
    );
  END IF;

  INSERT INTO public.report_status_history (
    incident_id,
    report_id,
    from_status,
    to_status,
    changed_by,
    note
  )
  VALUES (
    v_incident_id,
    v_created_report.id,
    NULL,
    v_incident_status,
    v_user_id,
    'Citizen waste report submitted'
  );

  RETURN v_created_report;
END;
$$;

-- -----------------------------------------------------------------------------
-- 8. Two-Step Collection Proof & Authority Verification Workflow RPCs
-- -----------------------------------------------------------------------------
-- Step A: Collection team (or assigned authority) submits pickup proof photo.
-- Records unverified completion (is_verified = FALSE, verified_at = NULL) and
-- keeps the incident status non-resolved ('in_progress') until verified.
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
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication is required.';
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
    RAISE EXCEPTION 'Not authorized to submit completion proof for this incident.';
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
    is_verified
  )
  VALUES (
    p_incident_id,
    v_incident.assigned_authority_id,
    v_incident.assigned_team_id,
    v_user_id,
    v_proof_image_id,
    COALESCE(NULLIF(TRIM(COALESCE(p_note, '')), ''), 'Collection proof submitted; awaiting authority verification.'),
    NOW(),
    NULL,
    NULL,
    FALSE
  )
  ON CONFLICT (incident_id) DO UPDATE
  SET team_id = COALESCE(EXCLUDED.team_id, public.report_resolutions.team_id),
      resolved_by = EXCLUDED.resolved_by,
      verification_image_id = EXCLUDED.verification_image_id,
      resolution_notes = COALESCE(
        NULLIF(TRIM(COALESCE(p_note, '')), ''),
        public.report_resolutions.resolution_notes
      ),
      collected_at = NOW(),
      verified_at = NULL,
      verified_by = NULL,
      is_verified = FALSE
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
    COALESCE(
      NULLIF(TRIM(COALESCE(p_note, '')), ''),
      'Collection proof submitted; pending municipal authority verification'
    )
  );

  RETURN v_resolution;
END;
$$;

-- Step B: Municipal authority (or admin) verifies submitted proof and resolves.
-- Collection teams are explicitly prevented from self-verifying their own work.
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
    RAISE EXCEPTION 'Authentication is required.';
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
    RAISE EXCEPTION 'Only assigned municipal authority staff or administrators can verify resolution.';
  END IF;

  SELECT * INTO v_resolution
  FROM public.report_resolutions
  WHERE incident_id = p_incident_id
  FOR UPDATE;

  IF v_resolution.id IS NULL OR v_resolution.verification_image_id IS NULL THEN
    RAISE EXCEPTION 'Resolution proof image must be submitted before authority verification.';
  END IF;

  -- Prevent a user who acts as collection team member from verifying their own submission.
  IF v_resolution.resolved_by = v_user_id
     AND public.is_team_member_for(v_incident.assigned_team_id)
     AND NOT public.has_role('admin') THEN
    RAISE EXCEPTION 'Collection submitter cannot self-verify their own cleanup submission.';
  END IF;

  UPDATE public.report_resolutions
  SET is_verified = TRUE,
      verified_at = NOW(),
      verified_by = v_user_id,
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

-- Hardened status transition RPC:
-- - Direct transitions to 'resolved' are blocked unless verified via report_resolutions.
-- - Collection teams cannot self-resolve incidents.
CREATE OR REPLACE FUNCTION public.transition_incident_status(
  p_incident_id UUID,
  p_to_status public.report_status,
  p_note TEXT DEFAULT NULL,
  p_verification_storage_path TEXT DEFAULT NULL
)
RETURNS public.waste_incidents
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_incident public.waste_incidents;
  v_from_status public.report_status;
  v_is_authority_or_admin BOOLEAN;
  v_is_team BOOLEAN;
  v_has_verified_resolution BOOLEAN;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication is required.';
  END IF;

  SELECT * INTO v_incident
  FROM public.waste_incidents
  WHERE id = p_incident_id
  FOR UPDATE;

  IF v_incident.id IS NULL THEN
    RAISE EXCEPTION 'Waste incident % not found.', p_incident_id;
  END IF;

  v_is_authority_or_admin :=
    public.is_authority_staff_for(v_incident.assigned_authority_id)
    OR public.has_role('admin');
  v_is_team := public.is_team_member_for(v_incident.assigned_team_id);

  IF NOT (v_is_authority_or_admin OR v_is_team) THEN
    RAISE EXCEPTION 'Not authorized to update status for this assigned incident.';
  END IF;

  IF p_to_status = 'resolved' THEN
    IF NOT v_is_authority_or_admin THEN
      RAISE EXCEPTION 'Collection teams cannot resolve incidents directly. Submit proof via submit_collection_completion for authority verification.';
    END IF;

    -- Require prior authority verification in report_resolutions; resolution
    -- proof submission alone cannot mark an incident resolved.
    SELECT EXISTS (
      SELECT 1
      FROM public.report_resolutions rr
      WHERE rr.incident_id = p_incident_id
        AND rr.is_verified = TRUE
        AND rr.verified_at IS NOT NULL
        AND rr.verified_by IS NOT NULL
        AND rr.verification_image_id IS NOT NULL
    ) INTO v_has_verified_resolution;

    IF NOT v_has_verified_resolution THEN
      RAISE EXCEPTION 'Incident cannot be marked resolved without verified resolution proof. Submit proof via submit_collection_completion and approve via verify_incident_resolution.';
    END IF;
  END IF;

  v_from_status := v_incident.status;

  IF p_to_status <> 'resolved' AND v_from_status = 'resolved' THEN
    IF NOT v_is_authority_or_admin THEN
      RAISE EXCEPTION 'Only authority staff or administrators may reopen a resolved incident.';
    END IF;

    UPDATE public.report_resolutions
    SET is_verified = FALSE,
        verified_at = NULL,
        verified_by = NULL
    WHERE incident_id = p_incident_id;
  END IF;

  UPDATE public.waste_incidents
  SET status = p_to_status,
      resolved_at = CASE
        WHEN p_to_status = 'resolved' THEN COALESCE(resolved_at, NOW())
        ELSE NULL
      END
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
    p_to_status,
    v_user_id,
    p_note
  );

  RETURN v_incident;
END;
$$;

-- -----------------------------------------------------------------------------
-- 9. Explicit Function EXECUTE Privileges (Revoke PUBLIC/anon)
-- -----------------------------------------------------------------------------
REVOKE ALL ON FUNCTION public.set_updated_at() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.handle_new_auth_user() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.guard_profile_self_update() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.guard_waste_report_update() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sync_incident_fields_to_reports() FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.has_role(public.app_role) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.has_role(public.app_role) TO authenticated;

REVOKE ALL ON FUNCTION public.is_authority_staff_for(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_authority_staff_for(UUID) TO authenticated;

REVOKE ALL ON FUNCTION public.is_team_member_for(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_team_member_for(UUID) TO authenticated;

REVOKE ALL ON FUNCTION public.find_nearby_authorities(
  DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.find_nearby_authorities(
  DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION
) TO authenticated;

REVOKE ALL ON FUNCTION public.find_nearby_open_incidents(
  DOUBLE PRECISION, DOUBLE PRECISION, public.waste_category, DOUBLE PRECISION
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.find_nearby_open_incidents(
  DOUBLE PRECISION, DOUBLE PRECISION, public.waste_category, DOUBLE PRECISION
) TO authenticated;

REVOKE ALL ON FUNCTION public.create_citizen_waste_report(
  public.waste_category, TEXT, DOUBLE PRECISION, DOUBLE PRECISION,
  TEXT, UUID, TEXT, INTEGER, DOUBLE PRECISION
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_citizen_waste_report(
  public.waste_category, TEXT, DOUBLE PRECISION, DOUBLE PRECISION,
  TEXT, UUID, TEXT, INTEGER, DOUBLE PRECISION
) TO authenticated;

REVOKE ALL ON FUNCTION public.submit_collection_completion(
  UUID, TEXT, TEXT, INTEGER
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_collection_completion(
  UUID, TEXT, TEXT, INTEGER
) TO authenticated;

REVOKE ALL ON FUNCTION public.verify_incident_resolution(
  UUID, TEXT
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.verify_incident_resolution(
  UUID, TEXT
) TO authenticated;

REVOKE ALL ON FUNCTION public.transition_incident_status(
  UUID, public.report_status, TEXT, TEXT
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.transition_incident_status(
  UUID, public.report_status, TEXT, TEXT
) TO authenticated;
