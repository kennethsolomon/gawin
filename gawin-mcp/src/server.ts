import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { z } from "zod";
import { createClient } from "@supabase/supabase-js";

const SUPABASE_URL = process.env.SUPABASE_URL;
const SUPABASE_KEY = process.env.SUPABASE_SERVICE_ROLE_KEY || process.env.SUPABASE_KEY;
const GAWIN_USER_ID = process.env.GAWIN_USER_ID;

if (!SUPABASE_URL || !SUPABASE_KEY) {
  console.error("Missing SUPABASE_URL or SUPABASE_SERVICE_ROLE_KEY environment variables");
  process.exit(1);
}

if (!GAWIN_USER_ID) {
  console.error("Missing GAWIN_USER_ID environment variable — set this to your Supabase auth user UUID");
  process.exit(1);
}

const supabase = createClient(SUPABASE_URL, SUPABASE_KEY);

const priorityLabels: Record<number, string> = {
  0: "none", 1: "low", 2: "medium", 3: "high", 4: "urgent",
};
const priorityMap: Record<string, number> = {
  none: 0, low: 1, medium: 2, high: 3, urgent: 4,
};

/** Return UTC instants for start/end of "today" in the given IANA timezone. */
function todayRangeUTC(tz: string): { startOfDay: Date; endOfDay: Date } {
  const now = new Date();
  // "en-CA" locale gives YYYY-MM-DD
  const dateStr = now.toLocaleDateString("en-CA", { timeZone: tz });

  // Extract UTC offset for this timezone at this moment
  const parts = new Intl.DateTimeFormat("en-US", {
    timeZone: tz,
    timeZoneName: "shortOffset",
  }).formatToParts(now);
  const tzToken = parts.find((p) => p.type === "timeZoneName")?.value ?? "GMT";
  const match = tzToken.match(/GMT([+-]?\d+)(?::(\d+))?/);
  const offsetH = match ? parseInt(match[1]) : 0;
  const offsetM = match ? parseInt(match[2] ?? "0") : 0;
  const offsetMs = (offsetH * 60 + (offsetH >= 0 ? offsetM : -offsetM)) * 60_000;

  const startOfDay = new Date(new Date(dateStr + "T00:00:00.000Z").getTime() - offsetMs);
  const endOfDay = new Date(startOfDay.getTime() + 86_400_000);
  return { startOfDay, endOfDay };
}

export function createServer(): McpServer {
  const server = new McpServer({ name: "gawin", version: "2.0.0" });

  // ─── list_tasks ───────────────────────────────────────────────────────────

  server.tool(
    "list_tasks",
    "List tasks from Gawin. Filter by project, completion status, or due date.",
    {
      project:   z.string().optional().describe("Filter by project name"),
      completed: z.boolean().optional().describe("Filter by completion status (default: false)"),
      overdue:   z.boolean().optional().describe("Show only overdue tasks"),
      today:     z.boolean().optional().describe("Show only today's tasks"),
      upcoming:  z.boolean().optional().describe("Show tasks due from today onward (today + future)"),
      timezone:  z.string().optional().describe("IANA timezone for date filtering (default: Asia/Manila)"),
      limit:     z.number().optional().describe("Max number of tasks to return (default: 50)"),
    },
    async ({ project, completed, overdue, today, upcoming, timezone, limit }) => {
      let query = supabase
        .from("tasks")
        .select("*, projects(name, color_hex, icon)")
        .eq("user_id", GAWIN_USER_ID!)
        .order("due_date", { ascending: true, nullsFirst: false })
        .limit(limit ?? 50);

      query = query.eq("is_completed", completed !== undefined ? completed : false);

      if (project) {
        const { data: proj } = await supabase
          .from("projects").select("id").eq("name", project).eq("user_id", GAWIN_USER_ID!).single();
        if (proj) query = query.eq("project_id", proj.id);
      }

      const tz = timezone ?? "Asia/Manila";

      if (overdue) {
        const { startOfDay } = todayRangeUTC(tz);
        query = query.not("due_date", "is", null).lt("due_date", startOfDay.toISOString());
      }

      if (today) {
        const { startOfDay, endOfDay } = todayRangeUTC(tz);
        query = query.gte("due_date", startOfDay.toISOString()).lt("due_date", endOfDay.toISOString());
      }

      if (upcoming) {
        const { startOfDay } = todayRangeUTC(tz);
        query = query.not("due_date", "is", null).gte("due_date", startOfDay.toISOString());
      }

      const { data, error } = await query;
      if (error) return { content: [{ type: "text" as const, text: `Error: ${error.message}` }] };

      const result = (data ?? []).map((t: any) => ({
        id:          t.id,
        title:       t.title,
        description: t.description || "",
        dueDate:     t.due_date,
        priority:    priorityLabels[t.priority] || "none",
        isCompleted: t.is_completed,
        isInbox:     t.is_inbox,
        project:     t.projects?.name || null,
        createdAt:   t.created_at,
        completedAt: t.completed_at,
      }));

      return { content: [{ type: "text" as const, text: JSON.stringify(result, null, 2) }] };
    }
  );

  // ─── add_task ─────────────────────────────────────────────────────────────

  server.tool(
    "add_task",
    "Add a new task to Gawin",
    {
      title:       z.string().describe("Task title"),
      description: z.string().optional().describe("Task description"),
      dueDate:     z.string().optional().describe("Due date in ISO 8601 format (e.g. 2026-03-25)"),
      priority:    z.enum(["none", "low", "medium", "high", "urgent"]).optional(),
      project:     z.string().optional().describe("Project name to assign to"),
      recurrence:  z.object({
        frequency:   z.enum(["daily", "weekly", "monthly", "yearly"]),
        interval:    z.number().int().min(1).optional().describe("Repeat every N units (default: 1)"),
        daysOfWeek:  z.array(z.number().int().min(1).max(7)).optional().describe("Days of week (1=Sun…7=Sat) for weekly recurrence"),
        endDate:     z.string().optional().describe("Recurrence end date in ISO 8601 format"),
      }).optional().describe("Recurrence rule for repeating tasks"),
    },
    async ({ title, description, dueDate, priority, project, recurrence }) => {
      let projectId: string | null = null;
      let isInbox = true;

      if (project) {
        const { data: proj } = await supabase
          .from("projects").select("id").eq("name", project).eq("user_id", GAWIN_USER_ID!).single();
        if (proj) { projectId = proj.id; isInbox = false; }
      }

      const { data, error } = await supabase.from("tasks").insert({
        title,
        description:  description ?? "",
        due_date:     dueDate ? new Date(dueDate.includes("T") ? dueDate : dueDate + "T00:00:00Z").toISOString() : null,
        priority:     priorityMap[priority ?? "none"] ?? 0,
        project_id:   projectId,
        is_inbox:     isInbox,
        user_id:      GAWIN_USER_ID,
      }).select("id").single();

      if (error) return { content: [{ type: "text" as const, text: `Error: ${error.message}` }] };

      if (recurrence) {
        await supabase.from("recurring_rules").insert({
          task_id:      data.id,
          frequency:    recurrence.frequency,
          interval:     recurrence.interval ?? 1,
          days_of_week: recurrence.daysOfWeek ?? [],
          end_date:     recurrence.endDate ? new Date(recurrence.endDate).toISOString() : null,
          user_id:      GAWIN_USER_ID,
        });
      }

      return { content: [{ type: "text" as const, text: `Task "${title}" added (id: ${data.id})${recurrence ? " with recurrence" : ""}` }] };
    }
  );

  // ─── complete_task ────────────────────────────────────────────────────────

  server.tool(
    "complete_task",
    "Mark a task as complete",
    { id: z.string().describe("Task UUID") },
    async ({ id }) => {
      const { error } = await supabase.from("tasks")
        .update({ is_completed: true, completed_at: new Date().toISOString() })
        .eq("id", id).eq("user_id", GAWIN_USER_ID!);
      if (error) return { content: [{ type: "text" as const, text: `Error: ${error.message}` }] };
      return { content: [{ type: "text" as const, text: `Task ${id} marked complete` }] };
    }
  );

  // ─── uncomplete_task ──────────────────────────────────────────────────────

  server.tool(
    "uncomplete_task",
    "Mark a completed task as incomplete",
    { id: z.string().describe("Task UUID") },
    async ({ id }) => {
      const { error } = await supabase.from("tasks")
        .update({ is_completed: false, completed_at: null })
        .eq("id", id).eq("user_id", GAWIN_USER_ID!);
      if (error) return { content: [{ type: "text" as const, text: `Error: ${error.message}` }] };
      return { content: [{ type: "text" as const, text: `Task ${id} marked incomplete` }] };
    }
  );

  // ─── delete_task ──────────────────────────────────────────────────────────

  server.tool(
    "delete_task",
    "Delete a task permanently",
    { id: z.string().describe("Task UUID") },
    async ({ id }) => {
      const { error } = await supabase.from("tasks").delete().eq("id", id).eq("user_id", GAWIN_USER_ID!);
      if (error) return { content: [{ type: "text" as const, text: `Error: ${error.message}` }] };
      return { content: [{ type: "text" as const, text: `Task ${id} deleted` }] };
    }
  );

  // ─── update_task ──────────────────────────────────────────────────────────

  server.tool(
    "update_task",
    "Update a task's properties",
    {
      id:          z.string().describe("Task UUID"),
      title:       z.string().optional(),
      description: z.string().optional(),
      dueDate:     z.string().nullable().optional().describe("ISO 8601 date or null to clear"),
      priority:    z.enum(["none", "low", "medium", "high", "urgent"]).optional(),
      project:     z.string().nullable().optional().describe("Project name or null for inbox"),
    },
    async ({ id, title, description, dueDate, priority, project }) => {
      const updates: Record<string, any> = {};
      if (title       !== undefined) updates.title       = title;
      if (description !== undefined) updates.description = description;
      if (dueDate     !== undefined) updates.due_date    = dueDate
        ? new Date(dueDate.includes("T") ? dueDate : dueDate + "T00:00:00Z").toISOString() : null;
      if (priority    !== undefined) updates.priority    = priorityMap[priority] ?? 0;
      if (project     !== undefined) {
        if (project === null) {
          updates.project_id = null; updates.is_inbox = true;
        } else {
          const { data: proj } = await supabase
            .from("projects").select("id").eq("name", project).eq("user_id", GAWIN_USER_ID!).single();
          if (proj) { updates.project_id = proj.id; updates.is_inbox = false; }
        }
      }
      if (Object.keys(updates).length === 0) {
        return { content: [{ type: "text" as const, text: "No updates provided" }] };
      }
      const { error } = await supabase.from("tasks").update(updates).eq("id", id).eq("user_id", GAWIN_USER_ID!);
      if (error) return { content: [{ type: "text" as const, text: `Error: ${error.message}` }] };
      return { content: [{ type: "text" as const, text: `Task ${id} updated` }] };
    }
  );

  // ─── list_projects ────────────────────────────────────────────────────────

  server.tool(
    "list_projects",
    "List all projects in Gawin",
    {},
    async () => {
      const { data: projects, error } = await supabase
        .from("projects").select("*").eq("user_id", GAWIN_USER_ID!).order("sort_order");
      if (error) return { content: [{ type: "text" as const, text: `Error: ${error.message}` }] };

      const { data: taskRows } = await supabase.from("tasks")
        .select("project_id")
        .eq("user_id", GAWIN_USER_ID!)
        .eq("is_completed", false)
        .not("project_id", "is", null);
      const countByProject: Record<string, number> = {};
      for (const row of taskRows ?? []) {
        if (row.project_id) countByProject[row.project_id] = (countByProject[row.project_id] ?? 0) + 1;
      }
      const result = (projects ?? []).map((p: any) => ({
        id: p.id, name: p.name, colorHex: p.color_hex, icon: p.icon,
        isFavorite: p.is_favorite, activeTaskCount: countByProject[p.id] ?? 0,
      }));

      return { content: [{ type: "text" as const, text: JSON.stringify(result, null, 2) }] };
    }
  );

  // ─── list_labels ──────────────────────────────────────────────────────────

  server.tool(
    "list_labels",
    "List all labels in Gawin",
    {},
    async () => {
      const { data, error } = await supabase
        .from("labels").select("*").eq("user_id", GAWIN_USER_ID!).order("name");
      if (error) return { content: [{ type: "text" as const, text: `Error: ${error.message}` }] };
      const result = (data ?? []).map((l: any) => ({ id: l.id, name: l.name, colorHex: l.color_hex, isFavorite: l.is_favorite }));
      return { content: [{ type: "text" as const, text: JSON.stringify(result, null, 2) }] };
    }
  );

  // ─── get_summary ──────────────────────────────────────────────────────────

  server.tool(
    "get_summary",
    "Get a summary of tasks — counts for inbox, today, overdue, and by project",
    {
      timezone: z.string().optional().describe("IANA timezone for date calculations (default: Asia/Manila)"),
    },
    async ({ timezone }) => {
      const { startOfDay, endOfDay } = todayRangeUTC(timezone ?? "Asia/Manila");

      const base = () => supabase.from("tasks").select("*", { count: "exact", head: true }).eq("user_id", GAWIN_USER_ID!);

      const [inbox, todayRes, overdueRes, totalActive, totalCompleted] = await Promise.all([
        base().eq("is_inbox", true).eq("is_completed", false),
        base().eq("is_completed", false).gte("due_date", startOfDay.toISOString()).lt("due_date", endOfDay.toISOString()),
        base().eq("is_completed", false).not("due_date", "is", null).lt("due_date", startOfDay.toISOString()),
        base().eq("is_completed", false),
        base().eq("is_completed", true),
      ]);

      const { data: projects } = await supabase.from("projects").select("id, name").eq("user_id", GAWIN_USER_ID!);
      const { data: activeTasks } = await supabase.from("tasks")
        .select("project_id").eq("user_id", GAWIN_USER_ID!).eq("is_completed", false);
      const taskCountByProject: Record<string, number> = {};
      let inboxCount = 0;
      for (const t of activeTasks ?? []) {
        if (t.project_id) taskCountByProject[t.project_id] = (taskCountByProject[t.project_id] ?? 0) + 1;
        else inboxCount++;
      }
      const byProject = [];
      for (const p of projects ?? []) {
        const count = taskCountByProject[p.id] ?? 0;
        if (count > 0) byProject.push({ project: p.name, count });
      }
      if (inboxCount > 0) byProject.unshift({ project: "Inbox", count: inboxCount });
      byProject.sort((a, b) => b.count - a.count);

      return { content: [{ type: "text" as const, text: JSON.stringify({
        inbox:          inbox.count          ?? 0,
        today:          todayRes.count       ?? 0,
        overdue:        overdueRes.count     ?? 0,
        totalActive:    totalActive.count    ?? 0,
        totalCompleted: totalCompleted.count ?? 0,
        byProject,
      }, null, 2) }] };
    }
  );

  // ─── add_project ──────────────────────────────────────────────────────────

  server.tool(
    "add_project",
    "Create a new project in Gawin",
    {
      name:       z.string().describe("Project name"),
      colorHex:   z.string().optional().describe("Color hex code (e.g. #3D6B5E)"),
      icon:       z.string().optional().describe("SF Symbol name (e.g. folder, briefcase)"),
      isFavorite: z.boolean().optional().describe("Pin to favorites"),
    },
    async ({ name, colorHex, icon, isFavorite }) => {
      const { data, error } = await supabase.from("projects").insert({
        name,
        color_hex:   colorHex   ?? "#7BA898",
        icon:        icon       ?? "folder",
        is_favorite: isFavorite ?? false,
        user_id:     GAWIN_USER_ID,
      }).select("id").single();

      if (error) return { content: [{ type: "text" as const, text: `Error: ${error.message}` }] };
      return { content: [{ type: "text" as const, text: `Project "${name}" created (id: ${data.id})` }] };
    }
  );

  // ─── add_label ────────────────────────────────────────────────────────────

  server.tool(
    "add_label",
    "Create a new label in Gawin",
    {
      name:       z.string().describe("Label name"),
      colorHex:   z.string().optional().describe("Color hex code (e.g. #E06C75)"),
      isFavorite: z.boolean().optional().describe("Pin to favorites"),
    },
    async ({ name, colorHex, isFavorite }) => {
      const { data, error } = await supabase.from("labels").insert({
        name,
        color_hex:   colorHex   ?? "#7BA898",
        is_favorite: isFavorite ?? false,
        user_id:     GAWIN_USER_ID,
      }).select("id").single();

      if (error) return { content: [{ type: "text" as const, text: `Error: ${error.message}` }] };
      return { content: [{ type: "text" as const, text: `Label "${name}" created (id: ${data.id})` }] };
    }
  );

  // ─── list_subtasks ────────────────────────────────────────────────────────

  server.tool(
    "list_subtasks",
    "List all subtasks for a given task",
    { taskId: z.string().describe("Parent task UUID") },
    async ({ taskId }) => {
      // Verify task belongs to user
      const { data: task } = await supabase
        .from("tasks").select("id").eq("id", taskId).eq("user_id", GAWIN_USER_ID!).single();
      if (!task) return { content: [{ type: "text" as const, text: "Task not found" }] };

      const { data, error } = await supabase
        .from("subtasks").select("*").eq("task_id", taskId).order("sort_order");
      if (error) return { content: [{ type: "text" as const, text: `Error: ${error.message}` }] };

      const result = (data ?? []).map((s: any) => ({
        id:          s.id,
        title:       s.title,
        isCompleted: s.is_completed,
        sortOrder:   s.sort_order,
      }));
      return { content: [{ type: "text" as const, text: JSON.stringify(result, null, 2) }] };
    }
  );

  // ─── update_subtask ───────────────────────────────────────────────────────

  server.tool(
    "update_subtask",
    "Update a subtask's title or completion status",
    {
      id:          z.string().describe("Subtask UUID"),
      title:       z.string().optional(),
      isCompleted: z.boolean().optional(),
    },
    async ({ id, title, isCompleted }) => {
      const updates: Record<string, any> = {};
      if (title       !== undefined) updates.title        = title;
      if (isCompleted !== undefined) updates.is_completed = isCompleted;

      if (Object.keys(updates).length === 0) {
        return { content: [{ type: "text" as const, text: "No updates provided" }] };
      }

      // Verify ownership via parent task
      const { data: subtask } = await supabase
        .from("subtasks").select("task_id").eq("id", id).single();
      if (!subtask) return { content: [{ type: "text" as const, text: "Subtask not found" }] };

      const { data: task } = await supabase
        .from("tasks").select("id").eq("id", subtask.task_id).eq("user_id", GAWIN_USER_ID!).single();
      if (!task) return { content: [{ type: "text" as const, text: "Access denied" }] };

      const { error } = await supabase.from("subtasks").update(updates).eq("id", id).eq("task_id", subtask.task_id);
      if (error) return { content: [{ type: "text" as const, text: `Error: ${error.message}` }] };
      return { content: [{ type: "text" as const, text: `Subtask ${id} updated` }] };
    }
  );

  // ─── complete_tasks (batch) ───────────────────────────────────────────────

  server.tool(
    "complete_tasks",
    "Mark multiple tasks as complete in one call (up to 50)",
    {
      ids: z.array(z.string()).max(50).describe("Array of task UUIDs to complete"),
    },
    async ({ ids }) => {
      if (ids.length === 0) return { content: [{ type: "text" as const, text: "No task IDs provided" }] };

      const now = new Date().toISOString();
      const { error } = await supabase.from("tasks")
        .update({ is_completed: true, completed_at: now })
        .in("id", ids)
        .eq("user_id", GAWIN_USER_ID!);

      if (error) return { content: [{ type: "text" as const, text: `Error: ${error.message}` }] };
      return { content: [{ type: "text" as const, text: `${ids.length} task(s) marked complete` }] };
    }
  );

  // ─── add_reminder ─────────────────────────────────────────────────────────

  server.tool(
    "add_reminder",
    "Add a reminder to a task",
    {
      taskId: z.string().describe("Task UUID"),
      date:   z.string().describe("Reminder date/time in ISO 8601 format (e.g. 2026-03-25T09:00:00Z)"),
      type:   z.enum(["atTime", "beforeDue"]).optional().describe("Reminder type (default: atTime)"),
    },
    async ({ taskId, date, type }) => {
      // Verify task ownership
      const { data: task } = await supabase
        .from("tasks").select("id").eq("id", taskId).eq("user_id", GAWIN_USER_ID!).single();
      if (!task) return { content: [{ type: "text" as const, text: "Task not found" }] };

      const { data, error } = await supabase.from("reminders").insert({
        task_id:  taskId,
        date:     new Date(date).toISOString(),
        type:     type ?? "atTime",
        user_id:  GAWIN_USER_ID,
      }).select("id").single();

      if (error) return { content: [{ type: "text" as const, text: `Error: ${error.message}` }] };
      return { content: [{ type: "text" as const, text: `Reminder added (id: ${data.id}) for task ${taskId}` }] };
    }
  );

  // ─── get_task_by_id ───────────────────────────────────────────────────────

  server.tool(
    "get_task_by_id",
    "Get a single task by ID, including its subtasks and labels",
    { taskId: z.string().describe("Task UUID") },
    async ({ taskId }) => {
      const { data: task, error } = await supabase
        .from("tasks")
        .select("*, projects(name, color_hex, icon)")
        .eq("id", taskId)
        .eq("user_id", GAWIN_USER_ID!)
        .single();

      if (error || !task) return { content: [{ type: "text" as const, text: "Task not found" }] };

      const [subtasksRes, labelsRes] = await Promise.all([
        supabase.from("subtasks").select("*").eq("task_id", taskId).order("sort_order"),
        supabase.from("task_labels").select("labels(id, name, color_hex)").eq("task_id", taskId),
      ]);

      const subtasks = (subtasksRes.data ?? []).map((s: any) => ({
        id:          s.id,
        title:       s.title,
        isCompleted: s.is_completed,
        sortOrder:   s.sort_order,
      }));

      const labels = (labelsRes.data ?? [])
        .map((row: any) => row.labels)
        .filter(Boolean)
        .map((l: any) => ({ id: l.id, name: l.name, colorHex: l.color_hex }));

      const result = {
        id:          task.id,
        title:       task.title,
        description: task.description || "",
        dueDate:     task.due_date,
        priority:    priorityLabels[task.priority] || "none",
        isCompleted: task.is_completed,
        isInbox:     task.is_inbox,
        project:     task.projects?.name || null,
        createdAt:   task.created_at,
        completedAt: task.completed_at,
        subtasks,
        labels,
      };

      return { content: [{ type: "text" as const, text: JSON.stringify(result, null, 2) }] };
    }
  );

  // ─── add_recurring_rule ───────────────────────────────────────────────────

  server.tool(
    "add_recurring_rule",
    "Add or replace a recurrence rule on an existing task",
    {
      taskId:     z.string().describe("Task UUID"),
      frequency:  z.enum(["daily", "weekly", "monthly", "yearly"]),
      interval:   z.number().int().min(1).optional().describe("Repeat every N units (default: 1)"),
      daysOfWeek: z.array(z.number().int().min(1).max(7)).optional().describe("Days of week (1=Sun…7=Sat) for weekly recurrence"),
      endDate:    z.string().optional().describe("Recurrence end date in ISO 8601 format"),
    },
    async ({ taskId, frequency, interval, daysOfWeek, endDate }) => {
      // Verify task ownership
      const { data: task } = await supabase
        .from("tasks").select("id").eq("id", taskId).eq("user_id", GAWIN_USER_ID!).single();
      if (!task) return { content: [{ type: "text" as const, text: "Task not found" }] };

      // Remove existing rule if any (task has UNIQUE constraint on task_id)
      await supabase.from("recurring_rules").delete().eq("task_id", taskId);

      const { data, error } = await supabase.from("recurring_rules").insert({
        task_id:      taskId,
        frequency,
        interval:     interval ?? 1,
        days_of_week: daysOfWeek ?? [],
        end_date:     endDate ? new Date(endDate).toISOString() : null,
        user_id:      GAWIN_USER_ID,
      }).select("id").single();

      if (error) return { content: [{ type: "text" as const, text: `Error: ${error.message}` }] };
      return { content: [{ type: "text" as const, text: `Recurring rule added (id: ${data.id}) for task ${taskId}` }] };
    }
  );

  return server;
}
