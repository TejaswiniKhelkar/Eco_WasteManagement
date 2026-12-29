-- =============================================================================
-- EcoCycle: Additive RBAC Consistency, Storage Integrity & Table Privilege Lock
-- Migration 0005
-- Preserves existing 0001, 0002, 0003, and 0004 migrations; safe and repeatable.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Align Staff & Team Membership Helpers With Verified public.user_roles
-- -----------------------------------------------------------------------------
-- Ensures that revoking an elevated role in user_roles immediately revokes RLS
-- and RPC operational privileges even if stale staff/team links remain.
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
      JOIN public.user_roles ur ON ur.user_id = ast.user_id
      WHERE ast.authority_id = p_authority_id
        AND ast.user_id = auth.uid()
        AND p.is_active = TRUE
        AND a.is_active = TRUE
        AND ur.role IN ('municipal_authority', 'admin')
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
      JOIN public.user_roles ur ON ur.user_id = tm.user_id
      WHERE tm.team_id = p_team_id
        AND tm.user_id = auth.uid()
        AND p.is_active = TRUE
        AND ct.is_active = TRUE
        AND a.is_active = TRUE
        AND ur.role IN ('collection_team', 'admin')
    );
$$;

REVOKE ALL ON FUNCTION public.is_authority_staff_for(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_authority_staff_for(UUID) TO authenticated;

REVOKE ALL ON FUNCTION public.is_team_member_for(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_team_member_for(UUID) TO authenticated;

-- -----------------------------------------------------------------------------
-- 2. Harden report_images Cross-Incident Link & Storage Upload Path Checks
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
            AND (incident_id IS NULL OR wr.incident_id = incident_id)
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

DROP POLICY IF EXISTS "Authenticated users upload to own folder" ON storage.objects;
CREATE POLICY "Authenticated users upload to own folder"
  ON storage.objects FOR INSERT
  TO authenticated
  WITH CHECK (
    bucket_id = 'waste-report-images'
    AND (storage.foldername(name))[1] = auth.uid()::TEXT
    AND name NOT LIKE '%..%'
  );

-- -----------------------------------------------------------------------------
-- 3. Explicit Write Revocations on Reference, Audit & Profile Identity Actions
-- -----------------------------------------------------------------------------
REVOKE INSERT, UPDATE, DELETE
  ON public.wards,
     public.authorities,
     public.authority_wards,
     public.collection_teams,
     public.report_status_history
  FROM PUBLIC, anon, authenticated;

REVOKE INSERT, DELETE
  ON public.profiles
  FROM PUBLIC, anon, authenticated;
