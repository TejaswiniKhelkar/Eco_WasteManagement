-- =============================================================================
-- EcoCycle: Automatic Ward Detection & Geospatial Boundary Management
-- Migration 0013 (Task 8C Proposal)
-- Preserves existing 0001-0012 migrations. Do not deploy without review.
-- =============================================================================
-- Adds:
-- 1. PostGIS coordinate -> ward detection RPC (ST_Covers + hierarchy specificity)
-- 2. Automatic server-side ward detection inside create_citizen_waste_report
-- 3. Privacy-safe viewport ward boundaries & stats RPC
-- 4. Admin-only boundary audit, geometry validation & overlap check RPCs

CREATE INDEX IF NOT EXISTS idx_wards_level_name ON public.wards(level, name);

-- -----------------------------------------------------------------------------
-- 1. Automatic Ward Detection by GPS Coordinates (ST_Covers + Hierarchy)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.detect_ward_for_coordinates(
  p_latitude DOUBLE PRECISION,
  p_longitude DOUBLE PRECISION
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
  is_ambiguous BOOLEAN,
  overlap_count INTEGER,
  hierarchy_chain JSONB
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_is_active BOOLEAN;
  v_point_geom geometry;
  v_match RECORD;
  v_overlap_count INTEGER := 0;
  v_hierarchy JSONB := '[]'::JSONB;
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

  IF p_latitude IS NULL
     OR p_latitude < -90 OR p_latitude > 90
     OR p_longitude IS NULL
     OR p_longitude < -180 OR p_longitude > 180 THEN
    RAISE EXCEPTION 'Valid latitude and longitude coordinates are required.';
  END IF;

  v_point_geom := ST_SetSRID(ST_MakePoint(p_longitude, p_latitude), 4326);

  SELECT
    w.*,
    COUNT(*) OVER (PARTITION BY w.level) AS level_match_count
  INTO v_match
  FROM public.wards w
  WHERE w.boundary IS NOT NULL
    AND ST_Covers(w.boundary::geometry, v_point_geom)
  ORDER BY
    CASE w.level
      WHEN 'street' THEN 1
      WHEN 'locality' THEN 2
      WHEN 'ward' THEN 3
      WHEN 'village' THEN 4
      WHEN 'city' THEN 5
    END ASC,
    ST_Area(w.boundary) ASC NULLS LAST,
    w.id ASC
  LIMIT 1;

  IF v_match.id IS NULL THEN
    RETURN;
  END IF;

  v_overlap_count := GREATEST(COALESCE(v_match.level_match_count, 1), 1)::INTEGER;

  WITH RECURSIVE lineage AS (
    SELECT
      w.id,
      w.parent_id,
      w.name,
      w.code,
      w.level,
      0 AS depth
    FROM public.wards w
    WHERE w.id = v_match.id

    UNION ALL

    SELECT
      p.id,
      p.parent_id,
      p.name,
      p.code,
      p.level,
      l.depth + 1
    FROM public.wards p
    JOIN lineage l ON p.id = l.parent_id
    WHERE l.depth < 6
  )
  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'id', l.id,
        'name', l.name,
        'code', l.code,
        'level', l.level::TEXT
      )
      ORDER BY l.depth DESC
    ),
    '[]'::JSONB
  ) INTO v_hierarchy
  FROM lineage l;

  RETURN QUERY
  SELECT
    v_match.id,
    v_match.name,
    v_match.code,
    v_match.level,
    v_match.parent_id,
    v_match.city,
    v_match.village,
    v_match.area,
    (v_overlap_count > 1) AS is_ambiguous,
    v_overlap_count,
    v_hierarchy;
END;
$$;

-- -----------------------------------------------------------------------------
-- 2. Enhance create_citizen_waste_report to Auto-Detect Ward via Boundary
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
SET search_path = public, extensions
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_is_active BOOLEAN;
  v_point geography;
  v_group_radius DOUBLE PRECISION;
  v_clean_path TEXT;
  v_resolved_ward_id UUID;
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

  -- Server-verified spatial ward detection takes precedence over client hint;
  -- leaves ward_id NULL if coordinates fall outside all registered polygons.
  SELECT d.ward_id INTO v_resolved_ward_id
  FROM public.detect_ward_for_coordinates(p_latitude, p_longitude) d
  LIMIT 1;

  IF v_resolved_ward_id IS NULL AND p_ward_id IS NOT NULL THEN
    SELECT w.id INTO v_resolved_ward_id
    FROM public.wards w
    WHERE w.id = p_ward_id;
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
      v_resolved_ward_id,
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
        priority_score = priority_score + 1,
        ward_id = COALESCE(ward_id, v_resolved_ward_id)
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
    v_resolved_ward_id,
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
-- 3. Privacy-Safe Viewport Ward Boundaries & Canonical Counts RPC
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_ward_boundaries_in_viewport(
  p_min_lat DOUBLE PRECISION DEFAULT -90,
  p_min_lon DOUBLE PRECISION DEFAULT -180,
  p_max_lat DOUBLE PRECISION DEFAULT 90,
  p_max_lon DOUBLE PRECISION DEFAULT 180,
  p_level public.administrative_level DEFAULT NULL,
  p_include_missing_boundaries BOOLEAN DEFAULT FALSE,
  p_limit INTEGER DEFAULT 100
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
  centroid_lat DOUBLE PRECISION,
  centroid_lon DOUBLE PRECISION,
  boundary_geojson JSONB,
  total_incidents INTEGER,
  active_incidents INTEGER,
  verified_resolved_incidents INTEGER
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
  v_bbox geometry;
  v_limit INTEGER;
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

  IF p_min_lat IS NULL OR p_max_lat IS NULL
     OR p_min_lon IS NULL OR p_max_lon IS NULL
     OR p_min_lat < -90 OR p_max_lat > 90 OR p_min_lat >= p_max_lat
     OR p_min_lon < -180 OR p_max_lon > 180 OR p_min_lon >= p_max_lon THEN
    RAISE EXCEPTION 'Invalid map viewport bounding box.';
  END IF;

  v_is_admin := public.has_role('admin');
  v_is_authority_role := public.has_role('municipal_authority');
  v_bbox := ST_MakeEnvelope(p_min_lon, p_min_lat, p_max_lon, p_max_lat, 4326);
  v_limit := LEAST(GREATEST(COALESCE(p_limit, 100), 1), 200);

  RETURN QUERY
  SELECT
    w.id AS ward_id,
    w.name AS ward_name,
    w.code AS ward_code,
    w.level AS ward_level,
    w.parent_id,
    w.city,
    w.village,
    w.area,
    (w.boundary IS NOT NULL) AS has_boundary,
    CASE WHEN w.centroid IS NOT NULL THEN ST_Y(w.centroid::geometry) ELSE NULL END AS centroid_lat,
    CASE WHEN w.centroid IS NOT NULL THEN ST_X(w.centroid::geometry) ELSE NULL END AS centroid_lon,
    CASE WHEN w.boundary IS NOT NULL THEN ST_AsGeoJSON(w.boundary::geometry)::JSONB ELSE NULL END AS boundary_geojson,
    COALESCE(stats.total_incidents, 0)::INTEGER AS total_incidents,
    COALESCE(stats.active_incidents, 0)::INTEGER AS active_incidents,
    COALESCE(stats.verified_resolved_incidents, 0)::INTEGER AS verified_resolved_incidents
  FROM public.wards w
  LEFT JOIN LATERAL (
    SELECT
      COUNT(i.id)::INTEGER AS total_incidents,
      COUNT(i.id) FILTER (WHERE i.status <> 'resolved')::INTEGER AS active_incidents,
      COUNT(i.id) FILTER (
        WHERE i.status = 'resolved'
          AND rr.is_verified = TRUE
          AND rr.verified_at IS NOT NULL
      )::INTEGER AS verified_resolved_incidents
    FROM public.waste_incidents i
    LEFT JOIN public.report_resolutions rr ON rr.incident_id = i.id
    WHERE i.ward_id = w.id
      AND (
        v_is_admin
        OR (
          v_is_authority_role
          AND (
            public.is_authority_staff_for(i.assigned_authority_id)
            OR EXISTS (
              SELECT 1
              FROM public.authority_wards aw
              WHERE aw.ward_id = w.id
                AND public.is_authority_staff_for(aw.authority_id)
            )
          )
        )
        OR i.status <> 'submitted' -- public ward map aggregates exclude unreviewed PII
      )
  ) stats ON TRUE
  WHERE (p_level IS NULL OR w.level = p_level)
    AND (
      (w.boundary IS NOT NULL AND ST_Intersects(w.boundary::geometry, v_bbox))
      OR (p_include_missing_boundaries AND w.boundary IS NULL)
    )
  ORDER BY w.level ASC, w.name ASC
  LIMIT v_limit;
END;
$$;

-- -----------------------------------------------------------------------------
-- 4. Admin-Only Ward Boundary Inspection & GeoJSON Management RPCs
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.admin_list_wards_boundary_status()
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
  is_geometry_valid BOOLEAN,
  overlapping_ward_ids UUID[],
  centroid_lat DOUBLE PRECISION,
  centroid_lon DOUBLE PRECISION,
  boundary_geojson JSONB
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_is_active BOOLEAN;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication is required.'
      USING ERRCODE = '42501';
  END IF;

  SELECT p.is_active INTO v_is_active
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF v_is_active IS DISTINCT FROM TRUE OR NOT public.has_role('admin') THEN
    RAISE EXCEPTION 'Only active administrators may manage ward boundaries.'
      USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT
    w.id,
    w.name,
    w.code,
    w.level,
    w.parent_id,
    w.city,
    w.village,
    w.area,
    (w.boundary IS NOT NULL) AS has_boundary,
    CASE WHEN w.boundary IS NULL THEN FALSE ELSE ST_IsValid(w.boundary::geometry) END AS is_geometry_valid,
    COALESCE(
      (
        SELECT ARRAY_AGG(w2.id ORDER BY w2.name)
        FROM public.wards w2
        WHERE w2.id <> w.id
          AND w2.level = w.level
          AND w.boundary IS NOT NULL
          AND w2.boundary IS NOT NULL
          AND ST_Intersects(w.boundary::geometry, w2.boundary::geometry)
          AND ST_Area(ST_Intersection(w.boundary::geometry, w2.boundary::geometry)) > 0
      ),
      ARRAY[]::UUID[]
    ) AS overlapping_ward_ids,
    CASE WHEN w.centroid IS NOT NULL THEN ST_Y(w.centroid::geometry) ELSE NULL END,
    CASE WHEN w.centroid IS NOT NULL THEN ST_X(w.centroid::geometry) ELSE NULL END,
    CASE WHEN w.boundary IS NOT NULL THEN ST_AsGeoJSON(w.boundary::geometry)::JSONB ELSE NULL END
  FROM public.wards w
  ORDER BY w.level ASC, w.name ASC;
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_upsert_ward_boundary(
  p_ward_id UUID,
  p_geojson_text TEXT,
  p_allow_overlap BOOLEAN DEFAULT FALSE
)
RETURNS public.wards
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_is_active BOOLEAN;
  v_ward public.wards;
  v_geom geometry;
  v_overlap_names TEXT;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication is required.'
      USING ERRCODE = '42501';
  END IF;

  SELECT p.is_active INTO v_is_active
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF v_is_active IS DISTINCT FROM TRUE OR NOT public.has_role('admin') THEN
    RAISE EXCEPTION 'Only active administrators may update ward boundaries.'
      USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_ward
  FROM public.wards
  WHERE id = p_ward_id
  FOR UPDATE;

  IF v_ward.id IS NULL THEN
    RAISE EXCEPTION 'Registered ward % not found.', p_ward_id;
  END IF;

  IF p_geojson_text IS NULL OR LENGTH(TRIM(p_geojson_text)) = 0 THEN
    RAISE EXCEPTION 'GeoJSON Polygon or MultiPolygon geometry is required.';
  END IF;

  v_geom := ST_SetSRID(ST_GeomFromGeoJSON(p_geojson_text), 4326);
  IF GeometryType(v_geom) = 'POLYGON' THEN
    v_geom := ST_Multi(v_geom);
  ELSIF GeometryType(v_geom) <> 'MULTIPOLYGON' THEN
    RAISE EXCEPTION 'Ward boundary must be a GeoJSON Polygon or MultiPolygon.';
  END IF;

  IF ST_IsEmpty(v_geom) OR NOT ST_IsValid(v_geom) THEN
    RAISE EXCEPTION 'Invalid ward boundary geometry: %', ST_IsValidReason(v_geom);
  END IF;

  IF NOT p_allow_overlap THEN
    SELECT STRING_AGG(w2.name, ', ' ORDER BY w2.name) INTO v_overlap_names
    FROM public.wards w2
    WHERE w2.id <> p_ward_id
      AND w2.level = v_ward.level
      AND w2.boundary IS NOT NULL
      AND ST_Intersects(v_geom, w2.boundary::geometry)
      AND ST_Area(ST_Intersection(v_geom, w2.boundary::geometry)) > 0;

    IF v_overlap_names IS NOT NULL THEN
      RAISE EXCEPTION 'Boundary overlaps existing ward(s) at level %: %', v_ward.level, v_overlap_names;
    END IF;
  END IF;

  UPDATE public.wards
  SET boundary = v_geom::geography,
      centroid = ST_PointOnSurface(v_geom)::geography
  WHERE id = p_ward_id
  RETURNING * INTO v_ward;

  RETURN v_ward;
END;
$$;

-- -----------------------------------------------------------------------------
-- 5. Function Privileges & Revocations
-- -----------------------------------------------------------------------------
REVOKE ALL ON FUNCTION public.detect_ward_for_coordinates(
  DOUBLE PRECISION, DOUBLE PRECISION
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.detect_ward_for_coordinates(
  DOUBLE PRECISION, DOUBLE PRECISION
) TO authenticated;

REVOKE ALL ON FUNCTION public.create_citizen_waste_report(
  public.waste_category, TEXT, DOUBLE PRECISION, DOUBLE PRECISION,
  TEXT, UUID, TEXT, INTEGER, DOUBLE PRECISION
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_citizen_waste_report(
  public.waste_category, TEXT, DOUBLE PRECISION, DOUBLE PRECISION,
  TEXT, UUID, TEXT, INTEGER, DOUBLE PRECISION
) TO authenticated;

REVOKE ALL ON FUNCTION public.get_ward_boundaries_in_viewport(
  DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION,
  public.administrative_level, BOOLEAN, INTEGER
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_ward_boundaries_in_viewport(
  DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION,
  public.administrative_level, BOOLEAN, INTEGER
) TO authenticated;

REVOKE ALL ON FUNCTION public.admin_list_wards_boundary_status() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_wards_boundary_status() TO authenticated;

REVOKE ALL ON FUNCTION public.admin_upsert_ward_boundary(
  UUID, TEXT, BOOLEAN
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_upsert_ward_boundary(
  UUID, TEXT, BOOLEAN
) TO authenticated;
