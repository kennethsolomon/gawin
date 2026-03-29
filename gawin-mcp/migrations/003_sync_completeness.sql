-- Migration 003: Sync completeness — reminders, recurring_rules, task_labels
-- Run this in Supabase SQL Editor (Dashboard > SQL Editor)

-- =====================================================================
-- 1. Add sync columns to reminders
-- =====================================================================
ALTER TABLE reminders ADD COLUMN IF NOT EXISTS user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE reminders ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT now();
ALTER TABLE reminders ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT now();
ALTER TABLE reminders ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ;

-- Backfill user_id from parent task
UPDATE reminders r
SET user_id = t.user_id
FROM tasks t
WHERE t.id = r.task_id AND r.user_id IS NULL;

-- =====================================================================
-- 2. Add sync columns to recurring_rules
-- =====================================================================
ALTER TABLE recurring_rules ADD COLUMN IF NOT EXISTS user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE recurring_rules ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT now();
ALTER TABLE recurring_rules ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT now();
ALTER TABLE recurring_rules ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ;

-- Backfill user_id from parent task
UPDATE recurring_rules r
SET user_id = t.user_id
FROM tasks t
WHERE t.id = r.task_id AND r.user_id IS NULL;

-- =====================================================================
-- 3. Add sync columns to task_labels junction
-- =====================================================================
ALTER TABLE task_labels ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT now();
ALTER TABLE task_labels ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT now();
ALTER TABLE task_labels ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ;

-- =====================================================================
-- 4. updated_at triggers
-- =====================================================================
DROP TRIGGER IF EXISTS update_reminders_modtime ON reminders;
CREATE TRIGGER update_reminders_modtime
    BEFORE UPDATE ON reminders
    FOR EACH ROW EXECUTE FUNCTION update_modified_column();

DROP TRIGGER IF EXISTS update_recurring_rules_modtime ON recurring_rules;
CREATE TRIGGER update_recurring_rules_modtime
    BEFORE UPDATE ON recurring_rules
    FOR EACH ROW EXECUTE FUNCTION update_modified_column();

DROP TRIGGER IF EXISTS update_task_labels_modtime ON task_labels;
CREATE TRIGGER update_task_labels_modtime
    BEFORE UPDATE ON task_labels
    FOR EACH ROW EXECUTE FUNCTION update_modified_column();

-- =====================================================================
-- 5. Indexes for sync queries
-- =====================================================================
CREATE INDEX IF NOT EXISTS idx_reminders_updated_at ON reminders(updated_at);
CREATE INDEX IF NOT EXISTS idx_reminders_user       ON reminders(user_id);
CREATE INDEX IF NOT EXISTS idx_reminders_task       ON reminders(task_id);
CREATE INDEX IF NOT EXISTS idx_recurring_updated_at ON recurring_rules(updated_at);
CREATE INDEX IF NOT EXISTS idx_recurring_user       ON recurring_rules(user_id);
CREATE INDEX IF NOT EXISTS idx_task_labels_updated  ON task_labels(updated_at);

-- =====================================================================
-- 6. RLS — direct user_id policies for reminders + recurring_rules
--    (replaces the task-join policies from supabase-migration.sql)
-- =====================================================================
DROP POLICY IF EXISTS "own_reminders"       ON reminders;
DROP POLICY IF EXISTS "own_recurring_rules" ON recurring_rules;

CREATE POLICY "own_reminders" ON reminders
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

CREATE POLICY "own_recurring_rules" ON recurring_rules
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);
