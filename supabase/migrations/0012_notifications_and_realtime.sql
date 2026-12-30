-- =============================================================================
-- EcoCycle: Role-Scoped Notifications & Realtime Incident Sync
-- Migration 0012 (Task 8B Proposal)
-- Preserves existing 0001-0011 migrations. Do not deploy without review.
-- =============================================================================
-- Adds:
-- 1. public.notifications table with strict per-user read RLS and deduplication
-- 2. Revokes direct client INSERT/UPDATE/DELETE; exposes mark-read RPCs only
-- 3. Non-blocking trigger functions generating citizen, authority & team alerts
-- 4. Best-effort Realtime publication registration for notifications & incidents

-- -----------------------------------------------------------------------------
-- 1. Notifications Table & Indexes
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.notifications (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  recipient_user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  recipient_role public.app_role NOT NULL,
  incident_id UUID REFERENCES public.waste_incidents(id) ON DELETE CASCADE,
  report_id UUID REFERENCES public.waste_reports(id) ON DELETE CASCADE,
  event_key TEXT NOT NULL,
  dedupe_key TEXT NOT NULL,
  category TEXT NOT NULL CHECK (
    category IN ('report_update', 'dispatch', 'proof_verification', 'resolution', 'system')
  ),
  title TEXT NOT NULL,
  body TEXT NOT NULL,
  is_read BOOLEAN NOT NULL DEFAULT FALSE,
  read_at TIMESTAMPTZ,
  metadata JSONB NOT NULL DEFAULT '{}'::JSONB,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT uq_notifications_recipient_dedupe UNIQUE (recipient_user_id, dedupe_key)
);

CREATE INDEX IF NOT EXISTS idx_notifications_recipient_created
  ON public.notifications(recipient_user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_notifications_recipient_unread
  ON public.notifications(recipient_user_id, is_read, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_notifications_incident
  ON public.notifications(incident_id)
  WHERE incident_id IS NOT NULL;

DROP TRIGGER IF EXISTS trg_notifications_updated_at ON public.notifications;
CREATE TRIGGER trg_notifications_updated_at
  BEFORE UPDATE ON public.notifications
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- -----------------------------------------------------------------------------
-- 2. Row Level Security & Privilege Hardening
-- -----------------------------------------------------------------------------
ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users read own notifications" ON public.notifications;
CREATE POLICY "Users read own notifications"
  ON public.notifications FOR SELECT
  TO authenticated
  USING (
    recipient_user_id = auth.uid()
    AND EXISTS (
      SELECT 1
      FROM public.profiles p
      WHERE p.id = auth.uid()
        AND p.is_active = TRUE
    )
  );

-- Prevent users from inserting, mutating content, or deleting notifications directly.
REVOKE INSERT, UPDATE, DELETE ON public.notifications FROM PUBLIC, anon, authenticated;

-- -----------------------------------------------------------------------------
-- 3. Mark Read & Mark All Read RPCs (Owner-Scoped)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.mark_notification_read(
  p_notification_id UUID
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_updated INTEGER := 0;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication is required.'
      USING ERRCODE = '42501';
  END IF;

  UPDATE public.notifications
  SET is_read = TRUE,
      read_at = COALESCE(read_at, NOW())
  WHERE id = p_notification_id
    AND recipient_user_id = v_user_id
    AND is_read = FALSE;

  GET DIAGNOSTICS v_updated = ROW_COUNT;
  RETURN v_updated > 0;
END;
$$;

CREATE OR REPLACE FUNCTION public.mark_all_notifications_read()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_updated INTEGER := 0;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication is required.'
      USING ERRCODE = '42501';
  END IF;

  UPDATE public.notifications
  SET is_read = TRUE,
      read_at = COALESCE(read_at, NOW())
  WHERE recipient_user_id = v_user_id
    AND is_read = FALSE;

  GET DIAGNOSTICS v_updated = ROW_COUNT;
  RETURN v_updated;
END;
$$;

-- -----------------------------------------------------------------------------
-- 4. Safe Notification Insert Helper & Event Triggers (Non-Blocking)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.insert_notification_safe(
  p_recipient_user_id UUID,
  p_recipient_role public.app_role,
  p_incident_id UUID,
  p_report_id UUID,
  p_event_key TEXT,
  p_dedupe_key TEXT,
  p_category TEXT,
  p_title TEXT,
  p_body TEXT,
  p_metadata JSONB DEFAULT '{}'::JSONB
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
BEGIN
  IF p_recipient_user_id IS NULL THEN
    RETURN;
  END IF;

  INSERT INTO public.notifications (
    recipient_user_id,
    recipient_role,
    incident_id,
    report_id,
    event_key,
    dedupe_key,
    category,
    title,
    body,
    metadata
  )
  VALUES (
    p_recipient_user_id,
    p_recipient_role,
    p_incident_id,
    p_report_id,
    p_event_key,
    p_dedupe_key,
    p_category,
    p_title,
    p_body,
    COALESCE(p_metadata, '{}'::JSONB)
  )
  ON CONFLICT (recipient_user_id, dedupe_key) DO NOTHING;
EXCEPTION
  WHEN OTHERS THEN
    -- Notification delivery must never roll back core waste workflow writes.
    NULL;
END;
$$;

-- Trigger A: New Citizen Report -> Notify Reporter + Jurisdiction Authorities
CREATE OR REPLACE FUNCTION public.notify_on_waste_report_insert()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_staff RECORD;
  v_location TEXT;
BEGIN
  v_location := COALESCE(NULLIF(TRIM(NEW.address_text), ''), 'reported GPS location');

  -- 1. Citizen confirmation
  PERFORM public.insert_notification_safe(
    NEW.reporter_id,
    'citizen'::public.app_role,
    NEW.incident_id,
    NEW.id,
    'report_submitted',
    'report_submitted:' || NEW.id::TEXT,
    'report_update',
    'Waste Report Submitted',
    'Report ' || NEW.report_code || ' at ' || v_location || ' was submitted and queued for review.',
    jsonb_build_object('status', NEW.status::TEXT, 'category', NEW.category::TEXT)
  );

  -- 2. Active authority staff covering assigned authority or incident ward (no reporter PII)
  FOR v_staff IN
    SELECT DISTINCT ast.user_id
    FROM public.authority_staff ast
    JOIN public.profiles p ON p.id = ast.user_id
    JOIN public.authorities a ON a.id = ast.authority_id
    JOIN public.user_roles ur ON ur.user_id = ast.user_id
    WHERE p.is_active = TRUE
      AND a.is_active = TRUE
      AND ur.role IN ('municipal_authority', 'admin')
      AND (
        ast.authority_id = NEW.assigned_authority_id
        OR (
          NEW.assigned_authority_id IS NULL
          AND NEW.ward_id IS NOT NULL
          AND EXISTS (
            SELECT 1
            FROM public.authority_wards aw
            WHERE aw.authority_id = ast.authority_id
              AND aw.ward_id = NEW.ward_id
          )
        )
      )
  LOOP
    PERFORM public.insert_notification_safe(
      v_staff.user_id,
      'municipal_authority'::public.app_role,
      NEW.incident_id,
      NEW.id,
      'authority_new_complaint',
      'authority_new_report:' || NEW.id::TEXT,
      'report_update',
      'New Waste Complaint Received',
      'New ' || REPLACE(NEW.category::TEXT, '_', ' ') || ' complaint awaiting review at ' || v_location || '.',
      jsonb_build_object('status', NEW.status::TEXT, 'category', NEW.category::TEXT)
    );
  END LOOP;

  RETURN NEW;
EXCEPTION
  WHEN OTHERS THEN
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_notify_waste_report_insert ON public.waste_reports;
CREATE TRIGGER trg_notify_waste_report_insert
  AFTER INSERT ON public.waste_reports
  FOR EACH ROW EXECUTE FUNCTION public.notify_on_waste_report_insert();

-- Trigger B: Incident Assignment & Status Progression -> Citizens & Teams
CREATE OR REPLACE FUNCTION public.notify_on_incident_update()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_reporter RECORD;
  v_team_member RECORD;
  v_location TEXT;
  v_tx TEXT := COALESCE(txid_current()::TEXT, '0');
  v_title TEXT;
  v_body TEXT;
  v_cat TEXT;
BEGIN
  v_location := COALESCE(NULLIF(TRIM(NEW.address_text), ''), 'the reported location');

  -- 1. Collection Team Assignment / Update Notifications
  IF NEW.assigned_team_id IS NOT NULL
     AND NEW.assigned_team_id IS DISTINCT FROM OLD.assigned_team_id THEN
    FOR v_team_member IN
      SELECT DISTINCT tm.user_id
      FROM public.team_members tm
      JOIN public.profiles p ON p.id = tm.user_id
      JOIN public.collection_teams ct ON ct.id = tm.team_id
      JOIN public.user_roles ur ON ur.user_id = tm.user_id
      WHERE tm.team_id = NEW.assigned_team_id
        AND p.is_active = TRUE
        AND ct.is_active = TRUE
        AND ur.role IN ('collection_team', 'admin')
    LOOP
      PERFORM public.insert_notification_safe(
        v_team_member.user_id,
        'collection_team'::public.app_role,
        NEW.id,
        NULL,
        CASE WHEN OLD.assigned_team_id IS NULL THEN 'team_assigned' ELSE 'team_assignment_updated' END,
        'team_assign:' || NEW.id::TEXT || ':' || NEW.assigned_team_id::TEXT || ':' || v_tx,
        'dispatch',
        CASE WHEN OLD.assigned_team_id IS NULL THEN 'New Incident Assigned' ELSE 'Assignment Updated' END,
        'Cleanup task assigned at ' || v_location || '.',
        jsonb_build_object('status', NEW.status::TEXT, 'category', NEW.primary_category::TEXT)
      );
    END LOOP;
  END IF;

  -- 2. Status Progression -> Citizens (+ Verification Completed -> Collection Team)
  IF NEW.status IS DISTINCT FROM OLD.status THEN
    CASE NEW.status
      WHEN 'under_review' THEN
        v_title := 'Complaint Under Review';
        v_body := 'Your waste report at ' || v_location || ' is under municipal authority review.';
        v_cat := 'report_update';
      WHEN 'in_progress' THEN
        v_title := 'Collection Work Started';
        v_body := 'Cleanup is in progress at ' || v_location || '.';
        v_cat := 'report_update';
      WHEN 'resolved' THEN
        v_title := 'Complaint Verified & Resolved';
        v_body := 'Cleanup at ' || v_location || ' was verified and marked resolved.';
        v_cat := 'resolution';
      ELSE
        v_title := 'Complaint Status Updated';
        v_body := 'Waste incident at ' || v_location || ' updated to ' || NEW.status::TEXT || '.';
        v_cat := 'report_update';
    END CASE;

    FOR v_reporter IN
      SELECT DISTINCT wr.reporter_id
      FROM public.waste_reports wr
      WHERE wr.incident_id = NEW.id
    LOOP
      PERFORM public.insert_notification_safe(
        v_reporter.reporter_id,
        'citizen'::public.app_role,
        NEW.id,
        NULL,
        'incident_status_' || NEW.status::TEXT,
        'citizen_status:' || NEW.id::TEXT || ':' || NEW.status::TEXT || ':' || v_tx,
        v_cat,
        v_title,
        v_body,
        jsonb_build_object('status', NEW.status::TEXT)
      );
    END LOOP;

    IF NEW.status = 'resolved' AND NEW.assigned_team_id IS NOT NULL THEN
      FOR v_team_member IN
        SELECT DISTINCT tm.user_id
        FROM public.team_members tm
        JOIN public.profiles p ON p.id = tm.user_id
        JOIN public.user_roles ur ON ur.user_id = tm.user_id
        WHERE tm.team_id = NEW.assigned_team_id
          AND p.is_active = TRUE
          AND ur.role IN ('collection_team', 'admin')
      LOOP
        PERFORM public.insert_notification_safe(
          v_team_member.user_id,
          'collection_team'::public.app_role,
          NEW.id,
          NULL,
          'cleanup_verified',
          'team_verified:' || NEW.id::TEXT || ':' || v_tx,
          'resolution',
          'Cleanup Verification Completed',
          'Authority verified your cleanup submission for ' || v_location || '.',
          jsonb_build_object('status', 'resolved')
        );
      END LOOP;
    END IF;
  END IF;

  RETURN NEW;
EXCEPTION
  WHEN OTHERS THEN
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_notify_incident_update ON public.waste_incidents;
CREATE TRIGGER trg_notify_incident_update
  AFTER UPDATE OF assigned_team_id, status
  ON public.waste_incidents
  FOR EACH ROW EXECUTE FUNCTION public.notify_on_incident_update();

-- Trigger C: Cleanup Proof Submitted / Rejected -> Authority, Team & Citizens
CREATE OR REPLACE FUNCTION public.notify_on_resolution_change()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_incident public.waste_incidents;
  v_location TEXT;
  v_staff RECORD;
  v_reporter RECORD;
  v_team_member RECORD;
  v_tx TEXT := COALESCE(txid_current()::TEXT, '0');
BEGIN
  SELECT * INTO v_incident
  FROM public.waste_incidents
  WHERE id = NEW.incident_id;

  IF v_incident.id IS NULL THEN
    RETURN NEW;
  END IF;

  v_location := COALESCE(NULLIF(TRIM(v_incident.address_text), ''), 'the incident location');

  -- 1. Proof submitted (pending authority verification)
  IF NEW.verification_status = 'pending'
     AND NEW.verification_image_id IS NOT NULL
     AND (
       TG_OP = 'INSERT'
       OR OLD.verification_image_id IS DISTINCT FROM NEW.verification_image_id
       OR OLD.verification_status IS DISTINCT FROM NEW.verification_status
     ) THEN
    FOR v_staff IN
      SELECT DISTINCT ast.user_id
      FROM public.authority_staff ast
      JOIN public.profiles p ON p.id = ast.user_id
      JOIN public.authorities a ON a.id = ast.authority_id
      JOIN public.user_roles ur ON ur.user_id = ast.user_id
      WHERE p.is_active = TRUE
        AND a.is_active = TRUE
        AND ur.role IN ('municipal_authority', 'admin')
        AND ast.authority_id = COALESCE(NEW.authority_id, v_incident.assigned_authority_id)
    LOOP
      PERFORM public.insert_notification_safe(
        v_staff.user_id,
        'municipal_authority'::public.app_role,
        NEW.incident_id,
        NULL,
        'proof_submitted',
        'auth_proof_submitted:' || NEW.incident_id::TEXT || ':' || v_tx,
        'proof_verification',
        'Cleanup Proof Submitted for Review',
        'Collection proof was uploaded at ' || v_location || ' and awaits verification.',
        jsonb_build_object('verification_status', 'pending')
      );
    END LOOP;

    FOR v_reporter IN
      SELECT DISTINCT wr.reporter_id
      FROM public.waste_reports wr
      WHERE wr.incident_id = NEW.incident_id
    LOOP
      PERFORM public.insert_notification_safe(
        v_reporter.reporter_id,
        'citizen'::public.app_role,
        NEW.incident_id,
        NULL,
        'proof_submitted',
        'citizen_proof_submitted:' || NEW.incident_id::TEXT || ':' || v_tx,
        'proof_verification',
        'Cleanup Proof Submitted',
        'Cleanup evidence was submitted for ' || v_location || ' and is pending authority verification.',
        jsonb_build_object('verification_status', 'pending')
      );
    END LOOP;
  END IF;

  -- 2. Proof rejected with reason -> Team + Authority
  IF NEW.verification_status = 'rejected'
     AND (
       TG_OP = 'INSERT'
       OR OLD.verification_status IS DISTINCT FROM NEW.verification_status
       OR OLD.rejected_at IS DISTINCT FROM NEW.rejected_at
     ) THEN
    IF COALESCE(NEW.team_id, v_incident.assigned_team_id) IS NOT NULL THEN
      FOR v_team_member IN
        SELECT DISTINCT tm.user_id
        FROM public.team_members tm
        JOIN public.profiles p ON p.id = tm.user_id
        JOIN public.user_roles ur ON ur.user_id = tm.user_id
        WHERE tm.team_id = COALESCE(NEW.team_id, v_incident.assigned_team_id)
          AND p.is_active = TRUE
          AND ur.role IN ('collection_team', 'admin')
      LOOP
        PERFORM public.insert_notification_safe(
          v_team_member.user_id,
          'collection_team'::public.app_role,
          NEW.incident_id,
          NULL,
          'proof_rejected',
          'team_proof_rejected:' || NEW.incident_id::TEXT || ':' || v_tx,
          'proof_verification',
          'Cleanup Proof Rejected',
          'Cleanup proof for ' || v_location || ' was rejected: ' || COALESCE(NULLIF(TRIM(NEW.rejection_reason), ''), 'Please submit updated photos.'),
          jsonb_build_object(
            'verification_status', 'rejected',
            'rejection_reason', COALESCE(NEW.rejection_reason, '')
          )
        );
      END LOOP;
    END IF;
  END IF;

  RETURN NEW;
EXCEPTION
  WHEN OTHERS THEN
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_notify_resolution_change ON public.report_resolutions;
CREATE TRIGGER trg_notify_resolution_change
  AFTER INSERT OR UPDATE
  ON public.report_resolutions
  FOR EACH ROW EXECUTE FUNCTION public.notify_on_resolution_change();

-- -----------------------------------------------------------------------------
-- 5. Function Execute Privileges & Realtime Publication Registration
-- -----------------------------------------------------------------------------
REVOKE ALL ON FUNCTION public.insert_notification_safe(
  UUID, public.app_role, UUID, UUID, TEXT, TEXT, TEXT, TEXT, TEXT, JSONB
) FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.notify_on_waste_report_insert() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.notify_on_incident_update() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.notify_on_resolution_change() FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.mark_notification_read(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.mark_notification_read(UUID) TO authenticated;

REVOKE ALL ON FUNCTION public.mark_all_notifications_read() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.mark_all_notifications_read() TO authenticated;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    IF NOT EXISTS (
      SELECT 1 FROM pg_publication_tables
      WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'notifications'
    ) THEN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.notifications;
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM pg_publication_tables
      WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'waste_incidents'
    ) THEN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.waste_incidents;
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM pg_publication_tables
      WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'report_resolutions'
    ) THEN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.report_resolutions;
    END IF;
  END IF;
EXCEPTION
  WHEN OTHERS THEN
    NULL;
END;
$$;
