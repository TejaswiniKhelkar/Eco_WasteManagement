-- =============================================================================
-- EcoCycle: Smart Waste Management & Environmental Monitoring System
-- Migration 0001: Core Normalized Schema (PostgreSQL + PostGIS)
-- =============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS postgis;

-- -----------------------------------------------------------------------------
-- 1. Enum Types
-- -----------------------------------------------------------------------------
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'app_role') THEN
    CREATE TYPE public.app_role AS ENUM (
      'citizen',
      'municipal_authority',
      'collection_team',
      'admin'
    );
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'waste_category') THEN
    CREATE TYPE public.waste_category AS ENUM (
      'plastic',
      'paper',
      'organic',
      'e_waste',
      'other'
    );
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'report_status') THEN
    CREATE TYPE public.report_status AS ENUM (
      'submitted',
      'under_review',
      'in_progress',
      'resolved'
    );
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'administrative_level') THEN
    CREATE TYPE public.administrative_level AS ENUM (
      'city',
      'ward',
      'village',
      'locality',
      'street'
    );
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'authority_type') THEN
    CREATE TYPE public.authority_type AS ENUM (
      'municipality',
      'collection_service',
      'e_waste_center',
      'hazardous_facility'
    );
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'image_kind') THEN
    CREATE TYPE public.image_kind AS ENUM (
      'evidence',
      'resolution_proof'
    );
  END IF;
END
$$;

-- -----------------------------------------------------------------------------
-- 2. Shared Timestamp Trigger
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$;

-- -----------------------------------------------------------------------------
-- 3. Wards & Administrative Locations
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.wards (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  parent_id UUID REFERENCES public.wards(id) ON DELETE SET NULL,
  level public.administrative_level NOT NULL DEFAULT 'ward',
  name TEXT NOT NULL,
  code TEXT,
  city TEXT,
  village TEXT,
  area TEXT,
  centroid GEOGRAPHY(Point, 4326),
  boundary GEOGRAPHY(MultiPolygon, 4326),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (level, name, parent_id)
);

CREATE INDEX IF NOT EXISTS idx_wards_parent ON public.wards(parent_id);
CREATE INDEX IF NOT EXISTS idx_wards_level ON public.wards(level);
CREATE INDEX IF NOT EXISTS idx_wards_centroid_gist ON public.wards USING GIST(centroid);
CREATE INDEX IF NOT EXISTS idx_wards_boundary_gist ON public.wards USING GIST(boundary);

DROP TRIGGER IF EXISTS trg_wards_updated_at ON public.wards;
CREATE TRIGGER trg_wards_updated_at
  BEFORE UPDATE ON public.wards
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- -----------------------------------------------------------------------------
-- 4. Profiles & Roles
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.profiles (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  full_name TEXT NOT NULL DEFAULT '',
  phone TEXT,
  default_ward_id UUID REFERENCES public.wards(id) ON DELETE SET NULL,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_profiles_default_ward ON public.profiles(default_ward_id);

DROP TRIGGER IF EXISTS trg_profiles_updated_at ON public.profiles;
CREATE TRIGGER trg_profiles_updated_at
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE TABLE IF NOT EXISTS public.user_roles (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  role public.app_role NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (user_id, role)
);

CREATE INDEX IF NOT EXISTS idx_user_roles_user_id ON public.user_roles(user_id);

DROP TRIGGER IF EXISTS trg_user_roles_updated_at ON public.user_roles;
CREATE TRIGGER trg_user_roles_updated_at
  BEFORE UPDATE ON public.user_roles
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- -----------------------------------------------------------------------------
-- 5. Authorities & Collection Teams (20 km Geospatial Lookup Ready)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.authorities (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  authority_type public.authority_type NOT NULL DEFAULT 'municipality',
  ward_id UUID REFERENCES public.wards(id) ON DELETE SET NULL,
  contact_phone TEXT,
  contact_email TEXT,
  address TEXT,
  latitude DOUBLE PRECISION NOT NULL CHECK (latitude BETWEEN -90 AND 90),
  longitude DOUBLE PRECISION NOT NULL CHECK (longitude BETWEEN -180 AND 180),
  location GEOGRAPHY(Point, 4326) GENERATED ALWAYS AS (
    ST_SetSRID(ST_MakePoint(longitude, latitude), 4326)::geography
  ) STORED,
  service_radius_km NUMERIC(6, 2) NOT NULL DEFAULT 20.00 CHECK (service_radius_km > 0),
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_authorities_location_gist ON public.authorities USING GIST(location);
CREATE INDEX IF NOT EXISTS idx_authorities_ward ON public.authorities(ward_id);
CREATE INDEX IF NOT EXISTS idx_authorities_active ON public.authorities(is_active);

DROP TRIGGER IF EXISTS trg_authorities_updated_at ON public.authorities;
CREATE TRIGGER trg_authorities_updated_at
  BEFORE UPDATE ON public.authorities
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE TABLE IF NOT EXISTS public.authority_wards (
  authority_id UUID NOT NULL REFERENCES public.authorities(id) ON DELETE CASCADE,
  ward_id UUID NOT NULL REFERENCES public.wards(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (authority_id, ward_id)
);

CREATE INDEX IF NOT EXISTS idx_authority_wards_ward ON public.authority_wards(ward_id);

DROP TRIGGER IF EXISTS trg_authority_wards_updated_at ON public.authority_wards;
CREATE TRIGGER trg_authority_wards_updated_at
  BEFORE UPDATE ON public.authority_wards
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE TABLE IF NOT EXISTS public.authority_staff (
  authority_id UUID NOT NULL REFERENCES public.authorities(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (authority_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_authority_staff_user ON public.authority_staff(user_id);

DROP TRIGGER IF EXISTS trg_authority_staff_updated_at ON public.authority_staff;
CREATE TRIGGER trg_authority_staff_updated_at
  BEFORE UPDATE ON public.authority_staff
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE TABLE IF NOT EXISTS public.collection_teams (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  authority_id UUID NOT NULL REFERENCES public.authorities(id) ON DELETE RESTRICT,
  ward_id UUID REFERENCES public.wards(id) ON DELETE SET NULL,
  name TEXT NOT NULL,
  vehicle_code TEXT,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_collection_teams_authority ON public.collection_teams(authority_id);
CREATE INDEX IF NOT EXISTS idx_collection_teams_ward ON public.collection_teams(ward_id);

DROP TRIGGER IF EXISTS trg_collection_teams_updated_at ON public.collection_teams;
CREATE TRIGGER trg_collection_teams_updated_at
  BEFORE UPDATE ON public.collection_teams
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE TABLE IF NOT EXISTS public.team_members (
  team_id UUID NOT NULL REFERENCES public.collection_teams(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  is_lead BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (team_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_team_members_user ON public.team_members(user_id);

DROP TRIGGER IF EXISTS trg_team_members_updated_at ON public.team_members;
CREATE TRIGGER trg_team_members_updated_at
  BEFORE UPDATE ON public.team_members
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- -----------------------------------------------------------------------------
-- 6. Grouped Waste Incidents & Citizen Waste Reports
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.waste_incidents (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  primary_category public.waste_category NOT NULL,
  ward_id UUID REFERENCES public.wards(id) ON DELETE SET NULL,
  assigned_authority_id UUID REFERENCES public.authorities(id) ON DELETE SET NULL,
  assigned_team_id UUID REFERENCES public.collection_teams(id) ON DELETE SET NULL,
  latitude DOUBLE PRECISION NOT NULL CHECK (latitude BETWEEN -90 AND 90),
  longitude DOUBLE PRECISION NOT NULL CHECK (longitude BETWEEN -180 AND 180),
  location GEOGRAPHY(Point, 4326) GENERATED ALWAYS AS (
    ST_SetSRID(ST_MakePoint(longitude, latitude), 4326)::geography
  ) STORED,
  address_text TEXT,
  status public.report_status NOT NULL DEFAULT 'submitted',
  report_count INTEGER NOT NULL DEFAULT 1 CHECK (report_count >= 1),
  priority_score INTEGER NOT NULL DEFAULT 1,
  resolved_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_waste_incidents_location_gist ON public.waste_incidents USING GIST(location);
CREATE INDEX IF NOT EXISTS idx_waste_incidents_status ON public.waste_incidents(status);
CREATE INDEX IF NOT EXISTS idx_waste_incidents_ward ON public.waste_incidents(ward_id);
CREATE INDEX IF NOT EXISTS idx_waste_incidents_authority ON public.waste_incidents(assigned_authority_id);
CREATE INDEX IF NOT EXISTS idx_waste_incidents_team ON public.waste_incidents(assigned_team_id);

DROP TRIGGER IF EXISTS trg_waste_incidents_updated_at ON public.waste_incidents;
CREATE TRIGGER trg_waste_incidents_updated_at
  BEFORE UPDATE ON public.waste_incidents
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE SEQUENCE IF NOT EXISTS public.waste_report_code_seq START 1043;

CREATE TABLE IF NOT EXISTS public.waste_reports (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  report_code TEXT NOT NULL UNIQUE DEFAULT (
    'RPT-' || NEXTVAL('public.waste_report_code_seq')::TEXT
  ),
  incident_id UUID NOT NULL REFERENCES public.waste_incidents(id) ON DELETE RESTRICT,
  reporter_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  ward_id UUID REFERENCES public.wards(id) ON DELETE SET NULL,
  assigned_authority_id UUID REFERENCES public.authorities(id) ON DELETE SET NULL,
  assigned_team_id UUID REFERENCES public.collection_teams(id) ON DELETE SET NULL,
  category public.waste_category NOT NULL,
  description TEXT NOT NULL DEFAULT '',
  latitude DOUBLE PRECISION NOT NULL CHECK (latitude BETWEEN -90 AND 90),
  longitude DOUBLE PRECISION NOT NULL CHECK (longitude BETWEEN -180 AND 180),
  location GEOGRAPHY(Point, 4326) GENERATED ALWAYS AS (
    ST_SetSRID(ST_MakePoint(longitude, latitude), 4326)::geography
  ) STORED,
  address_text TEXT,
  status public.report_status NOT NULL DEFAULT 'submitted',
  reported_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_waste_reports_location_gist ON public.waste_reports USING GIST(location);
CREATE INDEX IF NOT EXISTS idx_waste_reports_incident ON public.waste_reports(incident_id);
CREATE INDEX IF NOT EXISTS idx_waste_reports_reporter ON public.waste_reports(reporter_id);
CREATE INDEX IF NOT EXISTS idx_waste_reports_ward ON public.waste_reports(ward_id);
CREATE INDEX IF NOT EXISTS idx_waste_reports_authority ON public.waste_reports(assigned_authority_id);
CREATE INDEX IF NOT EXISTS idx_waste_reports_team ON public.waste_reports(assigned_team_id);
CREATE INDEX IF NOT EXISTS idx_waste_reports_status_reported_at ON public.waste_reports(status, reported_at DESC);
CREATE INDEX IF NOT EXISTS idx_waste_reports_category ON public.waste_reports(category);

DROP TRIGGER IF EXISTS trg_waste_reports_updated_at ON public.waste_reports;
CREATE TRIGGER trg_waste_reports_updated_at
  BEFORE UPDATE ON public.waste_reports
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- -----------------------------------------------------------------------------
-- 7. Report Images (Storage Object References)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.report_images (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  report_id UUID REFERENCES public.waste_reports(id) ON DELETE CASCADE,
  incident_id UUID REFERENCES public.waste_incidents(id) ON DELETE CASCADE,
  uploaded_by UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  storage_bucket TEXT NOT NULL DEFAULT 'waste-report-images',
  storage_path TEXT NOT NULL,
  image_kind public.image_kind NOT NULL DEFAULT 'evidence',
  byte_size INTEGER CHECK (byte_size IS NULL OR byte_size > 0),
  mime_type TEXT NOT NULL DEFAULT 'image/jpeg',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT chk_report_image_owner CHECK (
    report_id IS NOT NULL OR incident_id IS NOT NULL
  )
);

CREATE INDEX IF NOT EXISTS idx_report_images_report ON public.report_images(report_id);
CREATE INDEX IF NOT EXISTS idx_report_images_incident ON public.report_images(incident_id);
CREATE INDEX IF NOT EXISTS idx_report_images_uploaded_by ON public.report_images(uploaded_by);

DROP TRIGGER IF EXISTS trg_report_images_updated_at ON public.report_images;
CREATE TRIGGER trg_report_images_updated_at
  BEFORE UPDATE ON public.report_images
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- -----------------------------------------------------------------------------
-- 8. Report Status Audit History & Report Resolutions
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.report_status_history (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  incident_id UUID NOT NULL REFERENCES public.waste_incidents(id) ON DELETE CASCADE,
  report_id UUID REFERENCES public.waste_reports(id) ON DELETE CASCADE,
  from_status public.report_status,
  to_status public.report_status NOT NULL,
  changed_by UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  note TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_status_history_incident ON public.report_status_history(incident_id, created_at);
CREATE INDEX IF NOT EXISTS idx_status_history_report ON public.report_status_history(report_id, created_at);

DROP TRIGGER IF EXISTS trg_status_history_updated_at ON public.report_status_history;
CREATE TRIGGER trg_status_history_updated_at
  BEFORE UPDATE ON public.report_status_history
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE TABLE IF NOT EXISTS public.report_resolutions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  incident_id UUID NOT NULL UNIQUE REFERENCES public.waste_incidents(id) ON DELETE CASCADE,
  report_id UUID REFERENCES public.waste_reports(id) ON DELETE SET NULL,
  authority_id UUID REFERENCES public.authorities(id) ON DELETE SET NULL,
  team_id UUID REFERENCES public.collection_teams(id) ON DELETE SET NULL,
  resolved_by UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  verification_image_id UUID REFERENCES public.report_images(id) ON DELETE SET NULL,
  resolution_notes TEXT,
  collected_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  verified_at TIMESTAMPTZ,
  is_verified BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_report_resolutions_report ON public.report_resolutions(report_id);
CREATE INDEX IF NOT EXISTS idx_report_resolutions_authority ON public.report_resolutions(authority_id);
CREATE INDEX IF NOT EXISTS idx_report_resolutions_team ON public.report_resolutions(team_id);

DROP TRIGGER IF EXISTS trg_report_resolutions_updated_at ON public.report_resolutions;
CREATE TRIGGER trg_report_resolutions_updated_at
  BEFORE UPDATE ON public.report_resolutions
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- -----------------------------------------------------------------------------
-- 9. Geospatial RPC Helpers (20 km Authority Search & Duplicate Detection)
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
LANGUAGE sql
STABLE
SECURITY INVOKER
AS $$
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
    ST_Distance(
      a.location,
      ST_SetSRID(ST_MakePoint(p_longitude, p_latitude), 4326)::geography
    ) AS distance_meters
  FROM public.authorities a
  WHERE a.is_active = TRUE
    AND ST_DWithin(
      a.location,
      ST_SetSRID(ST_MakePoint(p_longitude, p_latitude), 4326)::geography,
      LEAST(p_radius_meters, a.service_radius_km * 1000.0)
    )
  ORDER BY distance_meters ASC;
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
LANGUAGE sql
STABLE
SECURITY INVOKER
AS $$
  SELECT
    i.id,
    i.primary_category,
    i.status,
    i.report_count,
    i.address_text,
    i.latitude,
    i.longitude,
    ST_Distance(
      i.location,
      ST_SetSRID(ST_MakePoint(p_longitude, p_latitude), 4326)::geography
    ) AS distance_meters
  FROM public.waste_incidents i
  WHERE i.primary_category = p_category
    AND i.status <> 'resolved'
    AND ST_DWithin(
      i.location,
      ST_SetSRID(ST_MakePoint(p_longitude, p_latitude), 4326)::geography,
      p_radius_meters
    )
  ORDER BY distance_meters ASC;
$$;
