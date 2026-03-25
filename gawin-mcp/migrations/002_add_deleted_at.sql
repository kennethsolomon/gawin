-- Migration: Add deleted_at for tombstone sync support
-- Run this in Supabase SQL Editor (Dashboard > SQL Editor)

ALTER TABLE tasks ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ;
ALTER TABLE projects ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ;
ALTER TABLE labels ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ;
ALTER TABLE subtasks ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ;

-- Add updated_at trigger to subtasks (was missing)
DROP TRIGGER IF EXISTS update_subtasks_modtime ON subtasks;
CREATE TRIGGER update_subtasks_modtime
  BEFORE UPDATE ON subtasks
  FOR EACH ROW
  EXECUTE FUNCTION update_modified_column();

-- Index for efficient sync queries
CREATE INDEX IF NOT EXISTS idx_tasks_updated_at ON tasks(updated_at);
CREATE INDEX IF NOT EXISTS idx_projects_updated_at ON projects(updated_at);
CREATE INDEX IF NOT EXISTS idx_labels_updated_at ON labels(updated_at);
CREATE INDEX IF NOT EXISTS idx_subtasks_updated_at ON subtasks(updated_at);
