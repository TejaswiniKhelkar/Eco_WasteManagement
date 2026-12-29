-- =============================================================================
-- EcoCycle: Additive Authentication, Citizen Registration & Profile Hardening
-- Migration 0004
-- Preserves existing 0001, 0002, and 0003 migrations; safe and repeatable.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Capture Optional Citizen Phone on Signup Without Trusting Client Roles
-- -----------------------------------------------------------------------------
-- Public sign-ups always receive the 'citizen' role regardless of client
-- metadata. Optional 'phone' from signup metadata is stored cleanly on
-- public.profiles so registration captures citizen contact details atomically.
CREATE OR REPLACE FUNCTION public.handle_new_auth_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_full_name TEXT;
  v_phone TEXT;
BEGIN
  v_full_name := TRIM(COALESCE(NEW.raw_user_meta_data ->> 'full_name', ''));
  v_phone := NULLIF(TRIM(COALESCE(NEW.raw_user_meta_data ->> 'phone', '')), '');

  INSERT INTO public.profiles (id, full_name, phone)
  VALUES (NEW.id, v_full_name, v_phone)
  ON CONFLICT (id) DO UPDATE
  SET full_name = CASE
        WHEN NULLIF(TRIM(public.profiles.full_name), '') IS NULL
          THEN EXCLUDED.full_name
        ELSE public.profiles.full_name
      END,
      phone = COALESCE(public.profiles.phone, EXCLUDED.phone);

  INSERT INTO public.user_roles (user_id, role)
  VALUES (NEW.id, 'citizen')
  ON CONFLICT (user_id, role) DO NOTHING;

  RETURN NEW;
END;
$$;

-- -----------------------------------------------------------------------------
-- 2. Protect Immutable Profile Identity Columns Alongside is_active
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.guard_profile_self_update()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public, extensions
AS $$
BEGIN
  IF auth.uid() IS NOT NULL AND NOT public.has_role('admin') THEN
    IF NEW.id IS DISTINCT FROM OLD.id
       OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
      RAISE EXCEPTION 'Immutable profile fields cannot be modified.';
    END IF;

    IF NEW.is_active IS DISTINCT FROM OLD.is_active THEN
      RAISE EXCEPTION 'Only administrators may modify profile activation status.';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

-- -----------------------------------------------------------------------------
-- 3. Explicit Write Lockdowns on Privileged Role & Membership Tables
-- -----------------------------------------------------------------------------
-- Only server-side/admin SQL tooling (or future verified admin RPCs) may assign
-- roles or link users to authorities and collection teams.
REVOKE INSERT, UPDATE, DELETE
  ON public.user_roles, public.authority_staff, public.team_members
  FROM PUBLIC, anon, authenticated;

-- -----------------------------------------------------------------------------
-- 4. Re-Assert Trigger Function Execution Lockdown
-- -----------------------------------------------------------------------------
REVOKE ALL ON FUNCTION public.handle_new_auth_user() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.guard_profile_self_update() FROM PUBLIC, anon, authenticated;
