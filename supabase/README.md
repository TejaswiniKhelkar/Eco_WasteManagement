# EcoCycle Supabase Database Setup

## 1. Apply Migrations in Supabase

Run the SQL files in order inside your Supabase project's **SQL Editor** (or via Supabase CLI `supabase db push` once linked):

1. `migrations/0001_initial_ecocycle_schema.sql` — Enables `pgcrypto` and `postgis`, creates core tables (`wards`, `profiles`, `user_roles`, `authorities`, `authority_wards`, `authority_staff`, `collection_teams`, `team_members`, `waste_incidents`, `waste_reports`, `report_images`, `report_status_history`, `report_resolutions`), `GIST` spatial indexes, `updated_at` triggers, and 20 km / duplicate-incident PostGIS RPCs.
2. `migrations/0002_rls_and_storage_policies.sql` — Configures Row Level Security (RLS) policies for citizens, assigned authorities, and assigned collection teams, signup profile triggers, transactional RPCs, and the private `waste-report-images` Storage bucket.
3. `migrations/0003_security_and_postgis_hardening.sql` — Additive security, verification, and PostGIS hardening: runs preflight data checks, enforces `search_path = public, extensions`, blocks direct client writes to `waste_reports`/`waste_incidents`/`report_resolutions`, separates team completion proof (`submit_collection_completion`) from authority verification (`verify_incident_resolution`), validates uploaded storage paths, protects `profiles.is_active`, hardens `REVOKE`/`GRANT` privileges, and safely syncs incident assignments.
4. `migrations/0004_auth_and_profile_hardening.sql` — Additive auth & profile hardening: stores optional signup `phone` in `handle_new_auth_user()` while strictly locking public signups to `'citizen'`, protects immutable profile columns (`id`, `created_at`, `is_active`), and revokes direct client write privileges on `user_roles`, `authority_staff`, and `team_members`.
5. `migrations/0005_rbac_and_storage_consistency.sql` — Additive RBAC & storage hardening: aligns `is_authority_staff_for`/`is_team_member_for` with `public.user_roles`, enforces cross-incident ownership on `report_images` evidence inserts, blocks `..` traversal on `storage.objects` uploads, and revokes direct write privileges on reference/audit tables and `profiles` insert/delete.
6. `migrations/0006_viewport_waste_incidents_rpc.sql` — Additive PostGIS viewport RPC proposal (Task 7B.1): adds privacy-safe `get_viewport_waste_incidents` returning canonical incident pins inside the visible map bounding box with status/category filters and pagination (`p_limit`, `p_offset`).
7. `migrations/0007_waste_heatmap_rpc.sql` — Additive PostGIS heatmap RPC proposal (Task 7B.2A): adds privacy-safe `get_waste_heatmap_cells` aggregating active canonical incidents into zoom-dependent cells within the visible bounding box while excluding verified resolved spots.
8. `migrations/0008_ward_intelligence_aggregation.sql` — Additive ward-level intelligence aggregation RPC proposal (Task 7C.1): adds role-scoped `get_ward_incident_analytics` and `get_unassigned_ward_incident_summary`, separating canonical incidents from citizen report totals and distinguishing authority-verified resolutions from unverified cleanups.
9. `migrations/0009_multi_category_report_support.sql` — Optional additive multi-category tagging proposal: adds `public.report_categories` with scoped RLS while keeping `waste_reports.category` backwards compatible.
10. `migrations/0010_cleanliness_trends_rpc.sql` — Additive Cleanliness Intelligence Trends RPC proposal (Task 7C.2): adds role-scoped `get_ward_cleanliness_trends` returning canonical daily, weekly, and monthly reported incidents vs. authority-verified cleanups without exposing reporter PII.
11. `migrations/0011_incident_operations_and_rejection_workflow.sql` — Additive Incident Operations, Team Assignment & Proof Rejection Workflow proposal (Task 8A): extends `report_resolutions` with `verification_status` and rejection fields, adds `assign_incident_team` and `reject_incident_resolution`, updates proof submission/verification RPCs, and adds privacy-safe operational read RPCs (`get_operational_incidents`, `get_incident_operational_detail`).
12. `migrations/0012_notifications_and_realtime.sql` — Additive Notifications & Realtime proposal (Task 8B): adds `public.notifications` with owner-only read RLS, duplicate suppression (`uq_notifications_recipient_dedupe`), non-blocking event triggers for citizens/authorities/teams, mark-read RPCs, and best-effort `supabase_realtime` publication registration.
13. `migrations/0013_ward_geospatial_and_boundary_management.sql` — Additive Ward Detection & Boundary Management proposal (Task 8C): adds PostGIS `detect_ward_for_coordinates` (`ST_Covers` + hierarchy specificity), integrates server-side ward detection into `create_citizen_waste_report`, adds privacy-safe `get_ward_boundaries_in_viewport`, and exposes Admin-only GeoJSON validation/overlap management RPCs (`admin_list_wards_boundary_status`, `admin_upsert_ward_boundary`).

## 2. Run Flutter With Supabase Credentials

Pass only public client configuration via `--dart-define` at build/run time (never commit or embed the `service_role` key or private satellite imagery API keys in Flutter):

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_SUPABASE_ANON_KEY \
  --dart-define=SATELLITE_TILE_URL=https://YOUR_LICENSED_SATELLITE_TILES/{z}/{x}/{y}.png \
  --dart-define=SATELLITE_ATTRIBUTION="© Imagery Provider"
```

When `--dart-define` values are omitted, EcoCycle safely runs with its local in-memory service (`SampleWasteReportService`).
