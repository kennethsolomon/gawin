-- Gawin Database Schema for Supabase

-- Projects
CREATE TABLE projects (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    color_hex TEXT NOT NULL DEFAULT '#7BA898',
    icon TEXT NOT NULL DEFAULT 'folder',
    is_favorite BOOLEAN NOT NULL DEFAULT false,
    sort_order INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Labels
CREATE TABLE labels (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    color_hex TEXT NOT NULL DEFAULT '#7BA898',
    is_favorite BOOLEAN NOT NULL DEFAULT false,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Tasks
CREATE TABLE tasks (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    title TEXT NOT NULL,
    description TEXT NOT NULL DEFAULT '',
    due_date TIMESTAMPTZ,
    priority INTEGER NOT NULL DEFAULT 0,
    is_completed BOOLEAN NOT NULL DEFAULT false,
    is_inbox BOOLEAN NOT NULL DEFAULT true,
    sort_order INTEGER NOT NULL DEFAULT 0,
    completed_at TIMESTAMPTZ,
    project_id UUID REFERENCES projects(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Task-Label junction table
CREATE TABLE task_labels (
    task_id UUID REFERENCES tasks(id) ON DELETE CASCADE,
    label_id UUID REFERENCES labels(id) ON DELETE CASCADE,
    PRIMARY KEY (task_id, label_id)
);

-- Subtasks
CREATE TABLE subtasks (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    title TEXT NOT NULL,
    is_completed BOOLEAN NOT NULL DEFAULT false,
    sort_order INTEGER NOT NULL DEFAULT 0,
    task_id UUID NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Recurring Rules
CREATE TABLE recurring_rules (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    frequency TEXT NOT NULL DEFAULT 'weekly',
    interval INTEGER NOT NULL DEFAULT 1,
    days_of_week INTEGER[] NOT NULL DEFAULT '{}',
    end_date TIMESTAMPTZ,
    task_id UUID UNIQUE REFERENCES tasks(id) ON DELETE CASCADE
);

-- Reminders
CREATE TABLE reminders (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    date TIMESTAMPTZ NOT NULL,
    type TEXT NOT NULL DEFAULT 'atTime',
    task_id UUID NOT NULL REFERENCES tasks(id) ON DELETE CASCADE
);

-- Task Templates
CREATE TABLE task_templates (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    task_title TEXT NOT NULL,
    task_description TEXT NOT NULL DEFAULT '',
    priority INTEGER NOT NULL DEFAULT 0,
    project_name TEXT,
    label_names TEXT[] NOT NULL DEFAULT '{}',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Indexes
CREATE INDEX idx_tasks_project ON tasks(project_id);
CREATE INDEX idx_tasks_completed ON tasks(is_completed);
CREATE INDEX idx_tasks_due_date ON tasks(due_date);
CREATE INDEX idx_tasks_inbox ON tasks(is_inbox);
CREATE INDEX idx_subtasks_task ON subtasks(task_id);
CREATE INDEX idx_reminders_task ON reminders(task_id);

-- Updated_at trigger
CREATE OR REPLACE FUNCTION update_modified_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = now();
    RETURN NEW;
END;
$$ language 'plpgsql';

CREATE TRIGGER update_tasks_modtime BEFORE UPDATE ON tasks FOR EACH ROW EXECUTE FUNCTION update_modified_column();
CREATE TRIGGER update_projects_modtime BEFORE UPDATE ON projects FOR EACH ROW EXECUTE FUNCTION update_modified_column();
CREATE TRIGGER update_labels_modtime BEFORE UPDATE ON labels FOR EACH ROW EXECUTE FUNCTION update_modified_column();

-- Enable RLS (allow all for now — add auth later)
ALTER TABLE projects ENABLE ROW LEVEL SECURITY;
ALTER TABLE labels ENABLE ROW LEVEL SECURITY;
ALTER TABLE tasks ENABLE ROW LEVEL SECURITY;
ALTER TABLE task_labels ENABLE ROW LEVEL SECURITY;
ALTER TABLE subtasks ENABLE ROW LEVEL SECURITY;
ALTER TABLE recurring_rules ENABLE ROW LEVEL SECURITY;
ALTER TABLE reminders ENABLE ROW LEVEL SECURITY;
ALTER TABLE task_templates ENABLE ROW LEVEL SECURITY;

-- Public access policies (for MCP server using service_role key)
CREATE POLICY "Allow all" ON projects FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY "Allow all" ON labels FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY "Allow all" ON tasks FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY "Allow all" ON task_labels FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY "Allow all" ON subtasks FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY "Allow all" ON recurring_rules FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY "Allow all" ON reminders FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY "Allow all" ON task_templates FOR ALL USING (true) WITH CHECK (true);

-- Seed data
INSERT INTO projects (name, color_hex, icon, is_favorite, sort_order) VALUES
    ('Inbox', '#7BA898', 'tray', false, 0),
    ('Work', '#3D6B5E', 'briefcase', true, 1),
    ('Personal', '#5B9BD5', 'person', true, 2),
    ('Health & Fitness', '#E06C75', 'heart', false, 3);

INSERT INTO labels (name, color_hex, is_favorite) VALUES
    ('urgent', '#E06C75', true),
    ('errand', '#D19A66', false),
    ('meeting', '#3D6B5E', false),
    ('home', '#7BA898', false),
    ('focus', '#C678DD', false);
