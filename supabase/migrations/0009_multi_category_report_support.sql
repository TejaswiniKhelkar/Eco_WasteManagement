-- =============================================================================
-- EcoCycle: Additive Multi-Category Waste Report Support (Optional Proposal)
-- Migration 0009
-- Preserves existing 0001-0008 migrations. Do not deploy without review.
-- =============================================================================
-- Allows attaching multiple waste_category tags to a single waste_reports row
-- while keeping waste_reports.category as the primary category for full
-- backwards compatibility with existing queries and RPCs.

CREATE TABLE IF NOT EXISTS public.report_categories (
  report_id UUID NOT NULL REFERENCES public.waste_reports(id) ON DELETE CASCADE,
  category public.waste_category NOT NULL,
  is_primary BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (report_id, category)
);

CREATE INDEX IF NOT EXISTS idx_report_categories_category
  ON public.report_categories(category);

ALTER TABLE public.report_categories ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Scoped read report categories" ON public.report_categories;
CREATE POLICY "Scoped read report categories"
  ON public.report_categories FOR SELECT
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.waste_reports wr
      WHERE wr.id = report_id
        AND (
          wr.reporter_id = auth.uid()
          OR public.is_authority_staff_for(wr.assigned_authority_id)
          OR public.is_team_member_for(wr.assigned_team_id)
          OR public.has_role('admin')
        )
    )
  );

DROP POLICY IF EXISTS "Reporters insert own report categories" ON public.report_categories;
CREATE POLICY "Reporters insert own report categories"
  ON public.report_categories FOR INSERT
  TO authenticated
  WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.waste_reports wr
      WHERE wr.id = report_id
        AND wr.reporter_id = auth.uid()
    )
  );
