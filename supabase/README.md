# EcoCycle Supabase Database Setup

## 1. Apply Migrations in Supabase

Run the SQL files in order inside your Supabase project's **SQL Editor** (or via Supabase CLI `supabase db push` once linked):

1. `migrations/0001_initial_ecocycle_schema.sql` — Enables `pgcrypto` and `postgis`, creates core tables (`wards`, `profiles`, `user_roles`, `authorities`, `authority_wards`, `authority_staff`, `collection_teams`, `team_members`, `waste_incidents`, `waste_reports`, `report_images`, `report_status_history`, `report_resolutions`), `GIST` spatial indexes, `updated_at` triggers, and 20 km / duplicate-incident PostGIS RPCs.
2. `migrations/0002_rls_and_storage_policies.sql` — Configures Row Level Security (RLS) policies for citizens, assigned authorities, and assigned collection teams, signup profile triggers, transactional RPCs, and the private `waste-report-images` Storage bucket.
3. `migrations/0003_security_and_postgis_hardening.sql` — Additive security, verification, and PostGIS hardening: runs preflight data checks, enforces `search_path = public, extensions`, blocks direct client writes to `waste_reports`/`waste_incidents`/`report_resolutions`, separates team completion proof (`submit_collection_completion`) from authority verification (`verify_incident_resolution`), validates uploaded storage paths, protects `profiles.is_active`, hardens `REVOKE`/`GRANT` privileges, and safely syncs incident assignments.

## 2. Run Flutter With Supabase Credentials

Pass only the public project URL and anon/publishable key at build/run time (never commit or embed the `service_role` key in Flutter):

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_SUPABASE_ANON_KEY
```

When `--dart-define` values are omitted, EcoCycle safely runs with its local in-memory service (`SampleWasteReportService`).
