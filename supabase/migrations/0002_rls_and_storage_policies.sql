-- =============================================================================
-- EcoCycle: Row Level Security (RLS), Transactional RPCs & Storage Policies
-- Migration 0002
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Automatic Profile & Default Citizen Role on Auth Signup
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.handle_new_auth_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.profiles (id, full_name)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data ->> 'full_name', '')
  )
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.user_roles (user_id, role)
  VALUES (NEW.id, 'citizen')
  ON CONFLICT (user_id, role) DO NOTHING;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_auth_user();

-- -----------------------------------------------------------------------------
-- 2. RBAC & Assignment Helper Functions
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.has_role(p_role public.app_role)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.user_roles ur
    WHERE ur.user_id = auth.uid()
      AND ur.role = p_role
  );
$$;

CREATE OR REPLACE FUNCTION public.is_authority_staff_for(p_authority_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT p_authority_id IS NOT NULL
    AND EXISTS (
      SELECT 1
      FROM public.authority_staff ast
      WHERE ast.authority_id = p_authority_id
        AND ast.user_id = auth.uid()
    );
$$;

CREATE OR REPLACE FUNCTION public.is_team_member_for(p_team_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT p_team_id IS NOT NULL
    AND EXISTS (
      SELECT 1
      FROM public.team_members tm
      WHERE tm.team_id = p_team_id
        AND tm.user_id = auth.uid()
    );
$$;

-- -----------------------------------------------------------------------------
-- 3. Enable RLS Across All Public Tables
-- -----------------------------------------------------------------------------
ALTER TABLE public.wards ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_roles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.authorities ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.authority_wards ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.authority_staff ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.collection_teams ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.team_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.waste_incidents ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.waste_reports ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.report_images ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.report_status_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.report_resolutions ENABLE ROW LEVEL SECURITY;

-- Reference Data (Authenticated Users)
DROP POLICY IF EXISTS "Authenticated read wards" ON public.wards;
CREATE POLICY "Authenticated read wards"
  ON public.wards FOR SELECT
  TO authenticated
  USING (TRUE);

DROP POLICY IF EXISTS "Authenticated read active authorities" ON public.authorities;
CREATE POLICY "Authenticated read active authorities"
  ON public.authorities FOR SELECT
  TO authenticated
  USING (is_active = TRUE OR public.is_authority_staff_for(id) OR public.has_role('admin'));

DROP POLICY IF EXISTS "Authenticated read authority wards" ON public.authority_wards;
CREATE POLICY "Authenticated read authority wards"
  ON public.authority_wards FOR SELECT
  TO authenticated
  USING (TRUE);

-- Profiles & Roles (Citizens access only their own profile)
DROP POLICY IF EXISTS "Citizens read own profile" ON public.profiles;
CREATE POLICY "Citizens read own profile"
  ON public.profiles FOR SELECT
  TO authenticated
  USING (id = auth.uid() OR public.has_role('admin'));

DROP POLICY IF EXISTS "Citizens update own profile" ON public.profiles;
CREATE POLICY "Citizens update own profile"
  ON public.profiles FOR UPDATE
  TO authenticated
  USING (id = auth.uid())
  WITH CHECK (id = auth.uid());

DROP POLICY IF EXISTS "Users read own roles" ON public.user_roles;
CREATE POLICY "Users read own roles"
  ON public.user_roles FOR SELECT
  TO authenticated
  USING (user_id = auth.uid() OR public.has_role('admin'));

-- Staff & Collection Teams
DROP POLICY IF EXISTS "Staff read own authority memberships" ON public.authority_staff;
CREATE POLICY "Staff read own authority memberships"
  ON public.authority_staff FOR SELECT
  TO authenticated
  USING (user_id = auth.uid() OR public.has_role('admin'));

DROP POLICY IF EXISTS "Collection teams and authorities read teams" ON public.collection_teams;
CREATE POLICY "Collection teams and authorities read teams"
  ON public.collection_teams FOR SELECT
  TO authenticated
  USING (
    public.is_team_member_for(id)
    OR public.is_authority_staff_for(authority_id)
    OR public.has_role('admin')
  );

DROP POLICY IF EXISTS "Team members read own memberships" ON public.team_members;
CREATE POLICY "Team members read own memberships"
  ON public.team_members FOR SELECT
  TO authenticated
  USING (
    user_id = auth.uid()
    OR EXISTS (
      SELECT 1
      FROM public.collection_teams ct
      WHERE ct.id = team_id
        AND public.is_authority_staff_for(ct.authority_id)
    )
    OR public.has_role('admin')
  );

-- Waste Incidents (Scoped to reporters, assigned authorities, and assigned teams)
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
    OR public.is_team_member_for(assigned_team_id)
    OR public.has_role('admin')
  );

-- Waste Reports (Citizens own reports; authorities & collection teams assigned work)
DROP POLICY IF EXISTS "Citizens, authorities, and teams read assigned reports" ON public.waste_reports;
CREATE POLICY "Citizens, authorities, and teams read assigned reports"
  ON public.waste_reports FOR SELECT
  TO authenticated
  USING (
    reporter_id = auth.uid()
    OR public.is_authority_staff_for(assigned_authority_id)
    OR public.is_team_member_for(assigned_team_id)
    OR public.has_role('admin')
  );

DROP POLICY IF EXISTS "Citizens insert own waste reports" ON public.waste_reports;
CREATE POLICY "Citizens insert own waste reports"
  ON public.waste_reports FOR INSERT
  TO authenticated
  WITH CHECK (reporter_id = auth.uid());

DROP POLICY IF EXISTS "Authorities and teams update assigned reports" ON public.waste_reports;
CREATE POLICY "Authorities and teams update assigned reports"
  ON public.waste_reports FOR UPDATE
  TO authenticated
  USING (
    public.is_authority_staff_for(assigned_authority_id)
    OR public.is_team_member_for(assigned_team_id)
    OR public.has_role('admin')
  )
  WITH CHECK (
    public.is_authority_staff_for(assigned_authority_id)
    OR public.is_team_member_for(assigned_team_id)
    OR public.has_role('admin')
  );

-- Report Images
DROP POLICY IF EXISTS "Scoped read report images" ON public.report_images;
CREATE POLICY "Scoped read report images"
  ON public.report_images FOR SELECT
  TO authenticated
  USING (
    uploaded_by = auth.uid()
    OR EXISTS (
      SELECT 1
      FROM public.waste_reports wr
      WHERE wr.id = report_id
        AND (
          wr.reporter_id = auth.uid()
          OR public.is_authority_staff_for(wr.assigned_authority_id)
          OR public.is_team_member_for(wr.assigned_team_id)
        )
    )
    OR EXISTS (
      SELECT 1
      FROM public.waste_incidents wi
      WHERE wi.id = incident_id
        AND (
          public.is_authority_staff_for(wi.assigned_authority_id)
          OR public.is_team_member_for(wi.assigned_team_id)
        )
    )
    OR public.has_role('admin')
  );

DROP POLICY IF EXISTS "Authenticated insert own report images" ON public.report_images;
CREATE POLICY "Authenticated insert own report images"
  ON public.report_images FOR INSERT
  TO authenticated
  WITH CHECK (uploaded_by = auth.uid());

-- Status Audit History
DROP POLICY IF EXISTS "Scoped read status history" ON public.report_status_history;
CREATE POLICY "Scoped read status history"
  ON public.report_status_history FOR SELECT
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.waste_reports wr
      WHERE wr.incident_id = incident_id
        AND wr.reporter_id = auth.uid()
    )
    OR EXISTS (
      SELECT 1
      FROM public.waste_incidents wi
      WHERE wi.id = incident_id
        AND (
          public.is_authority_staff_for(wi.assigned_authority_id)
          OR public.is_team_member_for(wi.assigned_team_id)
        )
    )
    OR public.has_role('admin')
  );

-- Report Resolutions
DROP POLICY IF EXISTS "Scoped read report resolutions" ON public.report_resolutions;
CREATE POLICY "Scoped read report resolutions"
  ON public.report_resolutions FOR SELECT
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.waste_reports wr
      WHERE wr.incident_id = incident_id
        AND wr.reporter_id = auth.uid()
    )
    OR public.is_authority_staff_for(authority_id)
    OR public.is_team_member_for(team_id)
    OR public.has_role('admin')
  );

DROP POLICY IF EXISTS "Authorities and teams record resolutions" ON public.report_resolutions;
CREATE POLICY "Authorities and teams record resolutions"
  ON public.report_resolutions FOR INSERT
  TO authenticated
  WITH CHECK (
    resolved_by = auth.uid()
    AND (
      public.is_authority_staff_for(authority_id)
      OR public.is_team_member_for(team_id)
      OR public.has_role('admin')
    )
  );

-- -----------------------------------------------------------------------------
-- 4. Transactional RPCs for Multi-User Incident Grouping & Status Updates
-- -----------------------------------------------------------------------------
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
SET search_path = public
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_incident_id UUID;
  v_incident_status public.report_status;
  v_authority_id UUID;
  v_team_id UUID;
  v_created_report public.waste_reports;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication is required to submit a waste report.';
  END IF;

  -- Check for an existing unresolved incident within grouping radius.
  SELECT i.id, i.status, i.assigned_authority_id, i.assigned_team_id
  INTO v_incident_id, v_incident_status, v_authority_id, v_team_id
  FROM public.waste_incidents i
  WHERE i.primary_category = p_category
    AND i.status <> 'resolved'
    AND ST_DWithin(
      i.location,
      ST_SetSRID(ST_MakePoint(p_longitude, p_latitude), 4326)::geography,
      p_group_radius_meters
    )
  ORDER BY ST_Distance(
    i.location,
    ST_SetSRID(ST_MakePoint(p_longitude, p_latitude), 4326)::geography
  ) ASC
  LIMIT 1;

  IF v_incident_id IS NULL THEN
    -- Discover nearest active authority within 20 km if configured.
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

  IF p_storage_path IS NOT NULL AND LENGTH(TRIM(p_storage_path)) > 0 THEN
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
      p_storage_path,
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

CREATE OR REPLACE FUNCTION public.transition_incident_status(
  p_incident_id UUID,
  p_to_status public.report_status,
  p_note TEXT DEFAULT NULL,
  p_verification_storage_path TEXT DEFAULT NULL
)
RETURNS public.waste_incidents
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_incident public.waste_incidents;
  v_from_status public.report_status;
  v_verification_image_id UUID;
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
    OR public.is_team_member_for(v_incident.assigned_team_id)
    OR public.has_role('admin')
  ) THEN
    RAISE EXCEPTION 'Not authorized to update status for this assigned incident.';
  END IF;

  v_from_status := v_incident.status;

  UPDATE public.waste_incidents
  SET status = p_to_status,
      resolved_at = CASE
        WHEN p_to_status = 'resolved' THEN COALESCE(resolved_at, NOW())
        ELSE NULL
      END
  WHERE id = p_incident_id
  RETURNING * INTO v_incident;

  -- Propagate incident status to all linked citizen reports.
  UPDATE public.waste_reports
  SET status = p_to_status
  WHERE incident_id = p_incident_id;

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

  IF p_to_status = 'resolved' THEN
    IF p_verification_storage_path IS NOT NULL AND LENGTH(TRIM(p_verification_storage_path)) > 0 THEN
      INSERT INTO public.report_images (
        incident_id,
        uploaded_by,
        storage_path,
        image_kind
      )
      VALUES (
        p_incident_id,
        v_user_id,
        p_verification_storage_path,
        'resolution_proof'
      )
      RETURNING id INTO v_verification_image_id;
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
      is_verified
    )
    VALUES (
      p_incident_id,
      v_incident.assigned_authority_id,
      v_incident.assigned_team_id,
      v_user_id,
      v_verification_image_id,
      p_note,
      NOW(),
      NOW(),
      v_verification_image_id IS NOT NULL
    )
    ON CONFLICT (incident_id) DO UPDATE
    SET resolved_by = EXCLUDED.resolved_by,
        verification_image_id = COALESCE(EXCLUDED.verification_image_id, public.report_resolutions.verification_image_id),
        resolution_notes = COALESCE(EXCLUDED.resolution_notes, public.report_resolutions.resolution_notes),
        verified_at = NOW(),
        is_verified = (COALESCE(EXCLUDED.verification_image_id, public.report_resolutions.verification_image_id) IS NOT NULL);
  END IF;

  RETURN v_incident;
END;
$$;

-- -----------------------------------------------------------------------------
-- 5. Private Supabase Storage Bucket & Scoped Access Policies
-- -----------------------------------------------------------------------------
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'waste-report-images',
  'waste-report-images',
  FALSE,
  5242880,
  ARRAY['image/jpeg', 'image/png', 'image/webp']
)
ON CONFLICT (id) DO NOTHING;

DROP POLICY IF EXISTS "Authenticated users upload to own folder" ON storage.objects;
CREATE POLICY "Authenticated users upload to own folder"
  ON storage.objects FOR INSERT
  TO authenticated
  WITH CHECK (
    bucket_id = 'waste-report-images'
    AND (storage.foldername(name))[1] = auth.uid()::TEXT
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
        JOIN public.waste_incidents wi ON wi.id = ri.incident_id
        WHERE ri.storage_path = name
          AND (
            public.is_authority_staff_for(wi.assigned_authority_id)
            OR public.is_team_member_for(wi.assigned_team_id)
            OR public.has_role('admin')
          )
      )
    )
  );
