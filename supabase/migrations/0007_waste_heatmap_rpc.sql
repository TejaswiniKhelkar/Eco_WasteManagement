-- =============================================================================
-- EcoCycle: Additive Active Waste Heatmap Aggregation RPC (Task 7B.2A Proposal)
-- Migration 0007
-- Preserves existing 0001-0006 migrations. Do not deploy without review.
-- =============================================================================
-- Aggregates canonical active public.waste_incidents within the visible
-- viewport into zoom-dependent spatial density cells, excluding resolved and
-- verified-resolved incidents, without exposing any reporter PII.

CREATE OR REPLACE FUNCTION public.get_waste_heatmap_cells(
  p_min_lat DOUBLE PRECISION,
  p_min_lon DOUBLE PRECISION,
  p_max_lat DOUBLE PRECISION,
  p_max_lon DOUBLE PRECISION,
  p_zoom DOUBLE PRECISION DEFAULT 14.0,
  p_category public.waste_category DEFAULT NULL,
  p_limit INTEGER DEFAULT 150
)
RETURNS TABLE (
  cell_lat DOUBLE PRECISION,
  cell_lon DOUBLE PRECISION,
  cell_min_lat DOUBLE PRECISION,
  cell_min_lon DOUBLE PRECISION,
  cell_max_lat DOUBLE PRECISION,
  cell_max_lon DOUBLE PRECISION,
  cell_radius_meters DOUBLE PRECISION,
  active_incident_count INTEGER,
  total_report_count INTEGER,
  density_score DOUBLE PRECISION,
  latest_incident_at TIMESTAMPTZ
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
  v_zoom DOUBLE PRECISION;
  v_cell_deg DOUBLE PRECISION;
  v_radius_meters DOUBLE PRECISION;
  v_limit INTEGER;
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

  IF (p_max_lat - p_min_lat) > 20.0 OR (p_max_lon - p_min_lon) > 20.0 THEN
    RAISE EXCEPTION 'Heatmap bounding box span exceeds 20 degrees maximum.';
  END IF;

  v_zoom := LEAST(GREATEST(COALESCE(p_zoom, 14.0), 1.0), 22.0);
  v_limit := LEAST(GREATEST(COALESCE(p_limit, 150), 1), 300);

  IF v_zoom >= 15.0 THEN
    v_cell_deg := 0.0025;
    v_radius_meters := 180.0;
  ELSIF v_zoom >= 13.0 THEN
    v_cell_deg := 0.006;
    v_radius_meters := 380.0;
  ELSIF v_zoom >= 11.0 THEN
    v_cell_deg := 0.02;
    v_radius_meters := 1100.0;
  ELSE
    v_cell_deg := 0.06;
    v_radius_meters := 3000.0;
  END IF;

  v_bbox := ST_MakeEnvelope(
    p_min_lon,
    p_min_lat,
    p_max_lon,
    p_max_lat,
    4326
  )::geography;

  RETURN QUERY
  SELECT
    AVG(i.latitude)::DOUBLE PRECISION AS cell_lat,
    AVG(i.longitude)::DOUBLE PRECISION AS cell_lon,
    MIN(i.latitude)::DOUBLE PRECISION AS cell_min_lat,
    MIN(i.longitude)::DOUBLE PRECISION AS cell_min_lon,
    MAX(i.latitude)::DOUBLE PRECISION AS cell_max_lat,
    MAX(i.longitude)::DOUBLE PRECISION AS cell_max_lon,
    v_radius_meters AS cell_radius_meters,
    COUNT(*)::INTEGER AS active_incident_count,
    COALESCE(SUM(i.report_count), COUNT(*))::INTEGER AS total_report_count,
    COUNT(*)::DOUBLE PRECISION AS density_score,
    MAX(i.updated_at) AS latest_incident_at
  FROM public.waste_incidents i
  WHERE ST_Intersects(i.location, v_bbox)
    AND i.status <> 'resolved'
    AND (p_category IS NULL OR i.primary_category = p_category)
    AND NOT EXISTS (
      SELECT 1
      FROM public.report_resolutions rr
      WHERE rr.incident_id = i.id
        AND rr.is_verified = TRUE
    )
  GROUP BY
    FLOOR(i.longitude / v_cell_deg),
    FLOOR(i.latitude / v_cell_deg)
  ORDER BY active_incident_count DESC, latest_incident_at DESC
  LIMIT v_limit;
END;
$$;

REVOKE ALL ON FUNCTION public.get_waste_heatmap_cells(
  DOUBLE PRECISION,
  DOUBLE PRECISION,
  DOUBLE PRECISION,
  DOUBLE PRECISION,
  DOUBLE PRECISION,
  public.waste_category,
  INTEGER
) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.get_waste_heatmap_cells(
  DOUBLE PRECISION,
  DOUBLE PRECISION,
  DOUBLE PRECISION,
  DOUBLE PRECISION,
  DOUBLE PRECISION,
  public.waste_category,
  INTEGER
) TO authenticated;
