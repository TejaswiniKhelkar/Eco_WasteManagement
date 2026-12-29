-- =============================================================================
-- EcoCycle: Additive Viewport Waste Incident Spatial RPC (Task 7B.1 Proposal)
-- Migration 0006
-- Preserves existing 0001-0005 migrations. Do not deploy without review.
-- =============================================================================
-- Provides a privacy-safe, bounding-box-filtered PostGIS query over canonical
-- public.waste_incidents so authenticated clients only fetch incidents within
-- the visible map viewport (without exposing reporter PII or bypassing RLS
-- to download unrestricted waste_reports rows).

CREATE INDEX IF NOT EXISTS idx_waste_incidents_status_category
  ON public.waste_incidents(status, primary_category);

CREATE OR REPLACE FUNCTION public.get_viewport_waste_incidents(
  p_min_lat DOUBLE PRECISION,
  p_min_lon DOUBLE PRECISION,
  p_max_lat DOUBLE PRECISION,
  p_max_lon DOUBLE PRECISION,
  p_category public.waste_category DEFAULT NULL,
  p_status public.report_status DEFAULT NULL,
  p_include_resolved BOOLEAN DEFAULT TRUE,
  p_limit INTEGER DEFAULT 200,
  p_offset INTEGER DEFAULT 0
)
RETURNS TABLE (
  id UUID,
  primary_category public.waste_category,
  status public.report_status,
  report_count INTEGER,
  latitude DOUBLE PRECISION,
  longitude DOUBLE PRECISION,
  address_text TEXT,
  ward_id UUID,
  reported_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_is_active BOOLEAN;
  v_bbox geography;
  v_limit INTEGER;
  v_offset INTEGER;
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

  IF p_min_lat IS NULL OR p_max_lat IS NULL OR
     p_min_lat < -90 OR p_max_lat > 90 OR p_min_lat > p_max_lat THEN
    RAISE EXCEPTION 'Invalid latitude bounding box.';
  END IF;

  IF p_min_lon IS NULL OR p_max_lon IS NULL OR
     p_min_lon < -180 OR p_max_lon > 180 OR p_min_lon > p_max_lon THEN
    RAISE EXCEPTION 'Invalid longitude bounding box.';
  END IF;

  -- Prevent overly wide/unbounded spans; cap maximum single-request bbox span.
  IF (p_max_lat - p_min_lat) > 20.0 OR (p_max_lon - p_min_lon) > 20.0 THEN
    RAISE EXCEPTION 'Viewport bounding box span exceeds 20 degrees maximum.';
  END IF;

  v_limit := LEAST(GREATEST(COALESCE(p_limit, 200), 1), 500);
  v_offset := GREATEST(COALESCE(p_offset, 0), 0);

  v_bbox := ST_MakeEnvelope(
    p_min_lon,
    p_min_lat,
    p_max_lon,
    p_max_lat,
    4326
  )::geography;

  RETURN QUERY
  SELECT
    i.id,
    i.primary_category,
    i.status,
    i.report_count,
    i.latitude,
    i.longitude,
    i.address_text,
    i.ward_id,
    i.created_at AS reported_at,
    i.updated_at
  FROM public.waste_incidents i
  WHERE ST_Intersects(i.location, v_bbox)
    AND (p_category IS NULL OR i.primary_category = p_category)
    AND (p_status IS NULL OR i.status = p_status)
    AND (p_include_resolved = TRUE OR i.status <> 'resolved')
  ORDER BY i.created_at DESC, i.id ASC
  LIMIT v_limit
  OFFSET v_offset;
END;
$$;

REVOKE ALL ON FUNCTION public.get_viewport_waste_incidents(
  DOUBLE PRECISION,
  DOUBLE PRECISION,
  DOUBLE PRECISION,
  DOUBLE PRECISION,
  public.waste_category,
  public.report_status,
  BOOLEAN,
  INTEGER,
  INTEGER
) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.get_viewport_waste_incidents(
  DOUBLE PRECISION,
  DOUBLE PRECISION,
  DOUBLE PRECISION,
  DOUBLE PRECISION,
  public.waste_category,
  public.report_status,
  BOOLEAN,
  INTEGER,
  INTEGER
) TO authenticated;
