-- Gawin — Auth & User-Isolation Migration
-- Run this in your Supabase SQL Editor

-- 1. Add user_id to all tables (must come before any policies that reference it)
ALTER TABLE projects       ADD COLUMN IF NOT EXISTS user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE labels         ADD COLUMN IF NOT EXISTS user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE tasks          ADD COLUMN IF NOT EXISTS user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE subtasks       ADD COLUMN IF NOT EXISTS user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE task_templates ADD COLUMN IF NOT EXISTS user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE;

-- 2. Add updated_at to subtasks (already exists on tasks/projects/labels)
ALTER TABLE subtasks ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT now();

CREATE OR REPLACE TRIGGER update_subtasks_modtime
    BEFORE UPDATE ON subtasks
    FOR EACH ROW EXECUTE FUNCTION update_modified_column();

-- 3. Indexes for user_id lookups
CREATE INDEX IF NOT EXISTS idx_tasks_user    ON tasks(user_id);
CREATE INDEX IF NOT EXISTS idx_projects_user ON projects(user_id);
CREATE INDEX IF NOT EXISTS idx_labels_user   ON labels(user_id);
CREATE INDEX IF NOT EXISTS idx_subtasks_user ON subtasks(user_id);

-- 4. Drop old open-access policies
DROP POLICY IF EXISTS "Allow all" ON projects;
DROP POLICY IF EXISTS "Allow all" ON labels;
DROP POLICY IF EXISTS "Allow all" ON tasks;
DROP POLICY IF EXISTS "Allow all" ON task_labels;
DROP POLICY IF EXISTS "Allow all" ON subtasks;
DROP POLICY IF EXISTS "Allow all" ON recurring_rules;
DROP POLICY IF EXISTS "Allow all" ON reminders;
DROP POLICY IF EXISTS "Allow all" ON task_templates;

-- 5. Per-user RLS policies (service_role key bypasses RLS — MCP server still works)
CREATE POLICY "own_projects" ON projects
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

CREATE POLICY "own_labels" ON labels
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

CREATE POLICY "own_tasks" ON tasks
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

CREATE POLICY "own_subtasks" ON subtasks
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

CREATE POLICY "own_task_templates" ON task_templates
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

-- task_labels: access follows parent task ownership
CREATE POLICY "own_task_labels" ON task_labels
    FOR ALL USING (
        EXISTS (SELECT 1 FROM tasks WHERE tasks.id = task_labels.task_id AND tasks.user_id = auth.uid())
    ) WITH CHECK (
        EXISTS (SELECT 1 FROM tasks WHERE tasks.id = task_labels.task_id AND tasks.user_id = auth.uid())
    );

-- recurring_rules: access follows parent task
CREATE POLICY "own_recurring_rules" ON recurring_rules
    FOR ALL USING (
        EXISTS (SELECT 1 FROM tasks WHERE tasks.id = recurring_rules.task_id AND tasks.user_id = auth.uid())
    ) WITH CHECK (
        EXISTS (SELECT 1 FROM tasks WHERE tasks.id = recurring_rules.task_id AND tasks.user_id = auth.uid())
    );

-- reminders: access follows parent task
CREATE POLICY "own_reminders" ON reminders
    FOR ALL USING (
        EXISTS (SELECT 1 FROM tasks WHERE tasks.id = reminders.task_id AND tasks.user_id = auth.uid())
    ) WITH CHECK (
        EXISTS (SELECT 1 FROM tasks WHERE tasks.id = reminders.task_id AND tasks.user_id = auth.uid())
    );
